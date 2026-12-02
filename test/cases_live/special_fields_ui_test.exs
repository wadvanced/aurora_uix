defmodule Aurora.UixWeb.Test.SpecialFieldsUITest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  import ExUnit.CaptureLog

  alias Aurora.Uix.Guides.Inventory
  alias Aurora.Uix.Guides.Inventory.Product
  alias Aurora.Uix.Guides.Inventory.ProductLocation
  alias Aurora.Uix.Integration.Crud
  alias Aurora.Uix.Integration.Ctx.Crud, as: CtxCrud
  alias Aurora.Uix.Integration.Ctx.CrudSpec, as: CtxCrudSpec

  alias Phoenix.LiveViewTest.View

  auix_resource_metadata(:product_location, context: Inventory, schema: ProductLocation)

  auix_resource_metadata :product, context: Inventory, schema: Product do
    field(:status,
      html_type: :select,
      data: %{
        select: %{
          opts: [
            "In stock": "in_stock",
            Discontinued: "discontinued",
            "Only available online": "online_only",
            "Only available in the store": "in_store_only"
          ],
          multiple: false
        }
      }
    )

    field(:product_location_id, option_label: :name)
  end

  # When you define a link in a test, add a line to test/support/app_web/routes.ex
  # See section `Including cases_live tests in the test server` in the README.md file.
  auix_create_ui do
    index_columns(
      :product,
      [
        :id,
        :reference,
        :name,
        :product_location_id,
        :status,
        :inactive,
        :quantity_at_hand
      ],
      order_by: :reference
    )

    edit_layout :product, [] do
      stacked([:reference, :name, :description, :status])
    end
  end

  test "Test select field", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/special-fields-ui-products/new")

    assert view
           |> element("[id^='auix-field-product-status-'][id$='-form']")
           |> has_element?()

    assert_option_exists(view, :status, 1, "in_stock")
    assert_option_exists(view, :status, 2, "discontinued")
    assert_option_exists(view, :status, 3, "online_only")
    assert_option_exists(view, :status, 4, "in_store_only")
  end

  test "Test filters enablement", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/special-fields-ui-products")

    refute has_element?(view, "[name='auix-filters_submit-product']")
    refute has_element?(view, "[name='auix-filters_clear-product']")

    view
    |> element("[name='auix-filter_toggle_open']")
    |> render_click()

    assert has_element?(view, "[name='auix-filters_submit-product']")
    assert has_element?(view, "[name='auix-filters_clear-product']")
  end

  test "Test filters equality", %{conn: conn} do
    {view, _locations} = prepare_filters_test(conn)

    view
    |> set_filter_change(:filter_condition, :reference, :eq)
    |> set_filter_change(:filter_from, :reference, "item_group_3d-1")

    assert view
           |> element("[name='filter_from__reference']")
           |> render()
           |> LazyHTML.from_fragment()
           |> LazyHTML.attribute("value")
           |> List.first() == "item_group_3d-1"

    view
    |> element("[name='auix-index-header-actions'] [name='auix-filters_submit-product']")
    |> render_click()

    assert view
           |> render()
           |> LazyHTML.from_document()
           |> LazyHTML.query("tbody tr")
           |> Enum.count() == 1
  end

  test "Test filters ge", %{conn: conn} do
    {view, _locations} = prepare_filters_test(conn)

    view
    |> set_filter_change(:filter_condition, :reference, :ge)
    |> set_filter_change(:filter_from, :reference, "item_group_3d-2")

    assert view
           |> element("[name='filter_from__reference']")
           |> render()
           |> LazyHTML.from_fragment()
           |> LazyHTML.attribute("value")
           |> List.first() == "item_group_3d-2"

    view
    |> element("[name='auix-index-header-actions'] [name='auix-filters_submit-product']")
    |> render_click()

    assert view
           |> render()
           |> LazyHTML.from_document()
           |> LazyHTML.query("tbody tr")
           |> Enum.count() == 3
  end

  test "Test filters between", %{conn: conn} do
    {view, _locations} = prepare_filters_test(conn)

    view
    |> set_filter_change(:filter_condition, :reference, :between)
    |> set_filter_change(:filter_from, :reference, "item_group_2b")
    |> set_filter_change(:filter_to, :reference, "item_group_3c")

    assert view
           |> element("[name='filter_to__reference']")
           |> render()
           |> LazyHTML.from_fragment()
           |> LazyHTML.attribute("value")
           |> List.first() == "item_group_3c"

    view
    |> element("[name='auix-index-header-actions'] [name='auix-filters_submit-product']")
    |> render_click()

    assert view
           |> render()
           |> LazyHTML.from_document()
           |> LazyHTML.query("tbody tr")
           |> Enum.count() == 16

    # A filter value must be text, and one that does not fit its column matches nothing.
    {by_map, _locations} = prepare_filters_test(conn)
    total = submitted_row_count(by_map)

    render_change(by_map, "index-layout-change", %{
      "_target" => ["filter_from__name"],
      "filter_from__name" => %{"a" => "b"}
    })

    assert submitted_row_count(by_map) == total

    # The "-" condition of a boolean field filters nothing, whatever value comes with it.
    {unconditioned, _locations} = prepare_filters_test(conn)

    unconditioned
    |> set_filter_change(:filter_condition, :inactive, "")
    |> set_filter_change(:filter_from, :inactive, "x")

    assert submitted_row_count(unconditioned) == total

    {uncastable, _locations} = prepare_filters_test(conn)

    uncastable
    |> set_filter_change(:filter_condition, :quantity_at_hand, :gt)
    |> set_filter_change(:filter_from, :quantity_at_hand, "not a number")

    # The warning names the value and its field, without the query.
    log =
      with_warning_level(fn ->
        capture_log(fn -> assert submitted_row_count(uncastable) == 0 end)
      end)

    assert log =~ ~s(the value "not a number" does not fit :quantity_at_hand)
    refute log =~ "from p0"

    # A list value, which only a configured `where` can hold, is named with its field too.
    %{socket: %{assigns: %{auix: %{list_function: list_function}}}} =
      :sys.get_state(uncastable.pid)

    list_log =
      with_warning_level(fn ->
        capture_log(fn ->
          assert [] ==
                   list_function
                   |> Crud.apply_list_function(where: [{:id, :in, ["not-a-uuid", "other"]}])
                   |> list_entries()
        end)
      end)

    assert list_log =~ ~s(the value ["not-a-uuid", "other"] does not fit :id)

    check_an_ecto_read_with_an_id_or_a_value_that_does_not_fit_it()
    check_after_a_filter_that_finds_nothing_selecting_the_page_an(conn)
  end

  # Ecto only: the Ecto CRUD module turns these database errors into no record itself.

  test "Test filters for many to one", %{conn: conn} do
    {view, locations} = prepare_filters_test(conn)

    view
    |> element("[name='filter_from__product_location_id']")
    |> render() =~ locations["id_3"].name

    view
    |> set_filter_change(:filter_condition, :product_location_id, :eq)
    |> set_filter_change(:filter_from, :product_location_id, locations["id_3"].id)

    assert view
           |> element("[name='filter_from__product_location_id']")
           |> render()
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("option[selected='']")
           |> LazyHTML.attribute("value")
           |> List.first() == locations["id_3"].id

    view
    |> element("[name='auix-index-header-actions'] [name='auix-filters_submit-product']")
    |> render_click()

    assert view
           |> render()
           |> LazyHTML.from_document()
           |> LazyHTML.query("tbody tr")
           |> Enum.count() == 7
  end

  test "Test filters contains matches a substring, case-insensitively", %{conn: conn} do
    {view, _locations} = prepare_filters_test(conn)

    view
    |> set_filter_change(:filter_condition, :reference, :contains)
    |> set_filter_change(:filter_from, :reference, "3d-")

    assert submitted_row_count(view) == 4

    set_filter_change(view, :filter_from, :reference, "3D-")

    assert submitted_row_count(view) == 4
  end

  test "Test filters contains escapes the ilike wildcards", %{conn: conn} do
    {view, _locations} = prepare_filters_test(conn)

    set_filter_change(view, :filter_condition, :reference, :contains)

    # References look like "item_group_1a-1". Unescaped, `%` matches every row and the `_`
    # in "a_1" wildcard-matches the `-` in "...a-1"; escaped, neither occurs literally.
    for wildcard_value <- ["%", "a_1"] do
      set_filter_change(view, :filter_from, :reference, wildcard_value)

      assert submitted_row_count(view) == 0
    end
  end

  test "Test filters contains ignores `to` and a blank value", %{conn: conn} do
    {view, _locations} = prepare_filters_test(conn)

    view
    |> set_filter_change(:filter_condition, :reference, :contains)
    |> set_filter_change(:filter_from, :reference, "")

    assert view
           |> element("[name='filter_to__reference'][readonly][disabled]")
           |> has_element?()

    assert submitted_row_count(view) == 27
  end

  test "Test filters condition select offers no contains option for non-text fields",
       %{conn: conn} do
    {view, _locations} = prepare_filters_test(conn)

    for field <- [:quantity_at_hand, :inactive] do
      refute view
             |> element("[name='filter_condition__#{field}']")
             |> render()
             |> LazyHTML.from_fragment()
             |> LazyHTML.query("option[value='contains']")
             |> Enum.any?()
    end
  end

  ## PRIVATE

  @spec assert_option_exists(View.t(), atom, integer, binary) :: any
  defp assert_option_exists(view, field_name, index, value) do
    element =
      view
      |> element(
        "[id^='auix-field-product-#{field_name}-'][id$='-form'] option:nth-of-type(#{index})"
      )
      |> render()

    assert element =~ value,
           "The field `#{field_name}` at option `#{index}` does not contain the value #{value}. #{element}"
  end

  @spec prepare_filters_test(Phoenix.Conn.t()) :: View.t()
  defp prepare_filters_test(conn) do
    delete_all_sample_data()
    locations = create_sample_product_locations(5, :flt)

    create_sample_products(2, :group_1a, %{
      inactive: false,
      status: "in_stock",
      product_location_id: locations["id_3"].id
    })

    create_sample_products(1, :group_1b, %{
      inactive: false,
      status: "in_stock",
      product_location_id: locations["id_5"].id
    })

    create_sample_products(2, :group_2a, %{
      inactive: true,
      status: "discontinued",
      product_location_id: locations["id_1"].id
    })

    create_sample_products(3, :group_2b, %{
      inactive: true,
      status: "discontinued",
      product_location_id: locations["id_3"].id
    })

    create_sample_products(6, :group_3a, %{
      inactive: false,
      status: "online_only",
      product_location_id: locations["id_1"].id
    })

    create_sample_products(7, :group_3b, %{
      inactive: false,
      status: "online_only",
      product_location_id: locations["id_4"].id
    })

    create_sample_products(2, :group_3c, %{
      inactive: false,
      status: "online_only",
      product_location_id: locations["id_3"].id
    })

    create_sample_products(4, :group_3d, %{
      inactive: false,
      status: "online_only",
      product_location_id: locations["id_2"].id
    })

    {:ok, view, _html} = live(conn, "/special-fields-ui-products")

    view
    |> element("[name='auix-filter_toggle_open']")
    |> render_click()

    {view, locations}
  end

  @spec with_warning_level((-> term())) :: term()
  defp with_warning_level(fun) do
    level = Logger.level()
    Logger.configure(level: :warning)

    try do
      fun.()
    after
      Logger.configure(level: level)
    end
  end

  @spec list_entries(map() | list()) :: list()
  defp list_entries(%{entries: entries}), do: entries
  defp list_entries(entries) when is_list(entries), do: entries

  @spec submitted_row_count(View.t()) :: non_neg_integer()
  defp submitted_row_count(view) do
    view
    |> element("[name='auix-index-header-actions'] [name='auix-filters_submit-product']")
    |> render_click()

    view
    |> render()
    |> LazyHTML.from_document()
    |> LazyHTML.query("tbody tr")
    |> Enum.count()
  end

  @spec set_filter_change(View.t(), atom(), atom(), atom() | binary()) :: View.t()
  defp set_filter_change(view, element, field, value) do
    render_change(view, "index-layout-change", %{
      "_target" => ["#{element}__#{field}"],
      "#{element}__#{field}" => "#{value}"
    })

    view
  end

  # Part of "Test filters between".
  @spec check_an_ecto_read_with_an_id_or_a_value_that_does_not_fit_it() :: term()
  defp check_an_ecto_read_with_an_id_or_a_value_that_does_not_fit_it do
    delete_all_inventory_data()
    create_sample_products(1, :test)
    get = %CtxCrudSpec{function_spec: &Inventory.get_product/2}
    list = %CtxCrudSpec{function_spec: &Inventory.list_products/1}

    assert CtxCrud.get(get, nil, []) == nil

    log =
      with_warning_level(fn ->
        capture_log(fn ->
          # A NUL the text column refuses, and a text condition on binary data.
          assert CtxCrud.list(list, where: [{:name, :eq, "a" <> <<0>> <> "b"}]) == []
          assert CtxCrud.list(list, where: [{:image, :ilike, "%a%"}]) == []
        end)
      end)

    assert log =~ "a value or a condition does not fit its column"

    # A read that came back empty has no query to read another page with.
    empty = CtxCrud.list(list, paginate: %{page: 1, per_page: 10}, where: [{:name, :eq, <<0>>}])
    assert %{entries: [], pages_count: 0} = empty
    assert CtxCrud.to_page(list, empty, 2) == empty
  end

  # Part of "Test filters between".
  @spec check_after_a_filter_that_finds_nothing_selecting_the_page_an(Plug.Conn.t()) :: term()
  defp check_after_a_filter_that_finds_nothing_selecting_the_page_an(conn) do
    {view, _locations} = prepare_filters_test(conn)

    view
    |> set_filter_change(:filter_condition, :quantity_at_hand, :gt)
    |> set_filter_change(:filter_from, :quantity_at_hand, "not a number")

    capture_log(fn -> assert submitted_row_count(view) == 0 end)

    render_change(view, "index-layout-change", %{"_target" => ["selected_in_page__"]})
    render_click(view, "pagination_to_page", %{"page" => "2"})
    render_click(view, "pagination_next", %{})

    assert view
           |> render()
           |> LazyHTML.from_document()
           |> LazyHTML.query("tbody tr")
           |> Enum.count() ==
             0
  end
