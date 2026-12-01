defmodule Assistant.Repo.Migrations.AddMessageCards do
  use Ecto.Migration

  def change do
    alter table(:messages) do
      add :cards, :text, null: false, default: "[]"
    end
  end
end
