defmodule Aurora.UixWeb.Test.SectionUILayoutTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  alias Aurora.Uix.Guides.Inventory
  alias Aurora.Uix.Guides.Inventory.Product

  auix_resource_metadata(:product, context: Inventory, schema: Product)

  # When you define a link in a test, add a line to test/support/app_web/routes.ex
  # See section `Including cases_live tests in the test server` in the README.md file.
  auix_create_ui do
    edit_layout :product, [] do
      inline([:reference, :name, :description])

      # section_index_1
      sections do
        # section_index_1, tab_index_1
        section "Quantities" do
          inline([:quantity_at_hand, :quantity_initial])
        end

        # section_index_1, tab_index_2
        section "Sale Prices" do
          stacked([:list_price, :rrp])
        end
      end
    end
  end

  test "Test groups", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/section-ui-layout-products/new")

    assert_section_button_is_active(view, "quantities", :tab_index_1)
    refute_section_button_is_active(view, "sale_prices", :tab_index_2)

    assert_field_is_visible_in_section(
      view,
      :product,
      [:quantity_at_hand, :quantity_initial],
      :tab_index_1
    )

    refute_field_is_visible_in_section(view, :product, [:list_price, :rrp], :tab_index_2)

    # A malformed tab from the client switches nothing, instead of crashing the view.
    view
    |> element(".auix-sections-tab-container button[data-button-tab-index='2']")
    |> render_click(%{"tab-id" => "not json"})

    assert_section_button_is_active(view, "quantities", :tab_index_1)
    refute_section_button_is_active(view, "sale_prices", :tab_index_2)

    # Nor does a tab the layout does not have: the container keeps its active tab.
    tab_classes = fn view ->
      view
      |> render()
      |> LazyHTML.from_document()
      |> LazyHTML.query(".auix-sections-tab-container button")
      |> Enum.map(&{LazyHTML.attribute(&1, "phx-value-tab-id"), LazyHTML.attribute(&1, "class")})
    end

    before = tab_classes.(view)
    [{[tab_id_json], _class} | _tabs] = before
    %{"sections_id" => sections_id} = Jason.decode!(tab_id_json)

    view
    |> with_target("#auix-product-new-modal [data-phx-component]")
    |> render_click("switch_section", %{
      "tab-id" => Jason.encode!(%{sections_id: sections_id, tab_id: "no-such-tab"})
    })

    assert tab_classes.(view) == before

    click_section_button(view, "sale_prices", :tab_index_2)

    assert_section_button_is_active(view, "quantities", :tab_index_1)
    assert_section_button_is_active(view, "sale_prices", :tab_index_2)

    refute_field_is_visible_in_section(
      view,
      :product,
      [:quantity_at_hand, :quantity_initial],
      :tab_index_1
    )

    assert_field_is_visible_in_section(view, :product, [:list_price, :rrp], :tab_index_2)
  end
end
