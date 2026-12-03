defmodule AssistantWeb.Shared.Components.Menu do
  use Phoenix.Component

  alias AssistantWeb.Shared.Components.CircleButton

  embed_templates("menu*")

  attr(:id, :string, required: true)
  attr(:open, :boolean, required: true)

  slot(:actions)
  slot(:inner_block, required: true)

  def menu(assigns)
end
