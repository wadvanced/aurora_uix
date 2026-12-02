defmodule Aurora.UixWeb.Test.PagesBarTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  alias Aurora.Uix.Guides.Inventory
  alias Aurora.Uix.Guides.Inventory.Product

  auix_resource_metadata(:product,
    context: Inventory,
    schema: Product,
    order_by: :reference
  )

  # When you define a link in a test, add a line to test/support/app_web/routes.ex
  # See section `Including cases_live tests in the test server` in the README.md file.
  auix_create_ui do
    index_columns(:product, [:id, :reference, :name, :cost], order_by: :name)
  end

  test "Test UI page bar not needed", %{conn: conn} do
    delete_all_inventory_data()
    create_sample_products(30, :test)

    {:ok, view, html} = live(conn, "/pages-bar-products")
    assert html =~ "Listing Products"

    refute has_element?(view, "div[name='auix-pages_bar-products']")
  end

  test "Test UI page bar needed", %{conn: conn} do
    delete_all_inventory_data()
    create_sample_products(1000, :test)

    {:ok, view, html} = live(conn, "/pages-bar-products")
    assert html =~ "Listing Products"

    assert has_element?(view, "div[name='auix-pages_bar-products']")

    # Malformed input from the client is ignored instead of crashing the view.
    {:ok, bad_page, _html} = live(conn, "/pages-bar-products?page=x")
    assert has_element?(bad_page, "div[name='auix-pages_bar-products']")

    {:ok, huge_page, _html} = live(conn, "/pages-bar-products?page=99999999999999999999")
    assert has_element?(huge_page, "div[name='auix-pages_bar-products']")

    assert is_binary(render_click(view, "pagination_to_page", %{"page" => %{"a" => "1"}}))

    for path <-
          ["//elsewhere.example", "/\\elsewhere.example", "/\t/elsewhere.example"] ++
            ["/%09/elsewhere.example", "/products\nx", "/products\rx"] do
      assert is_binary(
               render_click(view, "auix_route_forward", %{
                 "route_type" => "navigate",
                 "route_path" => path
               })
             )
    end

    # A patch to a path no route of this view serves navigates instead.
    {:ok, patching, _html} = live(conn, "/pages-bar-products")

    assert {:error, {:live_redirect, %{to: "/no/such/route" <> _}}} =
             render_click(patching, "auix_route_forward", %{
               "route_type" => "patch",
               "route_path" => "/no/such/route"
             })

    assert html
           |> LazyHTML.from_document()
           |> LazyHTML.query("#auix-table-pages-bar-products-index tr")
           |> Enum.count() == 40

    assert html
           |> LazyHTML.from_document()
           |> LazyHTML.query(
             "div[name='auix-pages_bar-products-md'] [name^='auix-pages_bar_page-']"
           )
           |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim())) == [
             "1",
             "2",
             "3",
             "4",
             "5",
             "6",
             "7",
             "8",
             "9",
             "...",
             "25",
             ""
           ]

    # Direct navigation
    {:ok, view_direct, html_direct} = live(conn, "/pages-bar-products?page=12")

    assert html_direct
           |> LazyHTML.from_document()
           |> LazyHTML.query(
             "div[name='auix-pages_bar-products-md'] [name^='auix-pages_bar_page-']"
           )
           |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim())) == [
             "",
             "1",
             "...",
             "8",
             "9",
             "10",
             "11",
             "12",
             "13",
             "14",
             "15",
             "16",
             "...",
             "25",
             ""
           ]

    assert html_direct
           |> LazyHTML.from_document()
           |> LazyHTML.query("#auix-table-pages-bar-products-index tr")
           |> Enum.count() == 40

    # Navigate to a page by click
    view_direct
    |> element("div[name='auix-pages_bar-products-md'] a[name='auix-pages_bar_page-10']")
    |> render_click()

    assert view_direct
           |> render()
           |> LazyHTML.from_document()
           |> LazyHTML.query(
             "div[name='auix-pages_bar-products-md'] [name^='auix-pages_bar_page-']"
           )
           |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim())) == [
             "",
             "1",
             "...",
             "6",
             "7",
             "8",
             "9",
             "10",
             "11",
             "12",
             "13",
             "14",
             "...",
             "25",
             ""
           ]

    assert view_direct
           |> render()
           |> LazyHTML.from_document()
           |> LazyHTML.query("#auix-table-pages-bar-products-index tr")
           |> Enum.count() == 40

    check_an_event_the_index_does_not_expect_or_a_malformed_one_l(conn)
  end

  # Part of "Test UI page bar needed".
  @spec check_an_event_the_index_does_not_expect_or_a_malformed_one_l(Plug.Conn.t()) :: term()
  defp check_an_event_the_index_does_not_expect_or_a_malformed_one_l(conn) do
    delete_all_inventory_data()
    products = create_sample_products(5, :test)
    {:ok, view, _html} = live(conn, "/pages-bar-products")

    for {event, params} <- [
          {"no_such_event", %{}},
          {"delete", %{}},
          {"delete", %{"id" => "abc"}},
          {"delete", %{"id" => %{"a" => "1"}}},
          {"delete", %{"id" => ["x"]}},
          {"auix_route_forward", %{}},
          {"auix_route_forward", %{"route_type" => "replace", "route_path" => "/x"}},
          {"auix_route_forward",
           %{"route_type" => "patch", "route_path" => "/pages-bar-products?x=%FF"}},
          {"index-sort", %{}},
          {"read_indexed_entry", %{"page" => "1", "index" => %{}}},
          {"read_indexed_entry", %{"page" => "1"}},
          {"pagination_next", %{"pagination_disabled?" => true, "items_per_page" => "abc"}},
          {"pagination_previous", %{"pagination_disabled?" => true, "items_per_page" => 0}},
          {"selected-toggle_all", %{"state" => %{}}},
          {"delete", %{"id" => nil}},
          {"auix_route_forward",
           %{"route_type" => "patch", "route_path" => "/pages-bar-products#x=%FF"}}
        ] do
      assert is_binary(render_click(view, event, params)), "#{event} #{inspect(params)}"
    end

    # A hook can push an event value that is not a map.
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, auix: %{}}}

    for event <- ["pagination_next", "pagination_previous", "selected-toggle_all", "x"] do
      assert {:noreply, ^socket} = view.module.handle_event(event, "x", socket)
    end

    # A toggle-all reads every page: while one runs, another is not started.
    running =
      put_in(socket.assigns.auix[:selection], %Aurora.Uix.Selection{toggle_all_mode: :check})

    assert {:noreply, ^running} =
             view.module.handle_event("selected-toggle_all", %{"state" => "true"}, running)

    # A delete that finishes while it still reads the pages leaves it the one running.
    %{socket: mounted} = :sys.get_state(view.pid)

    reading =
      put_in(mounted.assigns.auix[:selection], %Aurora.Uix.Selection{toggle_all_mode: :check})

    assert {:noreply, %{assigns: %{auix: %{selection: %{toggle_all_mode: :check}}}}} =
             view.module.handle_async(:auix_selection_delete_all, {:ok, []}, reading)

    # A record route takes no pagination event.
    product_id = get_in(products, ["id_test-1", Access.key!(:id)])
    {:ok, show, _html} = live(conn, "/pages-bar-products/#{product_id}/show")
    assert is_binary(render_click(show, "pagination_next", %{"pagination_disabled?" => true}))

    # An id that does not cast to the key names no record.
    assert {:error, {:live_redirect, %{flash: %{"error" => "Item not found"}}}} =
             live(conn, "/pages-bar-products/abc/show")
  end
end
