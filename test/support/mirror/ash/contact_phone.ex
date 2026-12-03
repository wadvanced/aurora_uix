defmodule Aurora.Uix.Test.MirrorAsh.ContactPhone do
  @moduledoc false

  use Ash.Resource, data_layer: :embedded

  attributes do
    uuid_primary_key :id
    attribute :number, :string, allow_nil?: false, public?: true
    attribute :kind, :string, public?: true
  end
end