end

# %Aurora.Uix.Guides.Inventory.Product{
#     __meta__: #Ecto.Schema.Metadata<:loaded, "products">,
#     id: "03ae4c02-ea92-485c-9fe1-53e0b4fc144c",
#     reference: "item_group_3d-4",
#     name: "Item group_3d-4",
#     description: "This is the item group_3d-4 as described.",
#     quantity_at_hand: nil,
#     quantity_initial: nil,
#     quantity_entries: nil,
#     quantity_exits: nil,
#     cost: Decimal.new("123.040000"),
#     msrp: nil,
#     rrp: nil,
#     list_price: nil,
#     discounted_price: nil,
#     weight: nil,
#     length: nil,
#     width: nil,
#     height: nil,
#     image: nil,
#     thumbnail: nil,
#     status: "online_only",
#     deleted: false,
#     inactive: false,
#     product_transactions: #Ecto.Association.NotLoaded<association :product_transactions is not loaded>,
#     product_location_id: "afdb6f1f-6f36-44db-bb7e-b954f594e18b",
#     product_location: #Ecto.Association.NotLoaded<association :product_location is not loaded>,
#     inserted_at: ~U[2025-07-29 07:19:43Z],
#     updated_at: ~U[2025-07-29 07:19:43Z]
#   }
# ]
