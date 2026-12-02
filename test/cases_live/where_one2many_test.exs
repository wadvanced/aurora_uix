defmodule Aurora.UixWeb.Test.WhereOne2ManyTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  alias Aurora.Uix.Guides.Inventory
  alias Aurora.Uix.Guides.Inventory.Product
  alias Aurora.Uix.Guides.Inventory.ProductLocation
  alias Aurora.Uix.Guides.Inventory.ProductTransaction
  alias Aurora.Uix.Repo

  auix_resource_metadata(:product_location, context: Inventory, schema: ProductLocation)
  auix_resource_metadata(:product_transaction, context: Inventory, schema: ProductTransaction)
  auix_resource_metadata(:product, context: Inventory, schema: Product)

  # When you define a link in a test, add a line to test/support/app_web/routes.ex
  # See section `Including cases_live tests in the test server` in the README.md file.
  auix_create_ui do
    index_columns(:product_transaction, [:type, :quantity, :cost],
      where: {:quantity, :between, 4, 16}
    )

    show_layout :product do
      stacked([:reference, :name, :product_transactions])
    end

    edit_layout :product do
      stacked([
        :reference,
        :name,
        :description,
        :quantity_initial,
        product_transactions: [order_by: [desc: :quantity], where: {:quantity, :between, 8, 16}]
      ])
    end
  end

  test "Test where", %{conn: conn} do
    delete_all_inventory_data()

    product_id =
      1
      |> create_sample_products_with_transactions(10, :one2)
      |> List.first()
      |> elem(1)
      |> Map.get(:id)

    expected_result =
      [
        order_by: [desc: :quantity],
        where: [{:product_id, product_id}, {:quantity, :between, 8, 16}]
      ]
      |> Inventory.list_product_transactions()
      |> Enum.map(&(&1 |> Map.get(:quantity) |> to_string()))

    {:ok, _view, edit_html} = live(conn, "/where-one_to_many-products/#{product_id}/edit")
    assert quantities(edit_html, "form") == expected_result

    # A field without options lists the children the child resource's own `where` lists.
    {:ok, _view, html} = live(conn, "/where-one_to_many-products/#{product_id}/show")

    listed =
      [where: [{:product_id, product_id}, {:quantity, :between, 4, 16}]]
      |> Inventory.list_product_transactions()
      |> Enum.map(&(&1 |> Map.get(:quantity) |> to_string()))

    assert length(listed) == 7
    assert html |> quantities("show") |> Enum.sort() == Enum.sort(listed)

    check_a_one_to_many_child_delete_ignores_client_functions_and(conn)
  end

  @spec quantities(binary(), binary()) :: [binary()]
  defp quantities(html, layout) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query("tbody#product__product_transactions-#{layout} tr td:nth-of-type(2)")
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
  end

  # Part of "Test where".
  @spec check_a_one_to_many_child_delete_ignores_client_functions_and(Plug.Conn.t()) :: term()
  defp check_a_one_to_many_child_delete_ignores_client_functions_and(conn) do
    delete_all_inventory_data()
    Process.register(self(), :auix_delete_probe)

    # Quantities 2, 4, 6, 8 and 10; the layout lists the ones between 8 and 16.
    [{_owner_key, owner}] = create_sample_products_with_transactions(1, 5, :owner)
    [{_other_key, other}] = create_sample_products_with_transactions(1, 1, :other)

    owner_txns = Inventory.list_product_transactions(where: [product_id: owner.id, quantity: 8])
    hidden_txns = Inventory.list_product_transactions(where: [product_id: owner.id, quantity: 2])
    other_txns = Inventory.list_product_transactions(where: [product_id: other.id])
    owner_txn = List.first(owner_txns)
    hidden_txn = List.first(hidden_txns)
    other_txn = List.first(other_txns)

    {:ok, view, _html} = live(conn, "/where-one_to_many-products/#{owner.id}/edit")

    # A legacy "delete" carrying function references evaluates nothing and deletes nothing.
    render_click(view, "delete", %{
      "id" => owner_txn.id,
      "get_function" => "send(:auix_delete_probe, :evaluated)",
      "delete_function" => "nil"
    })

    refute_receive :evaluated, 200
    assert Process.alive?(view.pid)
    assert Repo.get(ProductTransaction, owner_txn.id)

    # An unknown association deletes nothing.
    render_click(view, "auix_delete_child", %{
      "id" => owner_txn.id,
      "association" => "does_not_exist"
    })

    assert Repo.get(ProductTransaction, owner_txn.id)

    # A child of another parent deletes nothing.
    render_click(view, "auix_delete_child", %{
      "id" => other_txn.id,
      "association" => "product_transactions"
    })

    assert Repo.get(ProductTransaction, other_txn.id)

    # A child of the edited parent that the layout `where` leaves out deletes nothing.
    render_click(view, "auix_delete_child", %{
      "id" => hidden_txn.id,
      "association" => "product_transactions"
    })

    assert Repo.get(ProductTransaction, hidden_txn.id)

    # A listed child of the parent being edited still deletes.
    render_click(view, "auix_delete_child", %{
      "id" => owner_txn.id,
      "association" => "product_transactions"
    })

    refute Repo.get(ProductTransaction, owner_txn.id)

    Process.unregister(:auix_delete_probe)
  end
end
