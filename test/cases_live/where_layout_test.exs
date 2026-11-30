defmodule Aurora.UixWeb.Test.WhereLayoutTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  alias Aurora.Uix.Guides.Inventory
  alias Aurora.Uix.Guides.Inventory.Product
  alias Aurora.Uix.Repo

  @test_references [
    "Item test_order-05",
    "Item test_order-06",
    "Item test_order-07",
    "Item test_order-08"
  ]

  auix_resource_metadata(:product,
    context: Inventory,
    schema: Product,
    order_by: :reference,
    list_function_paginated: &__MODULE__.list_products_before_09/1
  )

  # When you define a link in a test, add a line to test/support/app_web/routes.ex
  # See section `Including cases_live tests in the test server` in the README.md file.
  auix_create_ui do
    index_columns(:product, [:id, :reference, :name, :cost],
      order_by: :name,
      where: [{:reference, :between, "item_test_order-05", "item_test_order-13"}],
      or_where: [{:reference, :eq, "item_test_order-01"}],
      select: [:id]
    )
  end

  test "the layout where bounds the list and what opens and deletes", %{conn: conn} do
    delete_all_inventory_data()
    create_sample_products(20, :test_order)

    {:ok, view, html} = live(conn, "/where-layout-products")
    assert html =~ "Listing Products"

    assert html
           |> LazyHTML.from_document()
           |> LazyHTML.query("table tbody tr td:nth-of-type(4)")
           |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim())) == @test_references

    outside = Repo.get_by!(Product, reference: "item_test_order-01")
    inside = Repo.get_by!(Product, reference: "item_test_order-07")

    # A record the layout `where` leaves out does not open by URL.
    for action <- ["show", "edit", "show-edit"] do
      assert {:error,
              {:live_redirect,
               %{to: "/where-layout-products", flash: %{"error" => "Item not found"}}}} =
               live(conn, "/where-layout-products/#{outside.id}/#{action}")
    end

    # Nor is it deleted, by its row event or through the selection.
    render_click(view, "delete", %{"id" => to_string(outside.id)})
    assert Repo.get(Product, outside.id)

    render_change(view, "index-layout-change", %{"_target" => ["selected_check__#{outside.id}"]})
    render_click(view, "selected-delete_all", %{})
    render_async(view, 1000)
    assert Repo.get(Product, outside.id)

    # A record in the list opens and deletes.
    assert {:ok, _show_view, _html} = live(conn, "/where-layout-products/#{inside.id}/show")

    render_click(view, "delete", %{"id" => to_string(inside.id)})
    refute Repo.get(Product, inside.id)

    # The list function leaves `item_test_order-09` and later out, but only the `where` bounds what
    # the get function opens.
    unlisted = Repo.get_by!(Product, reference: "item_test_order-09")
    {:ok, index_view, _html} = live(conn, "/where-layout-products")
    refute has_element?(index_view, "tr[id*='#{unlisted.id}']")

    assert {:ok, show_view, _html} = live(conn, "/where-layout-products/#{unlisted.id}/show")
    assert render(show_view) =~ "item_test_order-09"
  end

  @doc false
  @spec list_products_before_09(keyword()) :: Aurora.Ctx.Pagination.t()
  def list_products_before_09(opts) do
    opts
    |> Keyword.update(:where, [{:reference, :lt, "item_test_order-09"}], fn where ->
      [{:reference, :lt, "item_test_order-09"} | List.wrap(where)]
    end)
    |> Inventory.list_products_paginated()
  end
end
