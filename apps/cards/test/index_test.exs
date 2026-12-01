defmodule Cards.IndexTest do
  use ExUnit.Case, async: true

  alias Cards.{Document, Index}

  test "вместо описания ссылка" do
    body =
      "Тестовая карточка, предназначена исключительно для проверки насколько хорошо модель читает длинный текст карточки."

    content = Document.build("Тестовая карточка", ["test"], "clinker", body)
    {cards, by_tag} = Index.build([{"test-card", content}])
    [header] = Index.headers(cards, by_tag, [])

    assert header.link == "/cards/test-card"
    refute Map.has_key?(header, :body)
    refute Enum.member?(Map.values(header), body)
  end
end
