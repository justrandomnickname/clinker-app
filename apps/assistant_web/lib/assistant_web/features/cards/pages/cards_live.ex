defmodule AssistantWeb.Features.Cards.Pages.CardsLive do
  use Phoenix.LiveView
  use AssistantWeb.Shared.Page

  alias AssistantWeb.Features.Cards.Components.CardList
  alias AssistantWeb.Features.Cards.Pages.CardsLive.{Event, Log, Request}
  alias AssistantWeb.Shared.Components.{CircleButton, Markdown, Menu}

  def mount(_params, _session, socket) do
    {:ok, Request.boot(socket)}
  end

  def handle_params(params, _uri, socket) do
    {:noreply, Request.open(socket, params)}
  end

  def handle_event("filter", %{"tags" => text}, socket) do
    {:noreply, Event.filter(socket, text)}
  end

  def handle_event("open_menu", _params, socket) do
    {:noreply, Event.open_menu(socket)}
  end

  def handle_event("close_menu", _params, socket) do
    {:noreply, Event.close_menu(socket)}
  end
end
