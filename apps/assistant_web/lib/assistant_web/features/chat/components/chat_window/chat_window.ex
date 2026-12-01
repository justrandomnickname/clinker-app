defmodule AssistantWeb.Features.Chat.Components.ChatWindow do
  use Phoenix.Component

  alias AssistantWeb.Shared.Components.{CircleButton, Markdown}
  alias Phoenix.LiveView.AsyncResult

  embed_templates("chat_window*")

  attr(:messages, AsyncResult, required: true)
  def chat_window(assigns)

  defp cards(%{cards: value}), do: decode_cards(value)
  defp cards(_), do: []

  defp decode_cards(value) when is_binary(value) do
    case Jason.decode(value) do
      {:ok, list} when is_list(list) -> list
      _ -> []
    end
  end

  defp decode_cards(_), do: []

  defp heading(%{"slug" => slug, "title" => title}) when is_binary(title) and title != "" do
    "[[#{slug}]] - #{title}"
  end

  defp heading(%{"slug" => slug}), do: "[[#{slug}]]"
  defp heading(_), do: ""
end
