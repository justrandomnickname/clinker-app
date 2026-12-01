defmodule AssistantWeb.Shared.Components.CircleButton do
  use Phoenix.Component

  alias AssistantWeb.Shared.Components.Icon

  embed_templates("circle_button*")

  attr :variant, :string,
    values: ["Send", "Burger", "Add", "Close", "Switch-Context", "Proceed"],
    default: "Send"

  attr :type, :string, default: "button"
  attr :disabled, :boolean, default: false
  attr :navigate, :string, default: nil
  attr :rest, :global

  def circle_button(assigns)

  defp button_class(variant) do
    [
      "inline-flex shrink-0 items-center justify-center overflow-hidden p-figma-sm",
      variant in ["Send", "Close"] && "size-8 rounded-full bg-brand shadow-brand",
      variant == "Switch-Context" && "size-8 rounded-bttn-lg bg-brand shadow-brand",
      variant == "Burger" && "size-8 rounded-bttn-lg bg-brand shadow-burger",
      variant == "Add" && "size-11 rounded-bttn-lg bg-primary shadow-add",
      variant == "Proceed" && "size-12 rounded-full bg-primary shadow-proceed lg:size-8"
    ]
  end

  defp icon_class("Proceed"), do: "size-8 lg:size-6"
  defp icon_class(_variant), do: nil
end
