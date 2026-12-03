defmodule AssistantWeb.Features.Cards.Pages.CardsLive.Event do
  alias AssistantWeb.Features.Cards.Pages.CardsLive.{Request, Screen}

  def filter(socket, text) when is_binary(text), do: Request.filter(socket, text)
  def filter(socket, _text), do: socket

  def open_menu(socket), do: Screen.open_menu(socket)

  def close_menu(socket), do: Screen.close_menu(socket)
end
