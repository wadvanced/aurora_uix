defmodule Aurora.Uix.Test.MirrorCtx do
  @moduledoc false

  use Aurora.Ctx

  alias Aurora.Uix.Test.MirrorCtx.{
    Product,
    ProductBarcode,
    ProductLocation,
    ProductTransaction,
    Supplier
  }

  alias Aurora.Uix.Repo

  ctx_register_schema(Product, Repo)
  ctx_register_schema(ProductTransaction, Repo)
  ctx_register_schema(ProductLocation, Repo)
  ctx_register_schema(ProductBarcode, Repo)
  ctx_register_schema(Supplier, Repo)

  @doc false
  @spec list_active_products_paginated(keyword()) :: Aurora.Ctx.Pagination.t()
  def list_active_products_paginated(opts) do
    opts
    |> Keyword.update(:where, [inactive: false], &[{:inactive, false} | List.wrap(&1)])
    |> list_products_paginated()
  end
end
