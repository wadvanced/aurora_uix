defmodule Aurora.Uix.Test.MirrorAsh.BarcodeScan do
  @moduledoc false

  use Ash.Resource, data_layer: :embedded

  attributes do
    uuid_primary_key :id
    attribute :location, :string, allow_nil?: false, public?: true
    attribute :note, :string, public?: true
  end
end
