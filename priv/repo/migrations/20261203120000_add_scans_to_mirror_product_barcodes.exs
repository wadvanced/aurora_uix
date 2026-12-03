defmodule Aurora.Uix.Repo.Migrations.AddScansToMirrorProductBarcodes do
  use Ecto.Migration

  def change do
    alter table(:product_barcodes, prefix: "mirror") do
      add(:scans, {:array, :map})
    end
  end
end
