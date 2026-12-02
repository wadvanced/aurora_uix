defmodule Aurora.UixWeb.Test.FormScenariosTest do
  use Aurora.UixWeb.Test.UICase, :scenario_case

  import ExUnit.CaptureLog

  alias Aurora.Uix.Field
  alias Aurora.Uix.Field.Upload
  alias Aurora.Uix.Renderers
  alias Aurora.Uix.Renderers.BuiltIn
  alias Aurora.Uix.Repo
  alias Aurora.Uix.Templates.Basic.CoreComponents
  alias Aurora.Uix.Templates.Basic.Handlers.FormParams
  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers
  alias Aurora.Uix.Templates.Basic.Renderers.DefaultRenderer
  alias Aurora.Uix.Templates.Basic.Renderers.Predefined
  alias Aurora.Uix.Test.MirrorCtx
  alias Aurora.UixWeb.Test.Mirror.Handlers.HostRegistrar
  alias Aurora.UixWeb.Test.Mirror.Handlers.HostToggle
  alias Aurora.UixWeb.Test.Mirror.Variants.Renderers, as: RenderersVariant
  alias Phoenix.LiveViewTest.View

  @inactive "#auix-product-form input[type=checkbox][name='product[inactive]']"
  @deleted "#auix-product-form input[type=checkbox][name='product[deleted]']"
  @first_show_link "tr[id^='products']:nth-of-type(1) td:nth-child(2) a[name='auix-show-product']"
  @first_edit_link "tr[id^='products']:nth-of-type(1) a[name='auix-edit-product']"
  @first_delete_link "tr[id^='products']:nth-of-type(1) a[name='auix-delete-product']"
  @download_button "button[phx-click='auix_download_upload']"
  @form_next_record_link "#auix-product-form .auix-record-navigator-bar a[phx-value-index='1']"

  test "a product is created with every field type", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_1" => location} = create_sample_product_locations(2, :test)

      {:ok, view, _html} = live(conn, mirror_path(backend, "form", "products", "/new"))
      assert has_element?(view, ".auix-form-container")
      assert has_element?(view, "[name='auix-form-footer-actions']")
      assert has_element?(view, "textarea[name='product[description]']")

      view
      |> form("#auix-product-form",
        product: %{
          reference: "f-1",
          name: "Form one",
          description: "Long text",
          quantity_initial: "5",
          units_per_box: "12",
          margin: "0.25",
          list_price: "9.99",
          released_on: "2026-01-15",
          opens_at: "08:30",
          audited_at: "2026-01-15T10:00",
          discontinued_at: "2026-02-01T12:00",
          status: "online_only",
          grade: "premium",
          inactive: "true",
          labels: ["", "fragile", "hazardous"],
          product_location_id: location.id
        }
      )
      |> render_submit()

      product = Repo.get_by!(MirrorCtx.Product, reference: "f-1")
      assert Decimal.equal?(product.quantity_initial, Decimal.new("5"))

      # A date or a number no input sends is not taken: the form stays alive, the save writes
      # the other values, and no record is left that its own pages cannot show.
      odd = %{
        "audited_at" => "-0001-01-01T00:00",
        "discontinued_at" => "-0001-01-01T00:00:00Z",
        "released_on" => "-9999-01-01",
        "margin" => String.duplicate("9", 400)
      }

      {:ok, odd_view, _html} = live(conn, mirror_path(backend, "form", "products", "/new"))
      odd_form = with_target(odd_view, "#auix-product-new-modal [data-phx-component]")
      assert is_binary(render_click(odd_form, "validate", %{"product" => odd}))

      render_click(odd_form, "save", %{
        "product" =>
          Map.merge(odd, %{"reference" => "f-odd", "name" => "Odd", "quantity_initial" => "1"})
      })

      assert %{audited_at: nil, discontinued_at: nil, released_on: nil, margin: nil, id: odd_id} =
               Repo.get_by!(MirrorCtx.Product, reference: "f-odd")

      # A stored date-time outside the years an input shows opens as its text.
      MirrorCtx.Product
      |> Repo.get!(odd_id)
      |> Ecto.Changeset.change(audited_at: ~N[-0001-01-01 00:00:00])
      |> Repo.update!()

      for {page, name} <- [{"edit", "product[audited_at]"}, {"show", "audited_at"}] do
        assert {:ok, stored_view, _html} =
                 live(conn, mirror_path(backend, "form", "products", "/#{odd_id}/#{page}"))

        assert has_element?(stored_view, "input[name='#{name}'][value='-0001-01-01 00:00:00']")
      end

      # A year of more digits and a long number reach the backend, which answers with its own
      # message or takes them: the form drops neither in silence.
      {:ok, long_view, _html} = live(conn, mirror_path(backend, "form", "products", "/new"))
      long_form = with_target(long_view, "#auix-product-new-modal [data-phx-component]")
      long = %{"reference" => "f-long", "name" => "Long", "quantity_initial" => "1"}

      render_click(long_form, "save", %{
        "product" => Map.put(long, "released_on", "20245-01-15")
      })

      refute Repo.get_by(MirrorCtx.Product, reference: "f-long")

      render_click(long_form, "save", %{
        "product" => Map.put(long, "margin", "0." <> String.duplicate("1", 120))
      })

      assert_in_delta Repo.get_by!(MirrorCtx.Product, reference: "f-long").margin, 0.1111, 0.001

      assert product.units_per_box == 12
      assert product.margin == 0.25
      assert Decimal.equal?(product.list_price, Decimal.new("9.99"))
      assert product.released_on == ~D[2026-01-15]
      assert product.opens_at == ~T[08:30:00]
      assert product.audited_at == ~N[2026-01-15 10:00:00]
      assert product.discontinued_at == ~U[2026-02-01 12:00:00Z]
      assert product.status == "online_only"
      assert product.grade == :premium
      assert product.inactive == true
      assert product.deleted == false
      assert product.labels == [:fragile, :hazardous]
      assert product.product_location_id == location.id

      {:ok, index_view, _html} = live(conn, mirror_path(backend, "form", "products"))
      assert has_element?(index_view, "td", "f-1")
      assert has_element?(index_view, "td", "Fragile, Hazardous")
    end)
  end

  test "the new form validates, saves and lists the product without a remount", %{conn: conn} do
    each_backend(fn backend ->
      {:ok, view, _html} = live(conn, mirror_path(backend, "options", "products", "/new"))

      assert has_element?(
               view,
               "div#auix-product-new-modal .auix-header-subtitle strong",
               "Product's"
             )

      assert has_element?(
               view,
               "div#auix-product-new-modal .auix-header-subtitle",
               "values properly"
             )

      assert has_element?(view, "div#auix-product-new-modal header", "Add a Product")

      view
      |> form("#auix-product-form",
        product: %{reference: "test-first", name: "This is the first test"}
      )
      |> render_change()

      assert_blank_error(view, backend)

      view
      |> form("#auix-product-form", product: %{quantity_initial: 11})
      |> render_submit()

      {:ok, index_view, _html} = live(conn, mirror_path(backend, "options", "products"))
      assert has_element?(index_view, ".auix-header-title", "The Products Listing")
      assert has_element?(index_view, "td", "test-first")

      {:ok, view, _html} = live(conn, mirror_path(backend, "options", "products", "/new"))
      unique_reference = "test-#{System.system_time(:nanosecond)}"

      view
      |> form("#auix-product-form",
        product: %{
          reference: unique_reference,
          name: "This is the second test",
          quantity_initial: 11
        }
      )
      |> render_submit()

      # The parent index only refreshes once it processes the `:saved` handle_info message,
      # which is queued after the "save" event's own reply. A follow-up render/1 call queues
      # behind it in the same process mailbox, so it deterministically observes the refresh.
      _ = render(view)
      refute has_element?(view, ".auix-items-table-empty")
      assert has_element?(view, "td", unique_reference)
    end)
  end

  test "the index lists its columns and its links open the new, show and edit pages", %{
    conn: conn
  } do
    each_backend(fn backend ->
      create_sample_products(5, :test)
      index_path = mirror_path(backend, "options", "products")

      {:ok, view, html} = live(conn, index_path)
      assert has_element?(view, ".auix-header-title", "The Products Listing")
      assert has_element?(view, "a[name='auix-new-product']", "New Product")

      assert html
             |> LazyHTML.from_document()
             |> LazyHTML.query("thead tr th[name='auix-column-label']")
             |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
             |> List.delete_at(0) == [
               "Id",
               "Reference",
               "Name",
               "Description",
               "Quantity At Hand",
               "Product Location Id"
             ]

      assert has_element?(view, @first_show_link)
      assert has_element?(view, @first_edit_link)
      assert has_element?(view, @first_delete_link)

      view |> element("a[name='auix-new-product']") |> render_click()
      assert has_element?(view, "[name='auix-save-product']")

      assert has_element?(
               view,
               "div#auix-product-new-modal-container div button[phx-click*='exec']"
             )

      {:ok, view, _html} = live(conn, index_path)
      view |> element(@first_show_link) |> render_click()
      assert has_element?(view, ".auix-header-title", "Details for Product")
      # The show layout sets a nil page_subtitle.
      refute has_element?(view, "#auix-product-show-modal .auix-header-subtitle")
      assert has_element?(view, "a[name='auix-edit-product']")
      assert has_element?(view, "div[name='auix-show-navigate-back'] a:nth-of-type(1)")

      assert has_element?(view, "#auix-product-show-modal a[name='auix-edit-product']")
      view |> element("#auix-product-show-modal a[name='auix-edit-product']") |> render_click()
      assert has_element?(view, "[name='auix-save-product']")

      {:ok, view, _html} = live(conn, index_path)
      view |> element(@first_edit_link) |> render_click()
      assert has_element?(view, "[name='auix-save-product']")

      assert has_element?(
               view,
               "div#auix-product-edit-modal header .auix-header-title",
               "Modify Product: #item_"
             )

      assert has_element?(
               view,
               "div#auix-product-edit-modal header .auix-header-subtitle",
               "Entries are validated before saving"
             )
    end)
  end

  test "a product is edited from the index and from the show view", %{conn: conn} do
    each_backend(fn backend ->
      products = create_sample_products(3, :test, %{quantity_initial: 1})

      %{"id_1" => _first_location, "id_2" => second_location} =
        create_sample_product_locations(2, :test)

      %{"id_test-1" => first, "id_test-2" => second} = products

      {:ok, view, _html} = live(conn, mirror_path(backend, "form", "products"))

      view
      |> element(
        ".auix-items-table-action-cell a[name='auix-edit-product'][phx-value-route_path$='#{first.id}/edit']"
      )
      |> render_click()

      assert has_element?(view, "input[name='product[name]'][value='#{first.name}']")
      assert has_element?(view, "input[name='product[reference]'][value='#{first.reference}']")

      submit_edit(view, second_location.id)
      assert_edited(first.id, second_location.id)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{second.id}/show"))

      view
      |> element("a[name='auix-edit-product'][phx-value-route_path$='#{second.id}/show-edit']")
      |> render_click()

      submit_edit(view, second_location.id)
      assert_edited(second.id, second_location.id)
    end)

    check_a_save_writes_only_the_fields_the_form_offers_for_editi(conn)
    check_a_control_of_the_host_s_own_reaches_the_save_under_a_na(conn)
    check_a_form_that_submits_nothing_under_its_own_name_still_sa(conn)
  end

  test "a product is deleted from the index", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => first} = create_sample_products(5, :test)

      {:ok, view, _html} = live(conn, mirror_path(backend, "options", "products"))

      assert has_element?(view, "#{@first_delete_link}[data-confirm*='Are you sure?']")
      assert has_element?(view, "#{@first_delete_link}[phx-click*='event'][phx-click*='delete']")

      render_click(view, "delete", %{"id" => first.id})

      refute has_element?(view, "#products-#{first.id}")
      assert Repo.get(MirrorCtx.Product, first.id) == nil
    end)
  end

  test "a blank required field keeps the form open and marks the field", %{conn: conn} do
    each_backend(fn backend ->
      {:ok, view, _html} = live(conn, mirror_path(backend, "form", "products", "/new"))

      view
      |> form("#auix-product-form", product: %{reference: "r", name: ""})
      |> render_submit()

      assert Repo.aggregate(MirrorCtx.Product, :count) == 0

      assert has_element?(view, "#auix-product-form .auix-error-message")
      assert_blank_error(view, backend)

      %{"id_test-1" => product} = create_sample_products(1, :test)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{product.id}/edit"))

      view
      |> form("#auix-product-form", product: %{name: ""})
      |> render_submit()

      assert has_element?(view, "#auix-product-form")
      assert Repo.get!(MirrorCtx.Product, product.id).name == "Item test-1"

      assert has_element?(view, "#auix-product-form .auix-error-message")
    end)

    check_a_changeset_error_lists_its_message_whatever_placeholde()
  end

  test "form inputs and show inputs carry the classes the theme targets", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => product} = create_sample_products(1, :test)

      {:ok, edit_view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{product.id}/edit"))

      assert has_element?(
               edit_view,
               ".auix-form-field-container input.auix-input[name='product[name]']"
             )

      {:ok, show_view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{product.id}/show"))

      assert has_element?(show_view, ".auix-show-content input.auix-input[disabled]")
    end)
  end

  test "a copyable input renders its copy button and warns without an id" do
    html = render_input(%{type: "text", id: "my-field", copyable: true})

    assert html
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("[data-auix-copy-target='my-field']")
           |> Enum.any?()

    assert html
           |> LazyHTML.from_fragment()
           |> LazyHTML.query("[phx-hook='AuixCopyToClipboard']")
           |> Enum.any?()

    refute copy_warning?(fn -> render_input(%{type: "text", id: "my-field", copyable: true}) end)

    assert copy_warning?(fn ->
             with_warning_level(fn -> render_input(%{type: "text", id: nil, copyable: true}) end)
           end)

    assert copy_warning?(fn ->
             with_warning_level(fn ->
               render_input(%{type: "textarea", id: nil, copyable: true})
             end)
           end)

    refute copy_warning?(fn ->
             render_input(%{
               type: "checkbox",
               id: nil,
               name: "my-check",
               value: false,
               checked: false,
               copyable: false
             })
           end)
  end

  test "success and warning flashes render with their class and icon", %{conn: conn} do
    each_backend(fn backend ->
      create_sample_products(1, :test)

      {:ok, view, _html} = live(conn, mirror_path(backend, "form-options", "products"))

      refute has_element?(view, "#flash-success")
      refute has_element?(view, "#flash-warning")

      render_click(view, "flash_kinds", %{})

      assert has_element?(view, "#flash-success.auix-flash--success", "Saved")
      assert has_element?(view, "#flash-success .hero-check-circle-mini")
      assert has_element?(view, "#flash-warning.auix-flash--warning", "Check")
      assert has_element?(view, "#flash-warning .hero-exclamation-triangle-mini")
    end)
  end

  test "the discard guard holds a changed form", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => product, "id_test-2" => next_product} = create_sample_products(2, :test)
      edit_path = mirror_path(backend, "form", "products", "/#{product.id}/edit")
      next_edit_path = mirror_path(backend, "form", "products", "/#{next_product.id}/edit")

      {:ok, view, _html} = live(conn, edit_path)
      assert has_element?(view, "#auix-product-edit-modal[data-cancel*='auix_request_close']")
      refute has_element?(view, "#auix-product-edit-modal[data-cancel*='phx-remove']")

      {:ok, show_view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{product.id}/show"))

      assert has_element?(show_view, "#auix-product-show-modal[data-cancel*='auix_route_back']")

      {:ok, view, _html} = live(conn, edit_path)
      request_close(view)
      refute has_element?(view, "#auix-product-edit-modal")
      refute has_element?(view, "#auix-product-discard-confirm-modal")
      refute has_element?(view, "button.auix-button--danger")

      view = open_changed_edit(conn, edit_path)
      request_close(view)
      assert has_element?(view, "#auix-product-edit-modal")

      assert has_element?(
               view,
               "#auix-product-discard-confirm-modal button[name='auix-keep-editing']"
             )

      assert has_element?(
               view,
               "#auix-product-discard-confirm-modal button.auix-button--danger[name='auix-discard-changes']"
             )

      view |> element("button[name='auix-keep-editing']") |> render_click()
      refute has_element?(view, "#auix-product-discard-confirm-modal")

      assert has_element?(
               view,
               "#auix-product-edit-modal input[name='product[name]'][value='Changed name']"
             )

      view = open_changed_edit(conn, edit_path)
      request_close(view)
      view |> element("button[name='auix-discard-changes']") |> render_click()
      refute has_element?(view, "#auix-product-edit-modal")
      assert Repo.get!(MirrorCtx.Product, product.id).name == "Item test-1"

      {:ok, view, _html} = live(conn, edit_path)
      view |> element(@form_next_record_link) |> render_click()
      assert_patch(view, next_edit_path)

      view = open_changed_edit(conn, edit_path)
      view |> element(@form_next_record_link) |> render_click()

      assert has_element?(
               view,
               "#auix-product-discard-confirm-modal .auix-discard-confirm-message",
               "move to another record"
             )

      view |> element("button[name='auix-keep-editing']") |> render_click()
      refute has_element?(view, "#auix-product-discard-confirm-modal")

      assert has_element?(
               view,
               "#auix-product-edit-modal input[name='product[name]'][value='Changed name']"
             )

      view |> element(@form_next_record_link) |> render_click()
      view |> element("button[name='auix-discard-changes']") |> render_click()
      assert_patch(view, next_edit_path)

      view = open_changed_edit(conn, edit_path)
      request_close(view)
      request_close(view)
      refute has_element?(view, "#auix-product-discard-confirm-modal")
      assert has_element?(view, "#auix-product-edit-modal")

      {:ok, view, _html} = live(conn, mirror_path(backend, "form", "products", "/new"))

      view
      |> form("#auix-product-form", product: %{name: "Brand new"})
      |> render_change()

      request_close(view, :new)
      assert has_element?(view, "#auix-product-new-modal")
      assert has_element?(view, "#auix-product-discard-confirm-modal")

      {:ok, view, _html} = live(conn, mirror_path(backend, "form", "products", "/new"))
      request_close(view, :new)
      path = assert_patch(view)
      assert String.starts_with?(path, mirror_path(backend, "form", "products", "?"))

      view =
        open_changed_edit(
          conn,
          mirror_path(backend, "form-options", "products", "/#{product.id}/edit")
        )

      request_close(view)
      refute has_element?(view, "#auix-product-discard-confirm-modal")
      refute has_element?(view, "#auix-product-edit-modal")
    end)
  end

  test "select and enum fields render one option per value", %{conn: conn} do
    each_backend(fn backend ->
      {:ok, view, _html} = live(conn, mirror_path(backend, "form", "products", "/new"))

      assert has_element?(view, "select[name='product[status]']")

      for {value, index} <-
            Enum.with_index(~w(in_stock discontinued online_only in_store_only), 1) do
        assert has_element?(
                 view,
                 "select[name='product[status]'] option:nth-of-type(#{index})[value='#{value}']"
               )
      end

      assert count(view, "select[name='product[grade]'] option") == 3
    end)
  end

  test "a field the library cannot edit renders read-only", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => product} =
        create_sample_products(2, :test, fn
          1 -> %{labels: [:fragile, :hazardous]}
          _index -> %{}
        end)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "renderers", "products", "/#{product.id}/edit"))

      # Never an `<input type="unimplemented">`, which a browser silently renders as a text box.
      refute has_element?(view, "input[name='product[labels]']")
      refute has_element?(view, "input[type='unimplemented']")
      assert has_element?(view, "li", "fragile")
      assert has_element?(view, "li", "hazardous")

      {:ok, view, _html} = live(conn, mirror_path(backend, "renderers", "products", "/new"))
      assert has_element?(view, ".auix-selected-list-empty-msg")

      {:ok, view, _html} = live(conn, mirror_path(backend, "renderers", "products"))
      assert has_element?(view, "[name='auix-show-product']", "fragile, hazardous")
    end)
  end

  test "a multi-select checks, toggles, saves and shows its values", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_two-1" => two} = create_sample_products(1, :two, %{labels: [:fragile, :hazardous]})
      %{"id_one-1" => one} = create_sample_products(1, :one, %{labels: [:fragile]})
      %{"id_none-1" => none} = create_sample_products(1, :none, %{labels: []})

      {:ok, view, _html} = live(conn, mirror_path(backend, "form", "products", "/new"))
      assert has_element?(view, ".auix-multi-select-container")
      assert has_element?(view, "input[type='hidden'][name='product[labels][]']")
      refute has_element?(view, "select[multiple][name='product[labels][]']")

      for value <- ~w(fragile perishable hazardous) do
        assert has_element?(
                 view,
                 "input[type='checkbox'][name='product[labels][]'][value='#{value}']"
               )
      end

      view
      |> form("#auix-product-form", %{
        "product" => %{
          "reference" => "multi_ref",
          "name" => "Multi labels",
          "quantity_initial" => "5",
          "labels" => ["", "fragile", "perishable"]
        }
      })
      |> render_submit()

      assert %MirrorCtx.Product{labels: [:fragile, :perishable]} =
               Repo.get_by(MirrorCtx.Product, reference: "multi_ref")

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{two.id}/edit"))

      assert checked_values(view) == ["fragile", "hazardous"]

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{one.id}/edit"))

      assert toggle_state(view) == :mixed
      toggle_all(view, "true")
      assert checked_values(view) == ["fragile", "perishable", "hazardous"]
      assert toggle_state(view) == :all
      toggle_all(view, "false")
      assert checked_values(view) == []
      assert toggle_state(view) == :none

      # Toggle-all applies only to a multiple select or many-to-many of the form; any other name
      # selects nothing, instead of crashing the view.
      for name <- ["reference", "not_a_field_of_any_resource"] do
        view
        |> element("#auix-product-form")
        |> render_change(%{
          "_target" => ["auix_toggle_all__#{name}"],
          "auix_toggle_all__#{name}" => "true"
        })
      end

      assert checked_values(view) == []

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{two.id}/show"))

      assert selected_items(view) == ["Fragile", "Hazardous"]
      refute has_element?(view, "input[type='checkbox'][name='product[labels][]']")

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{none.id}/show"))

      assert has_element?(
               view,
               "#auix-multi-select-labels-show-options .auix-selected-list-empty-msg",
               "No options to show"
             )
    end)
  end

  test "multi-select label, header and footer actions are replaced and added", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => product} = create_sample_products(1, :test, %{labels: [:fragile]})

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form-options", "products", "/#{product.id}/edit"))

      refute has_element?(view, "input#auix-multi-select-toggle_all-labels")

      assert has_element?(
               view,
               ".auix-checkbox-group-label-actions button[name='auix-custom-label-labels']"
             )

      assert has_element?(
               view,
               ".auix-checkbox-group-actions button[name='auix-custom-header-labels']"
             )

      assert has_element?(
               view,
               "[name='auix-multi-select-footer-actions-labels'] button[name='auix-custom-footer-labels']"
             )
    end)
  end

  test "booleans keep their checked state in the edit form", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_inactive-1" => inactive} = create_sample_products(1, :inactive, %{inactive: true})
      %{"id_deleted-1" => deleted} = create_sample_products(1, :deleted, %{deleted: true})

      %{"id_unchecked-1" => unchecked} =
        create_sample_products(1, :unchecked, %{inactive: false, deleted: false})

      %{"id_both-1" => both} =
        create_sample_products(1, :both, %{inactive: true, deleted: true})

      {:ok, view, _html} = live(conn, edit_path(backend, inactive))
      assert has_element?(view, "#{@inactive}[checked]")

      {:ok, view, _html} = live(conn, edit_path(backend, deleted))
      assert has_element?(view, "#{@deleted}[disabled][checked]")

      {:ok, view, _html} = live(conn, edit_path(backend, unchecked))
      assert has_element?(view, @inactive)
      assert has_element?(view, @deleted)
      refute has_element?(view, "#{@inactive}[checked]")
      refute has_element?(view, "#{@deleted}[checked]")

      {:ok, view, _html} = live(conn, mirror_path(backend, "form", "products"))

      view
      |> element(
        ".auix-items-table-action-cell a[name='auix-edit-product'][phx-value-route_path$='#{both.id}/edit']"
      )
      |> render_click()

      assert_checked(view)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{both.id}/show"))

      view
      |> element("a[name='auix-edit-product'][phx-value-route_path$='#{both.id}/show-edit']")
      |> render_click()

      assert_checked(view)
    end)
  end

  test "an upload field renders its file input, lists a selected file and cancels it", %{
    conn: conn
  } do
    field_with_upload = %Field{key: :image, upload: %Upload{allow: [], consume: & &1}}
    field_without = %Field{key: :name, data: %{}}

    auix = %{
      configurations: %{
        product: %{resource_config: %{fields: %{image: field_with_upload, name: field_without}}}
      },
      resource_name: :product
    }

    result = BasicHelpers.upload_fields(auix)
    assert length(result) == 1
    assert hd(result).key == :image

    assert BasicHelpers.upload_fields(%{
             configurations: %{product: %{resource_config: %{fields: %{name: field_without}}}},
             resource_name: :product
           }) == []

    each_backend(fn backend ->
      new_path = mirror_path(backend, "uploads", "products", "/new")

      {:ok, view, _html} = live(conn, new_path)
      assert has_element?(view, "input[type='file'][name='image']")
      assert has_element?(view, "[data-phx-upload-ref]")
      refute has_element?(view, ".auix-upload-entry")
      assert has_element?(view, "input[name$='[name]']")
      assert has_element?(view, "input[name$='[reference]']")

      # A validate cycle re-runs the form update path; an unguarded second
      # allow_upload/3 for the same name would raise ArgumentError here.
      view
      |> form("#auix-product-form", product: %{name: "Re-render"})
      |> render_change()

      assert has_element?(view, "input[type='file'][name='image']")

      {:ok, view, _html} = live(conn, new_path)
      upload_file(view, :image, "cancel.png", "cancel-me")
      assert has_element?(view, ".auix-upload-entry")

      # A field the form has no upload for cancels nothing, instead of crashing the view.
      view
      |> element("button[phx-click='auix_cancel_upload']")
      |> render_click(%{"field" => "not_an_upload"})

      assert has_element?(view, ".auix-upload-entry")

      view
      |> element("button[phx-click='auix_cancel_upload']")
      |> render_click()

      refute has_element?(view, ".auix-upload-entry")
    end)

    check_an_event_the_form_or_the_show_view_does_not_expect_or_a(conn)
  end

  test "a save persists what consume returns, keeps the stored value without a file, and aborts on an error",
       %{conn: conn} do
    each_backend(fn backend ->
      new_path = mirror_path(backend, "uploads", "products", "/new")
      content = "fake-png-binary-content"

      {:ok, view, _html} = live(conn, new_path)
      upload_file(view, :image, "test.png", content)
      submit_upload(view, "upload-test")
      assert Repo.get_by!(MirrorCtx.Product, reference: "upload-test").image == content

      {:ok, view, _html} = live(conn, new_path)
      submit_upload(view, "no-upload-test")
      assert is_nil(Repo.get_by!(MirrorCtx.Product, reference: "no-upload-test").image)

      {:ok, view, _html} = live(conn, new_path)
      upload_file(view, :description, "test.png", content)
      submit_upload(view, "socket-aware-upload")

      # The arity-2 consumer prefixes the binary with the live_action assign value.
      assert Repo.get_by!(MirrorCtx.Product, reference: "socket-aware-upload").description ==
               "new:#{content}"

      {:ok, view, _html} = live(conn, new_path)
      upload_file(view, :status, "bad.png", content)
      submit_upload(view, "error-upload")
      assert has_element?(view, "#flash-error", "bad file")
      assert Repo.get_by(MirrorCtx.Product, reference: "error-upload") == nil

      # An upload field's value comes only from its consume: a value in the params is dropped.
      stored = insert_product("stored-image", %{image: "stored-bytes"})
      {:ok, view, _html} = live(conn, upload_path(backend, stored, "edit"))

      view
      |> element("#auix-product-form")
      |> render_submit(%{"product" => %{"name" => "Renamed", "image" => "forged-bytes"}})

      assert Repo.get!(MirrorCtx.Product, stored.id).image == "stored-bytes"
    end)
  end

  test "a stored file shows as a card with its description, a download button and a replace button",
       %{conn: conn} do
    image = "[data-upload-field='image']"
    thumbnail = "[data-upload-field='thumbnail']"

    each_backend(fn backend ->
      with_image = insert_product("with-image", %{image: "fake-image-binary"})
      with_thumbnail = insert_product("with-thumbnail", %{thumbnail: "the-file-bytes"})
      no_file = insert_product("no-file", %{})

      # Without :file_info the card is named after the field label and shows no type or size.
      {:ok, view, _html} = live(conn, upload_path(backend, with_image, "show"))
      assert has_element?(view, "#{image} .auix-upload-file .auix-upload-file-name", "Image")
      refute has_element?(view, "#{image} .auix-upload-file-meta")
      refute has_element?(view, @download_button)
      refute has_element?(view, "input[type='file']")
      refute has_element?(view, ".auix-upload-file-replace")

      {:ok, view, _html} = live(conn, upload_path(backend, with_image, "edit"))
      refute has_element?(view, @download_button)
      assert has_element?(view, "#{image} .auix-upload-file label.auix-upload-file-replace[for]")
      refute has_element?(view, "#{image} .auix-upload-picker")
      assert has_element?(view, "#{image} input[type='file'].auix-upload-input")

      {:ok, view, _html} = live(conn, upload_path(backend, no_file, "show"))
      refute has_element?(view, @download_button)
      refute has_element?(view, "#{thumbnail} .auix-upload-file")
      assert has_element?(view, "#{thumbnail} span.auix-upload-empty", "No file")
      refute_push_event(view, "auix_download", _)

      {:ok, view, _html} = live(conn, upload_path(backend, no_file, "edit"))
      refute has_element?(view, @download_button)
      refute has_element?(view, "#{thumbnail} .auix-upload-file")
      assert has_element?(view, "#{thumbnail} label.auix-upload-picker[for]", "Choose file")
      assert has_element?(view, "#{thumbnail} .auix-upload-hint", "PNG, JPG")
      assert has_element?(view, "#{thumbnail} input[type='file']")

      {:ok, view, _html} = live(conn, upload_path(backend, with_thumbnail, "edit"))
      assert has_element?(view, "#{thumbnail} .auix-upload-file #{@download_button}")
      assert has_element?(view, "#{thumbnail} .auix-upload-file-replace")
      assert has_element?(view, "#{thumbnail} input[type='file']")

      {:ok, view, _html} = live(conn, upload_path(backend, with_thumbnail, "show"))
      assert has_element?(view, "#{thumbnail} .auix-upload-file-name", "image.png")
      assert has_element?(view, "#{thumbnail} .auix-upload-file-meta", "PNG · 14 bytes")
      assert has_element?(view, "#{thumbnail} .auix-upload-file #{@download_button}")

      # A field without an upload downloads nothing, instead of crashing the view.
      view |> element(@download_button) |> render_click(%{"field" => "not_an_upload_field"})
      refute_push_event(view, "auix_download", _)

      view |> element(@download_button) |> render_click()
      assert_push_event(view, "auix_download", %{name: "image.png", data: data})
      assert Base.decode64!(data) == "the-file-bytes"

      # A field the handler hides with `:fields_to_reject` is not served either.
      {_cid, _module, show_assigns, _private, _prints} =
        :sys.get_state(view.pid).components
        |> elem(0)
        |> Map.values()
        |> Enum.find(&is_map_key(elem(&1, 2).auix, :upload_downloadable))

      show_socket = %Phoenix.LiveView.Socket{assigns: show_assigns}
      hiding = put_in(show_socket.assigns.auix[:fields_to_reject], [:thumbnail])

      refute BasicHelpers.download_upload(show_socket, "thumbnail") == show_socket
      assert BasicHelpers.download_upload(hiding, "thumbnail") == hiding

      # A file `downloadable?` withholds is not served when the event is sent without the button.
      locked = insert_product("locked-file", %{thumbnail: "locked-bytes"})
      {:ok, view, _html} = live(conn, upload_path(backend, locked, "show"))
      refute has_element?(view, @download_button)

      view
      |> with_target("#auix-product-show-modal [data-phx-component]")
      |> render_click("auix_download_upload", %{"field" => "thumbnail"})

      refute_push_event(view, "auix_download", _)

      # Nor is the file of a field the layout omits: it renders nothing.
      hidden = insert_product("hidden-file", %{image: "hidden-bytes"})

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "index", "products", "/#{hidden.id}/edit"))

      refute has_element?(view, "[data-upload-field='image']")

      view
      |> with_target("#auix-product-edit-modal [data-phx-component]")
      |> render_click("auix_download_upload", %{"field" => "image"})

      refute_push_event(view, "auix_download", _)
    end)
  end

  test "custom renderers replace the field in index, show and form", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => product} = create_sample_products(1, :test)

      {:ok, view, _html} = live(conn, mirror_path(backend, "renderers", "products"))
      assert has_element?(view, "span.auix-index-marker", "IDX:Item test-1")
      assert has_element?(view, "td", "item_test-1")
      refute has_element?(view, "span.auix-generic-renderer")

      assert has_element?(
               view,
               "span.auix-index-cols-marker",
               "COL:This is the item test-1 as described."
             )

      assert has_element?(view, "th[name='auix-column-label']", "ZZZ_CustomRef")

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "renderers", "products", "/#{product.id}/show"))

      assert has_element?(view, "span.auix-show-marker", "SHOW:Item test-1")
      assert has_element?(view, "span.auix-generic-renderer", "GENERIC:item_test-1")

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "renderers", "products", "/#{product.id}/edit"))

      assert has_element?(view, "span.auix-edit-marker", "EDIT:Item test-1")
      assert has_element?(view, "span.auix-generic-renderer", "GENERIC:item_test-1")
      assert has_element?(view, "input[name='product[quantity_initial]']")
      assert has_element?(view, "input[name='product[quantity_initial]'][readonly]")
    end)

    check_a_save_passes_a_field_a_renderer_of_the_host_s_own_writ(conn)
  end

  test "predefined renderers render in index, show and form", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => product} =
        create_sample_products(1, :test, %{
          reference: "#3366ff",
          inactive: true,
          status: "shipped",
          quantity_at_hand: Decimal.new(50),
          cost: Decimal.new(3)
        })

      %{"id_show-1" => show_product} =
        create_sample_products(1, :show, %{
          inactive: false,
          status: "in_stock",
          quantity_at_hand: Decimal.new(50),
          cost: Decimal.new(3)
        })

      {:ok, view, _html} = live(conn, mirror_path(backend, "predefined-renderers", "products"))
      assert has_element?(view, "input[type=checkbox][disabled][checked].auix-toggle-switch")
      assert has_element?(view, "span.auix-badge", "shipped")
      assert has_element?(view, "span.auix-color[style*='background-color']")
      assert has_element?(view, "div.auix-progress .auix-progress-bar")
      assert has_element?(view, "div.auix-progress .auix-progress-label", "50%")
      # :url renders as plain text in :index — no clickable link competing with row navigation.
      refute has_element?(view, "a.auix-url")
      assert has_element?(view, "span.auix-rating .auix-rating-star--on")

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "predefined-renderers", "products", "/#{show_product.id}/show")
        )

      assert has_element?(
               view,
               "#auix-product-show-modal .auix-show-field input[type=checkbox][disabled].auix-toggle-switch"
             )

      refute has_element?(
               view,
               "#auix-product-show-modal input[type=checkbox][disabled][checked].auix-toggle-switch"
             )

      assert has_element?(
               view,
               "#auix-product-show-modal .auix-show-field .auix-label",
               "Toggle switch"
             )

      assert has_element?(
               view,
               "#auix-product-show-modal .auix-show-field span.auix-badge",
               "in_stock"
             )

      assert has_element?(view, "#auix-product-show-modal .auix-show-field .auix-label", "Badge")

      assert has_element?(
               view,
               "#auix-product-show-modal .auix-show-field span.auix-color",
               "item_show-1"
             )

      assert has_element?(view, "#auix-product-show-modal .auix-show-field .auix-label", "Colour")

      assert has_element?(
               view,
               "#auix-product-show-modal .auix-show-field .auix-label",
               "Progress bar"
             )

      assert has_element?(
               view,
               "#auix-product-show-modal div.auix-progress .auix-progress-label",
               "50%"
             )

      assert has_element?(view, "#auix-product-show-modal .auix-show-field .auix-label", "URL")
      assert has_element?(view, "#auix-product-show-modal a.auix-url")
      assert has_element?(view, "#auix-product-show-modal span.auix-rating .auix-rating-star--on")

      # A stored value with a scheme a link refuses shows as text, not as a link, and one that
      # is no colour is not written into a style.
      %{"id_script-1" => scripted} =
        create_sample_products(1, :script, %{
          description: "javascript:alert(1)",
          reference: "red;position:fixed;inset:0"
        })

      {:ok, scripted_view, _html} =
        live(
          conn,
          mirror_path(backend, "predefined-renderers", "products", "/#{scripted.id}/show")
        )

      refute has_element?(scripted_view, "#auix-product-show-modal a.auix-url")
      refute has_element?(scripted_view, "span.auix-color[style*='position']")
      assert has_element?(scripted_view, "span.auix-color", "red;position:fixed;inset:0")

      assert has_element?(
               scripted_view,
               "#auix-product-show-modal .auix-show-field span",
               "javascript:alert(1)"
             )

      assert has_element?(view, "#auix-product-show-modal .auix-show-field .auix-label", "Rating")

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "predefined-renderers", "products", "/#{product.id}/edit")
        )

      assert has_element?(view, "input[type=checkbox][checked].auix-toggle-switch")
      assert has_element?(view, "input[type=color]")
      # Read-only renderers (:badge, :progress_bar, :url) delegate the form layout to the
      # default input — a badge/bar/link would never be an input.
      assert has_element?(view, "[name='product[status]']")
      assert has_element?(view, "[name='product[quantity_at_hand]']")
      assert has_element?(view, "[name='product[description]']")
      assert has_element?(view, "input[type=radio].auix-rating-radio[value='3']")
      assert has_element?(view, "input[type=radio].auix-rating-radio[value='3'][checked]")
    end)
  end

  test "a renderer atom resolves to its slot, a host registrar overrides it, and an unknown atom falls back" do
    each_backend(fn _backend ->
      field = %Field{renderer: :toggle_switch}
      assert Renderers.resolve(field, :show) == (&Predefined.ToggleSwitch.render/1)
      assert Renderers.resolve(field, :form) == (&Predefined.ToggleSwitch.render/1)

      field = %Field{renderer: :toggle_switch, index_renderer: :badge}
      assert Renderers.resolve(field, :index) == (&Predefined.Badge.render/1)

      assert Renderers.resolve(%Field{renderer: :toggle_switch}, :index) ==
               (&DefaultRenderer.render/1)

      assert Renderers.resolve(%Field{renderer: :not_a_renderer}, :show) ==
               (&DefaultRenderer.render/1)

      assert Renderers.resolve(%Field{}, :show) == (&DefaultRenderer.render/1)

      put_temporary_env(:renderers, HostRegistrar, fn ->
        assert Renderers.resolve(%Field{renderer: :toggle_switch}, :show) ==
                 (&HostToggle.render/1)

        assert Renderers.resolve(%Field{renderer: :badge}, :show) ==
                 (&Predefined.Badge.render/1)
      end)

      for name <- [
            :default_checkbox,
            :default_date,
            :default_datetime_local,
            :default_number,
            :default_select,
            :default_text,
            :default_textarea,
            :default_time
          ] do
        assert Map.fetch!(BuiltIn.renderers(), name) == (&Renderers.default/1)
      end
    end)
  end

  test "html_type tables resolve in their precedence", %{conn: conn} do
    each_backend(fn backend ->
      assert_resolver_tables()

      %{"id_test-1" => product} =
        create_sample_products(1, :test, %{inactive: true, quantity_at_hand: Decimal.new(3)})

      put_temporary_env(:html_type_renderers, %{checkbox: :toggle_switch}, fn ->
        {:ok, view, _html} = live(conn, mirror_path(backend, "renderers", "products"))
        assert has_element?(view, "input.auix-toggle-switch")
        assert has_element?(view, "input[type=checkbox][name='selected_check__#{product.id}']")

        {:ok, view, _html} =
          live(conn, mirror_path(backend, "renderers", "products", "/#{product.id}/show"))

        assert has_element?(view, "input[type=checkbox][disabled].auix-toggle-switch")
        assert has_element?(view, "input[type=checkbox][name='deleted']")

        {:ok, view, _html} =
          live(conn, mirror_path(backend, "renderers", "products", "/#{product.id}/edit"))

        assert has_element?(
                 view,
                 "input[type=checkbox][name='product[inactive]'].auix-toggle-switch"
               )
      end)

      {:ok, view, _html} = live(conn, mirror_path(backend, "renderer-module-table", "products"))
      assert has_element?(view, "input.auix-toggle-switch")
      assert has_element?(view, "input[type=checkbox][name='selected_check__#{product.id}']")

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "renderer-module-table", "products", "/#{product.id}/show")
        )

      assert has_element?(view, "input[type=checkbox][disabled].auix-toggle-switch")

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "renderer-module-table", "products", "/#{product.id}/edit")
        )

      assert has_element?(
               view,
               "input[type=checkbox][name='product[inactive]'].auix-toggle-switch"
             )

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "renderer-precedence", "products", "/#{product.id}/show"))

      assert has_element?(view, "input[type=checkbox][disabled].auix-toggle-switch")
      assert has_element?(view, "input[type=checkbox][name='deleted']")
      assert has_element?(view, "span.auix-rating")
      refute has_element?(view, "div.auix-progress")
      refute has_element?(view, "span.auix-badge")

      {:ok, view, _html} = live(conn, mirror_path(backend, "renderer-precedence", "products"))
      refute has_element?(view, ".auix-toggle-switch")
      assert has_element?(view, "span.auix-rating")

      assert BasicHelpers.html_type_renderers(
               %{configurations: %{}, resource_name: :missing},
               :show
             ) == []
    end)
  end

  test "form header and footer actions are added and inserted", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => product} = create_sample_products(1, :test)

      {:ok, view, html} =
        live(conn, mirror_path(backend, "form-options", "products", "/#{product.id}/edit"))

      assert has_element?(view, "[name='auix-form-header-actions']")

      assert texts(html, "div[name='auix-form-header-actions'] [name='auix-save-product']") == [
               "Custom Save Product"
             ]

      assert texts(html, "div[name='auix-form-footer-actions'] [name='auix-save-product']") == [
               "Custom Footer Save Product",
               "Save Product"
             ]
    end)
  end

  test "form and show actions show their icons and keep their labels", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => product} = create_sample_products(1, :test)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form-options", "products", "/#{product.id}/edit"))

      assert has_element?(
               view,
               "button[name='auix-save-product'][title='Save Product'][aria-label='Save Product'] span.auix-action-icon span.hero-bolt"
             )

      assert has_element?(
               view,
               "button[name='auix-save-product'] span.auix-action-label",
               "Save Product"
             )

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form-options", "products", "/#{product.id}/show"))

      assert has_element?(view, "[name='auix-show-header-actions']")

      assert has_element?(
               view,
               "a[name='auix-edit-product'][title='Edit Product'] span.auix-action-icon span.hero-pencil"
             )

      assert has_element?(
               view,
               "div[name='auix-show-navigate-back'] a[title='Back to Products'] span.auix-action-icon-text",
               "←"
             )

      assert has_element?(
               view,
               "div[name='auix-show-navigate-back'] a span.auix-action-label",
               "Back to Products"
             )
    end)
  end

  ## PRIVATE ##

  @spec assert_blank_error(View.t(), Aurora.UixWeb.Test.Scenario.backend()) :: true
  defp assert_blank_error(view, %{name: :ash}),
    do: assert(has_element?(view, ".auix-error-message", "is required"))

  defp assert_blank_error(view, %{name: :ctx}),
    do: assert(has_element?(view, ".auix-error-message", "can't be blank"))

  @spec submit_edit(View.t(), binary()) :: binary()
  defp submit_edit(view, location_id) do
    view
    |> form("#auix-product-form",
      product: %{
        name: "Edited name",
        description: "Edited text",
        quantity_initial: "7",
        units_per_box: "3",
        margin: "0.5",
        list_price: "1.5",
        released_on: "2026-03-10",
        opens_at: "17:45",
        audited_at: "2026-03-10T09:15",
        discontinued_at: "2026-04-01T08:00",
        status: "discontinued",
        grade: "clearance",
        inactive: "true",
        labels: ["", "perishable"],
        product_location_id: location_id
      }
    )
    |> render_submit()
  end

  @spec assert_edited(binary(), binary()) :: true
  defp assert_edited(id, location_id) do
    product = Repo.get!(MirrorCtx.Product, id)
    assert product.name == "Edited name"
    assert product.description == "Edited text"
    assert Decimal.equal?(product.quantity_initial, Decimal.new("7"))
    assert product.units_per_box == 3
    assert product.margin == 0.5
    assert Decimal.equal?(product.list_price, Decimal.new("1.5"))
    assert product.released_on == ~D[2026-03-10]
    assert product.opens_at == ~T[17:45:00]
    assert product.audited_at == ~N[2026-03-10 09:15:00]
    assert product.discontinued_at == ~U[2026-04-01 08:00:00Z]
    assert product.status == "discontinued"
    assert product.grade == :clearance
    assert product.inactive == true
    assert product.labels == [:perishable]
    assert product.product_location_id == location_id
  end

  @spec open_changed_edit(Plug.Conn.t(), binary()) :: View.t()
  defp open_changed_edit(conn, path) do
    {:ok, view, _html} = live(conn, path)

    view
    |> form("#auix-product-form", product: %{name: "Changed name"})
    |> render_change()

    view
  end

  # The form component root is the only element carrying `data-phx-component`; the form id
  # itself is not a component root, so `with_target/2` cannot resolve it.
  @spec request_close(View.t(), atom()) :: term()
  defp request_close(view, live_action \\ :edit) do
    view
    |> with_target("#auix-product-#{live_action}-modal [data-phx-component]")
    |> render_click("auix_request_close", %{})
  end

  @spec render_input(map()) :: binary()
  defp render_input(assigns) do
    defaults = %{
      name: "my-field",
      value: "",
      host_components: nil,
      errors: [],
      label: nil,
      fieldset_class: "",
      label_class: "",
      input_class: "",
      omit_label?: false
    }

    render_component(&CoreComponents.input/1, Map.merge(defaults, assigns))
  end

  @spec copy_warning?((-> term())) :: boolean()
  defp copy_warning?(fun),
    do: capture_log(fun) =~ "copyable input was rendered without a valid"

  @spec with_warning_level((-> term())) :: term()
  defp with_warning_level(fun) do
    Logger.configure(level: :warning)
    result = fun.()
    Logger.configure(level: :error)
    result
  end

  @spec count(View.t(), binary()) :: non_neg_integer()
  defp count(view, selector) do
    view
    |> render()
    |> LazyHTML.from_document()
    |> LazyHTML.query(selector)
    |> Enum.count()
  end

  @spec texts(binary(), binary()) :: list(binary())
  defp texts(html, selector) do
    html
    |> LazyHTML.from_document()
    |> LazyHTML.query(selector)
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
  end

  @spec toggle_all(View.t(), binary()) :: binary()
  defp toggle_all(view, state) do
    view
    |> form("#auix-product-form", %{"auix_toggle_all__labels" => state})
    |> render_change(%{"_target" => ["auix_toggle_all__labels"]})
  end

  @spec toggle_state(View.t()) :: :all | :none | :mixed
  defp toggle_state(view) do
    toggle =
      view
      |> render()
      |> LazyHTML.from_document()
      |> LazyHTML.query("input#auix-multi-select-toggle_all-labels")

    cond do
      LazyHTML.attribute(toggle, "checked") != [] -> :all
      toggle |> LazyHTML.attribute("class") |> to_string() =~ "auix-checkbox--mixed" -> :mixed
      true -> :none
    end
  end

  @spec checked_values(View.t()) :: list(binary())
  defp checked_values(view) do
    view
    |> render()
    |> LazyHTML.from_document()
    |> LazyHTML.query("input[type='checkbox'][name='product[labels][]'][checked]")
    |> Enum.map(&(&1 |> LazyHTML.attribute("value") |> List.first()))
  end

  @spec selected_items(View.t()) :: list(binary())
  defp selected_items(view) do
    view
    |> render()
    |> texts("#auix-multi-select-labels-show-options .auix-selected-list-item")
  end

  @spec edit_path(Aurora.UixWeb.Test.Scenario.backend(), struct()) :: binary()
  defp edit_path(backend, product),
    do: mirror_path(backend, "form", "products", "/#{product.id}/edit")

  @spec assert_checked(View.t()) :: true
  defp assert_checked(view) do
    assert has_element?(view, "#{@inactive}[checked]")
    assert has_element?(view, "#{@deleted}[disabled][checked]")
  end

  @spec upload_file(View.t(), atom(), binary(), binary()) :: term()
  defp upload_file(view, field, name, content) do
    view
    |> file_input("#auix-product-form", field, [
      %{
        last_modified: 1_594_171_879_000,
        name: name,
        content: content,
        size: byte_size(content),
        type: "image/png"
      }
    ])
    |> render_upload(name)
  end

  @spec submit_upload(View.t(), binary()) :: binary()
  defp submit_upload(view, reference) do
    view
    |> form("#auix-product-form",
      product: %{reference: reference, name: "Upload Test", quantity_initial: 0}
    )
    |> render_submit()
  end

  @spec insert_product(binary(), map()) :: MirrorCtx.Product.t()
  defp insert_product(reference, attrs) do
    MirrorCtx.Product
    |> struct(Map.merge(%{reference: reference, name: reference, quantity_initial: 0}, attrs))
    |> Repo.insert!()
  end

  @spec upload_path(Aurora.UixWeb.Test.Scenario.backend(), struct(), binary()) :: binary()
  defp upload_path(backend, product, action),
    do: mirror_path(backend, "uploads", "products", "/#{product.id}/#{action}")

  @spec put_temporary_env(atom(), term(), (-> term())) :: term()
  defp put_temporary_env(key, value, fun) do
    Application.put_env(:aurora_uix, key, value)
    on_exit(fn -> Application.delete_env(:aurora_uix, key) end)

    try do
      fun.()
    after
      Application.delete_env(:aurora_uix, key)
    end
  end

  @spec assert_resolver_tables() :: term()
  defp assert_resolver_tables do
    field = %Field{html_type: :checkbox}

    for layout_type <- [:index, :show, :form] do
      assert Renderers.resolve(field, layout_type, [%{checkbox: :toggle_switch}]) ==
               (&Predefined.ToggleSwitch.render/1)
    end

    slotted = %Field{html_type: :checkbox, renderer: :badge}
    tables = [%{checkbox: :toggle_switch}]
    assert Renderers.resolve(slotted, :show, tables) == (&Predefined.Badge.render/1)
    assert Renderers.resolve(slotted, :index, tables) == (&Predefined.ToggleSwitch.render/1)

    assert Renderers.resolve(field, :show, [%{checkbox: :badge}, %{checkbox: :toggle_switch}]) ==
             (&Predefined.Badge.render/1)

    assert Renderers.resolve(field, :show, [
             %{checkbox: :not_a_renderer},
             %{checkbox: :toggle_switch}
           ]) == (&Predefined.ToggleSwitch.render/1)

    put_temporary_env(:html_type_renderers, %{checkbox: :toggle_switch}, fn ->
      assert Renderers.resolve(field, :show, []) == (&Predefined.ToggleSwitch.render/1)

      assert Renderers.resolve(field, :show, [%{checkbox: :badge}]) ==
               (&Predefined.Badge.render/1)
    end)

    put_temporary_env(:html_type_renderers, :oops, fn ->
      assert_raise ArgumentError,
                   ~r/config :aurora_uix, :html_type_renderers expected a map/,
                   fn -> Renderers.resolve(field, :show, []) end
    end)

    assert_raise ArgumentError, ~r/auix_create_ui renderers: expected a map/, fn ->
      Renderers.validate_table!("auix_create_ui renderers:", :oops)
    end

    assert Renderers.validate_table!("x", %{a: :b}) == %{a: :b}

    for {skipped, skipped_tables} <- [
          {%Field{html_type: :checkbox, hidden: true}, [%{checkbox: :toggle_switch}]},
          {%Field{html_type: :text, upload: %Upload{}}, [%{text: :badge}]},
          {%Field{html_type: :select, type: :many_to_many_association}, [%{select: :badge}]}
        ] do
      assert Renderers.resolve(skipped, :show, skipped_tables) == (&DefaultRenderer.render/1)
    end
  end

  # Sets `renderer` on the layout's own options of the field `key`, as `key: [renderer: ...]` in
  # the layout does.
  @spec layout_renderer(term(), atom(), function()) :: term()
  defp layout_renderer(
         %Aurora.Uix.Layout.Node.Field{key: key, field: field} = node,
         key,
         renderer
       ),
       do: %{node | overrides: %{renderer: renderer}, field: %{field | renderer: renderer}}

  defp layout_renderer(%{children: children} = node, key, renderer) when is_list(children),
    do: %{node | children: Enum.map(children, &layout_renderer(&1, key, renderer))}

  defp layout_renderer(nodes, key, renderer) when is_list(nodes),
    do: Enum.map(nodes, &layout_renderer(&1, key, renderer))

  defp layout_renderer(node, _key, _renderer), do: node

  # Part of "a product is edited from the index and from the show view".
  @spec check_a_save_writes_only_the_fields_the_form_offers_for_editi(Plug.Conn.t()) :: term()
  defp check_a_save_writes_only_the_fields_the_form_offers_for_editi(conn) do
    each_backend(fn backend ->
      %{"id_test-1" => product} =
        create_sample_products(1, :test, %{cost: Decimal.new("5"), deleted: false})

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "form", "products", "/#{product.id}/edit"))

      # `cost` is in no layout and `deleted` is disabled: a forged save does not write them.
      view
      |> element("#auix-product-form")
      |> render_submit(%{
        "product" => %{
          "name" => "Saved name",
          "quantity_initial" => "1",
          "cost" => "999",
          "deleted" => "true"
        }
      })

      saved = Repo.get!(MirrorCtx.Product, product.id)
      assert saved.name == "Saved name"
      assert Decimal.equal?(saved.cost, Decimal.new("5"))
      refute saved.deleted

      # Fields the handler hides with `:fields_to_reject` are not written either.
      {:ok, view, _html} = live(conn, mirror_path(backend, "hooks-form", "products", "/new"))

      view
      |> element("#auix-product-form")
      |> render_submit(%{
        "product" => %{
          "reference" => "rejected-fields",
          "name" => "Rejected fields",
          "quantity_initial" => "1",
          "rrp" => "77",
          "list_price" => "88"
        }
      })

      created = Repo.get_by!(MirrorCtx.Product, reference: "rejected-fields")
      assert created.rrp == nil
      assert created.list_price == nil

      # A list the default renderer shows read-only is not written, even with a renderer the
      # layouts share: the log says how to declare one that writes it in the form.
      %{"id_labels-1" => labelled} =
        create_sample_products(1, :labels, %{labels: [:fragile], cost: Decimal.new("5")})

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "renderers", "products", "/#{labelled.id}/edit"))

      forged = %{"labels" => ["hazardous"], "quantity_initial" => "999", "cost" => "999"}

      submit = fn ->
        view |> element("#auix-product-form") |> render_submit(%{"product" => forged})
      end

      log = with_warning_level(fn -> capture_log(submit) end)

      # Neither is a field the layout places read-only, or one it omits.
      saved = Repo.get!(MirrorCtx.Product, labelled.id)
      assert saved.labels == [:fragile]
      assert saved.quantity_initial == labelled.quantity_initial
      assert Decimal.equal?(saved.cost, Decimal.new("5"))
      assert log =~ ~s(the save of :product dropped ["labels"])
      assert log =~ "edit_renderer:"

      # A many-to-many whose related resource the views do not register renders no input, and
      # is not written.
      supplier = Repo.insert!(%MirrorCtx.Supplier{name: "Forged supplier", country: "Country 1"})

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "predefined-renderers", "products", "/#{labelled.id}/edit")
        )

      refute has_element?(view, "[name^='product[suppliers]']")

      view
      |> with_target("#auix-product-edit-modal [data-phx-component]")
      |> render_click("save", %{"product" => %{"suppliers" => [supplier.id]}})

      assert MirrorCtx.Product
             |> Repo.get!(labelled.id)
             |> Repo.preload(:suppliers)
             |> Map.fetch!(:suppliers) == []
    end)
  end

  # Part of "custom renderers replace the field in index, show and form".
  @spec check_a_save_passes_a_field_a_renderer_of_the_host_s_own_writ(Plug.Conn.t()) :: term()
  defp check_a_save_passes_a_field_a_renderer_of_the_host_s_own_writ(conn) do
    each_backend(fn backend ->
      {:ok, view, _html} = live(conn, mirror_path(backend, "renderers", "products", "/new"))
      %{socket: %{assigns: %{auix: auix}}} = :sys.get_state(view.pid)

      form_auix = %{
        configurations: auix.configurations,
        resource_name: :product,
        layout_tree: BasicHelpers.get_layout(auix, :product, :form),
        entity: nil
      }

      # `name` has an edit renderer of its own and `reference` a renderer the layouts share:
      # both write one input in their own shape. `inactive` renders with the default renderer,
      # `deleted` with one of the library's catalog, and `labels` is only shown: they take the
      # values their inputs submit, and a single input submits no list.
      params = %{
        "name" => %{"first" => "a"},
        "reference" => %{"prefix" => "a"},
        "inactive" => %{"x" => "1"},
        "deleted" => %{"x" => "1"},
        "labels" => [%{"x" => "1"}]
      }

      for filter <- [&FormParams.for_save/2, &FormParams.for_validate/2] do
        assert filter.(form_auix, params) ==
                 %{"name" => %{"first" => "a"}, "reference" => %{"prefix" => "a"}}

        assert filter.(form_auix, %{"inactive" => ["true"], "deleted" => [1000]}) == %{}
      end

      # While the form validates, a plain field the layout does not place is kept for the
      # host's own input; an association it does not place is not.
      unplaced = %{
        "units_per_box" => "5",
        "suppliers" => [""],
        "product_barcode" => %{"code" => "x"}
      }

      assert FormParams.for_validate(form_auix, unplaced) == %{"units_per_box" => "5"}

      # A `renderer:` the form layout sets on a field is declared for the form too.
      in_layout = %{
        form_auix
        | layout_tree:
            layout_renderer(form_auix.layout_tree, :labels, &RenderersVariant.edit_marker/1)
      }

      assert FormParams.for_save(in_layout, %{"labels" => ["hazardous"]}) ==
               %{"labels" => ["hazardous"]}

      # Whatever reaches an input renders: a value it cannot show is no value.
      form = with_target(view, "#auix-product-new-modal [data-phx-component]")

      for value <- [%{"x" => "1"}, [1000], [true], [%{"x" => "1"}]],
          key <- ["inactive", "deleted", "labels", "quantity_initial"] do
        assert is_binary(render_click(form, "validate", %{"product" => %{key => value}})),
               "#{key} #{inspect(value)}"
      end
    end)
  end

  # Part of "a product is edited from the index and from the show view".
  @spec check_a_control_of_the_host_s_own_reaches_the_save_under_a_na(Plug.Conn.t()) :: term()
  defp check_a_control_of_the_host_s_own_reaches_the_save_under_a_na(conn) do
    Logger.configure(level: :warning)
    on_exit(fn -> Logger.configure(level: :error) end)

    each_backend(fn backend ->
      path = mirror_path(backend, "hooks-form", "products")
      {:ok, view, _html} = live(conn, "#{path}/new")
      reference = "host-control-#{backend.name}"

      # Two submit buttons of the host's own, named under the form: `product[_send_now]` and
      # `product[send_now]`.
      log =
        capture_log(fn ->
          view
          |> with_target("#auix-product-new-modal [data-phx-component]")
          |> render_click("save", %{
            "product" => %{
              "reference" => reference,
              "name" => "Host control",
              "quantity_initial" => "1",
              "_send_now" => "true",
              "send_now" => "true"
            }
          })
        end)

      assert log =~ ~s(the save of :product dropped the submitted keys ["send_now"])
      assert log =~ "product[_send_now]"

      assert %{description: ~s(_send_now: "true", send_now: nil)} =
               Repo.get_by!(MirrorCtx.Product, reference: reference)

      # A form opened at its own URL has no page to go back to: the save returns to the index.
      assert view |> assert_patch() |> URI.parse() |> Map.fetch!(:path) == path
    end)
  end

  # Part of "a product is edited from the index and from the show view".
  @spec check_a_form_that_submits_nothing_under_its_own_name_still_sa(Plug.Conn.t()) :: term()
  defp check_a_form_that_submits_nothing_under_its_own_name_still_sa(conn) do
    each_backend(fn backend ->
      %{"id_test-1" => product} = create_sample_products(1, :test)
      path = mirror_path(backend, "hooks-form", "products")
      {:ok, view, _html} = live(conn, "#{path}/#{product.id}/edit")

      # The handler's `auix_save_entity/2` runs with empty params, and the view leaves the form.
      view
      |> with_target("#auix-product-edit-modal [data-phx-component]")
      |> render_click("save", %{})

      assert view |> assert_patch() |> URI.parse() |> Map.fetch!(:path) == path
    end)
  end

  # Part of "an upload field renders its file input, lists a selected file and canc".
  @spec check_an_event_the_form_or_the_show_view_does_not_expect_or_a(Plug.Conn.t()) :: term()
  defp check_an_event_the_form_or_the_show_view_does_not_expect_or_a(conn) do
    each_backend(fn backend ->
      product = insert_product("events-alive", %{})

      # A save closes the form, so each event gets a form of its own, sent to the form component.
      for {event, params} <- [
            {"no_such_event", %{}},
            {"save", %{"product" => "x"}},
            {"validate", %{"product" => "x"}},
            {"switch_section", %{"tab-id" => 1}},
            {"switch_section", %{}},
            {"auix_cancel_upload", %{"field" => "x"}},
            {"auix_cancel_upload", %{"field" => "image", "ref" => "no-such-ref"}},
            {"auix_cancel_upload", %{"field" => "__phoenix_refs_to_names__", "ref" => "x"}},
            {"validate", %{}},
            {"validate", %{"_target" => ["x"]}},
            {"validate", %{"product" => %{"name" => %{"a" => "b"}}}},
            {"save", %{"product" => %{"name" => %{"a" => "b"}}}},
            # A list where the input takes one value.
            {"validate", %{"product" => %{"name" => [nil]}}},
            {"validate", %{"product" => %{"name" => [300]}}},
            # A primary key, or a key of the form library, that is not a single value.
            {"validate", %{"product" => %{"id" => %{"a" => "b"}}}},
            {"validate", %{"product" => %{"id" => [%{"a" => "b"}]}}},
            {"validate", %{"product" => %{"id" => [nil]}}},
            {"validate", %{"product" => %{"_index" => %{"a" => 1}, "_union_type" => [%{}]}}},
            {"validate", %{"product" => %{"_persistent_id" => %{"a" => 1}}}},
            {"save", %{"product" => %{"name" => [true]}}},
            # A toggle-all of a field the form does not toggle, and fields its layout does not
            # place.
            {"validate", %{"_target" => ["auix_toggle_all__suppliers"], "product" => %{}}},
            {"validate", %{"product" => %{"suppliers" => [""]}}},
            {"validate", %{"product" => %{"product_barcode" => %{"code" => "x"}}}},
            # A number longer than its parser reads, for a float the form renders no input for.
            {"validate", %{"product" => %{"margin" => String.duplicate("9", 310)}}},
            {"validate", %{"product" => %{"margin" => [String.duplicate("9", 310)]}}},
            {"validate", %{"product" => %{"margin" => Integer.pow(10, 400)}}},
            {"auix_download_upload", %{}},
            {"read_indexed_entry", %{"page" => "1", "index" => %{}}}
          ] do
        {:ok, form_view, _html} = live(conn, upload_path(backend, product, "edit"))
        form = with_target(form_view, "#auix-product-edit-modal [data-phx-component]")

        assert is_binary(render_click(form, event, params)), "#{event} #{inspect(params)}"
      end

      # The events reach the form: a valid one changes it.
      {:ok, form_view, _html} = live(conn, upload_path(backend, product, "edit"))

      form_view
      |> with_target("#auix-product-edit-modal [data-phx-component]")
      |> render_click("validate", %{"product" => %{"name" => "Reached the form"}})

      assert has_element?(form_view, "input[name='product[name]'][value='Reached the form']")

      # A hook can push an event value that is not a map.
      form_module =
        form_view.module |> Module.split() |> Enum.drop(-1) |> Kernel.++(["FormComponent"])

      socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, auix: %{}}}

      for event <- ["save", "validate"] do
        assert {:noreply, ^socket} = Module.concat(form_module).handle_event(event, "x", socket)
      end

      for {event, params} <- [
            {"no_such_event", %{}},
            {"auix_open", %{}},
            {"auix_open", %{"action" => "x"}},
            {"auix_route_back", %{}},
            {"switch_section", %{"tab-id" => 1}},
            {"auix_download_upload", %{}}
          ] do
        {:ok, show_view, _html} = live(conn, upload_path(backend, product, "show"))
        show = with_target(show_view, "#auix-product-show-modal [data-phx-component]")

        assert is_binary(render_click(show, event, params)), "#{event} #{inspect(params)}"
      end
    end)
  end

  # Part of "a blank required field keeps the form open and marks the field".
  @spec check_a_changeset_error_lists_its_message_whatever_placeholde() :: term()
  defp check_a_changeset_error_lists_its_message_whatever_placeholde do
    changeset =
      %MirrorCtx.Product{}
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.add_error(:name, "has %{count} parts, not %{no_such_option_here}",
        count: 2
      )
      |> Ecto.Changeset.add_error(:cost, "must be greater than %{number}",
        number: Decimal.new("0.5")
      )

    # A placeholder that names no option, which a message echoing the user's text can hold, is
    # left as it is, and an option prints as text.
    assert changeset |> BasicHelpers.format_changeset_errors() |> Enum.sort() == [
             "cost: must be greater than 0.5",
             "name: has 2 parts, not %{no_such_option_here}"
           ]
  end
end
