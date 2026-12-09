defmodule AssistantWeb.Shared.Components.Markdown do
  use Phoenix.Component

  embed_templates("markdown*")

  attr(:source, :string, required: true)
  attr(:class, :any, default: nil)
  attr(:id, :string, required: true)

  def markdown(assigns)

  def html(markdown) when is_binary(markdown) do
    markdown
    |> document()
    |> MDExKatex.attach(
      katex_init: "",
      katex_inline_attrs: fn _seq -> ~s(class="katex-inline") end,
      katex_block_attrs: fn _seq -> ~s(class="katex-block") end
    )
    |> MDEx.to_html!()
    |> Phoenix.HTML.raw()
  end

  defp document(markdown) do
    MDEx.new(
      markdown: markdown,
      extension: [
        strikethrough: true,
        table: true,
        autolink: true,
        tasklist: true,
        math_dollars: true
      ],
      sanitize: sanitize(),
      syntax_highlight: nil,
      auto_close: true
    )
  end

  defp sanitize do
    MDEx.Document.default_sanitize_options()
    |> Keyword.update!(:tag_attributes, fn attrs ->
      attrs
      |> Map.update!("span", &(&1 ++ ["data-latex", "data-math-style"]))
      |> Map.update!("div", &(&1 ++ ["data-latex", "data-math-style"]))
    end)
  end
end
