defmodule Assistant.Reply.Decision do
  alias Assistant.Journal
  alias Assistant.Reply.{Delivery, Request, Text}

  @turn_ms 15 * 60 * 1000
  @max_failures 3

  def submit(state, text) do
    cond do
      blank?(text) ->
        {:error, :empty, state}

      state.phase != :idle ->
        {:error, :busy, state}

      true ->
        case prepare() do
          :ok ->
            Journal.interrupt_open_partials(state.chat_id)

            case Journal.start_turn(state.chat_id, text) do
              {:ok, %{turn_id: turn_id, user: user, assistant: assistant}} ->
                Delivery.publish(state.chat_id, {:turn, %{user: user, assistant: assistant}})
                Delivery.chats_changed(state.chat_id)
                state = %{state | turn_id: turn_id, manual: nil, deadline: nil}
                {:ok, turn_id, begin_attempt(state, :generate, 0)}

              {:error, reason} ->
                {:error, reason, state}
            end

          {:error, reason} ->
            {:error, reason, state}
        end
    end
  end

  def manual(state, prompt, from) do
    cond do
      blank?(prompt) ->
        {:error, :empty, state}

      state.phase != :idle ->
        {:error, :busy, state}

      true ->
        case prepare() do
          :ok ->
            state = %{
              state
              | manual: %{from: from, prompt: String.trim(prompt)},
                turn_id: nil,
                deadline: nil,
                base_text: "",
                base_thinking: "",
                new_text: "",
                new_thinking: ""
            }

            {:ok, begin_attempt(state, :generate, 0)}

          {:error, reason} ->
            {:error, reason, state}
        end
    end
  end

  def chunk(state, {:text, chunk}) do
    %{state | new_text: state.new_text <> chunk, dirty: true}
  end

  def chunk(state, {:thinking, chunk}) do
    %{state | new_thinking: state.new_thinking <> chunk, dirty: true}
  end

  def chunk(state, {:usage, prompt, eval}) do
    %{state | last_usage: {prompt, eval}}
  end

  def result(state, {:ok, usage}), do: succeed(%{state | task: nil, last_usage: usage})
  def result(state, {:error, reason}), do: fail(%{state | task: nil}, reason)

  def result(state, {:tools, usage, parts}) do
    tool_round(%{state | task: nil, last_usage: usage}, parts)
  end

  def crashed(state), do: fail(%{state | task: nil}, :crash)

  def flush(%{phase: :idle} = state), do: state

  def flush(state) do
    state
    |> Delivery.flush_now()
    |> Delivery.schedule_flush()
  end

  def interrupt(state) do
    if state.task, do: send(state.task, {:cancel, state.ref})
    finish_interrupted(state, :cancelled)
  end

  defp prepare do
    with {:ok, _} <- Journal.system_prompt() do
      if gemini_ready?(), do: :ok, else: {:error, :unavailable}
    end
  end

  defp gemini_ready? do
    Journal.provider_name() == "gemini" and
      AssistantInference.Gemini.ready?(AssistantInference.Gemini.model())
  end

  defp begin_attempt(state, phase, attempts) do
    state =
      if phase == :resume do
        %{
          state
          | base_text: Text.full_text(state),
            base_thinking: Text.full_thinking(state),
            new_text: "",
            new_thinking: "",
            dirty: false
        }
      else
        state
      end

    state = %{state | phase: phase, attempts: attempts}

    case Request.build(state) do
      :system_prompt -> finish_interrupted(state, :system_prompt)
      request -> start_task(state, request)
    end
  end

  defp start_task(state, request) do
    state =
      if is_list(state.base_contents) do
        state
      else
        %{state | base_contents: request.contents}
      end

    ref = make_ref()
    parent = self()
    deadline = state.deadline || System.monotonic_time(:millisecond) + @turn_ms

    {:ok, pid} =
      Task.Supervisor.start_child(Assistant.TaskSupervisor, fn ->
        Process.monitor(parent)

        result =
          AssistantInference.Gemini.stream(request, parent: parent, ref: ref, deadline: deadline)

        send(parent, {:inference_result, ref, result})
      end)

    Process.monitor(pid)

    state = %{state | ref: ref, task: pid, deadline: deadline}
    state = Delivery.schedule_flush(state)
    Delivery.publish_phase(state)
    state
  end

  defp succeed(state) do
    if state.new_text == "" and state.new_thinking == "" and not state.cards_shown do
      fail(state, :empty_response)
    else
      state = state |> Map.put(:dirty, true) |> Delivery.flush_now() |> Delivery.usage_commit()
      text = Text.full_text(state)
      thinking = Text.full_thinking(state)

      if state.turn_id do
        Journal.finish(state.turn_id, "complete", text, thinking)

        Delivery.publish(state.chat_id, {
          :partial,
          %{id: state.turn_id, content: text, thinking: thinking, status: "complete"}
        })
      end

      reply_manual(state, {:ok, text})
      settle(state)
    end
  end

  defp fail(state, reason) do
    state = state |> Delivery.flush_now() |> Delivery.usage_commit()
    attempts = state.attempts + 1
    state = %{state | attempts: attempts}

    cond do
      reason in [:system_prompt, :cancelled] or attempts >= @max_failures or time_up?(state) ->
        finish_interrupted(state, reason)

      true ->
        begin_attempt(state, :resume, attempts)
    end
  end

  defp finish_interrupted(state, reason) do
    text = Text.full_text(state)
    thinking = Text.full_thinking(state)

    if state.turn_id do
      Journal.finish(state.turn_id, "interrupted", text, thinking)

      Delivery.publish(state.chat_id, {
        :partial,
        %{id: state.turn_id, content: text, thinking: thinking, status: "interrupted"}
      })

      Delivery.publish(state.chat_id, {:error, reason})
    end

    reply_manual(state, {:error, reason})
    settle(state)
  end

  defp tool_round(state, parts) do
    state = state |> Delivery.flush_now() |> Delivery.usage_commit()
    calls = function_calls(parts)

    cond do
      calls == [] ->
        succeed(state)

      state.tool_rounds >= 8 ->
        if Text.full_text(state) == "" and Text.full_thinking(state) == "" do
          fail(state, :empty_response)
        else
          succeed(state)
        end

      true ->
        {responses, state} = Enum.map_reduce(calls, state, &perform/2)

        state = %{
          state
          | tool_log:
              state.tool_log ++
                [
                  %{"role" => "model", "parts" => parts},
                  %{"role" => "user", "parts" => responses}
                ],
            tool_rounds: state.tool_rounds + 1
        }

        begin_attempt(state, state.phase, state.attempts)
    end
  end

  defp function_calls(parts) do
    Enum.flat_map(parts, fn
      %{"functionCall" => %{"name" => name} = call} when is_binary(name) ->
        [{name, call["args"] || %{}}]

      _ ->
        []
    end)
  end

  defp perform({"list_cards", args}, state) do
    result = safe_call("list_cards", args)
    state = remember_cards(state, args, result)
    {function_response("list_cards", Cards.pack(result)), state}
  end

  defp perform({"get_card", _args}, %{card_opens: opens} = state) when opens >= 3 do
    {function_response("get_card", %{
       "ok" => false,
       "error" => "За ход можно открыть не больше трёх карточек."
     }), state}
  end

  defp perform({name, args}, state) do
    state = if name == "get_card", do: %{state | card_opens: state.card_opens + 1}, else: state
    {function_response(name, Cards.pack(safe_call(name, args))), state}
  end

  defp remember_cards(%{turn_id: id} = state, args, {:ok, _}) when is_integer(id) do
    case list_tags(args) do
      [] ->
        state

      tags ->
        show_cards(state, id, tags)
    end
  end

  defp remember_cards(state, _args, _result), do: state

  defp show_cards(state, id, tags) do
    case Cards.shown(tags) do
      {:ok, [_ | _] = cards} ->
        json = Journal.append_cards(id, cards)
        Delivery.publish(state.chat_id, {:cards, %{id: id, cards: json}})
        %{state | cards_shown: true}

      _ ->
        state
    end
  end

  defp list_tags(%{"tags" => tags}) when is_list(tags), do: tags
  defp list_tags(%{tags: tags}) when is_list(tags), do: tags
  defp list_tags(_), do: []

  defp function_response(name, payload) when is_binary(name) and is_map(payload) do
    %{"functionResponse" => %{"name" => name, "response" => payload}}
  end

  defp safe_call(name, args) do
    Cards.dispatch(name, args)
  rescue
    _ -> {:error, :unavailable}
  catch
    :exit, _ -> {:error, :unavailable}
  end

  defp settle(state) do
    state = Delivery.cancel_timer(state)
    state = Assistant.Reply.idle(state.chat_id)
    Delivery.publish_phase(state)
    state
  end

  defp reply_manual(%{manual: %{from: from}}, result), do: GenServer.reply(from, result)
  defp reply_manual(_, _), do: :ok

  defp time_up?(%{deadline: nil}), do: false
  defp time_up?(%{deadline: deadline}), do: System.monotonic_time(:millisecond) >= deadline

  defp blank?(text), do: not is_binary(text) or String.trim(text) == ""
end
