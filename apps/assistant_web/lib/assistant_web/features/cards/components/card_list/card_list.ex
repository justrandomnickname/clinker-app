defmodule AssistantWeb.Features.Cards.Components.CardList do
  use Phoenix.Component

  alias Phoenix.LiveView.AsyncResult

  embed_templates("card_list*")

  attr(:list_id, :string, required: true)
  attr(:cards, AsyncResult, required: true)
  attr(:tag_draft, :string, required: true)
  attr(:slug, :string, default: nil)

  def card_list(assigns)
end
