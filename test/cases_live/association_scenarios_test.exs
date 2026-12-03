defmodule Aurora.UixWeb.Test.AssociationScenariosTest do
  use Aurora.UixWeb.Test.UICase, :scenario_case

  import Ecto.Query, only: [from: 2]
  import ExUnit.CaptureLog

  alias Aurora.Uix.Repo
  alias Aurora.Uix.Templates.Basic.Handlers.FormParams
  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers
  alias Aurora.Uix.Templates.Basic.Renderers.OneToMany
  alias Aurora.Uix.Test.MirrorCtx
  alias Phoenix.LiveViewTest.View

  require Logger

  @location_select "select[name='product[product_location_id]']"
  @transactions_form "#auix-one_to_many-product__product_transactions-form"
  @transactions_show "#auix-one_to_many-product__product_transactions-show"
  @checkbox_group ".auix-checkbox-group input[type='checkbox']"
  @toggle_all "input#auix-many-to-many-toggle_all-suppliers"

  @descending_names Enum.map(20..1//-1, &"test-name-many2-#{String.pad_leading("#{&1}", 2, "0")}")
  @where_names Enum.map(14..8//-1, &"test-name-many2-#{String.pad_leading("#{&1}", 2, "0")}")

  test "a many-to-one select lists one option per related record and saves the selection", %{
    conn: conn
  } do
    each_backend(fn backend ->
      locations = create_sample_product_locations(5)
      %{id: location_id_1, name: name_1} = locations["id_1"]
      %{id: location_id_2, name: name_2} = locations["id_2"]

      %{"id_test-1" => product} =
        create_sample_products(1, :test, %{
          product_location_id: location_id_1,
          quantity_initial: 1
        })

      {:ok, view, _html} = live(conn, mirror_path(backend, "many-to-one", "products"))
      assert has_element?(view, ".auix-header-title", "Listing Products")

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-one", "products", "/#{product.id}/show"))

      assert has_element?(view, ".auix-header-title", "Product")

      assert has_element?(
               view,
               "select[name='product_location_id'] option[selected][value='#{location_id_1}']"
             )

      edit_path = mirror_path(backend, "many-to-one", "products", "/#{product.id}/edit")
      {:ok, view, _html} = live(conn, edit_path)
      assert has_element?(view, ".auix-header-title", "Edit Product")

      for {_key, location} <- locations do
        assert has_element?(
                 view,
                 "#{@location_select} option[value='#{location.id}']",
                 location.name
               )
      end

      assert has_element?(
               view,
               "#{@location_select} option[selected][value='#{location_id_1}']",
               name_1
             )

      view
      |> form("#auix-product-form", product: %{product_location_id: location_id_2})
      |> render_submit()

      assert Repo.get!(MirrorCtx.Product, product.id).product_location_id == location_id_2

      {:ok, view, _html} = live(conn, edit_path)

      assert has_element?(
               view,
               "#{@location_select} option[selected][value='#{location_id_2}']",
               name_2
             )
    end)
  end

  test "an option label comes from a function of the entity and from a function of the assigns",
       %{
         conn: conn
       } do
    each_backend(fn backend ->
      [{_key, product}] = create_sample_products_with_transactions(1, 1, :one2)
      transaction = Repo.one!(MirrorCtx.ProductTransaction)
      [barcoded] = create_sample_products_with_barcodes(1)
      barcode = Repo.one!(MirrorCtx.ProductBarcode)

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "many-to-one", "product_transactions", "/#{transaction.id}/edit")
        )

      assert has_element?(
               view,
               "select[name='product_transaction[product_id]'] option[selected]",
               "The #{product.name}"
             )

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "many-to-one", "product_barcodes", "/#{barcode.id}/edit")
        )

      assert has_element?(
               view,
               "select[name='product_barcode[product_id]'] option",
               "form: #{barcoded.name}"
             )

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "many-to-one", "product_barcodes", "/#{barcode.id}/show")
        )

      assert has_element?(
               view,
               "select[name='product_id'] option",
               "show: #{barcoded.name}"
             )
    end)
  end

  test "query_opts order and filter the options", %{conn: conn} do
    each_backend(fn backend ->
      locations = create_sample_product_locations(20, :many2)
      location_id = locations["id_1"].id

      %{"id_test-1" => product} =
        create_sample_products(1, :test, %{product_location_id: location_id, quantity_initial: 1})

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-one", "products", "/#{product.id}/edit"))

      assert option_texts(view, @location_select, "test-name-many2-") == @descending_names

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "many-to-one-queries", "products", "/#{product.id}/edit")
        )

      assert option_texts(view, @location_select, "test-name-many2-") == @where_names

      # The options are the records the related resource's own `where` lists, plus the one the
      # record already holds.
      scoped = create_sample_product_locations(3, :test)

      %{"id_scoped-1" => holding} =
        create_sample_products(1, :scoped, %{product_location_id: scoped["id_3"].id})

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "options", "products", "/#{holding.id}/edit"))

      for {key, listed?} <- [{"id_1", true}, {"id_2", true}, {"id_3", true}] do
        option = "#{@location_select} option[value='#{scoped[key].id}']"
        assert has_element?(view, option) == listed?, "edit #{key}"
      end

      # The index column labels the record a row holds, as the show and the edit views do.
      {:ok, index_view, _html} = live(conn, mirror_path(backend, "options", "products"))
      assert has_element?(index_view, "td", scoped["id_3"].name)
      refute has_element?(index_view, "td", scoped["id_3"].id)

      # The filter of the column offers the records within the `where` only.
      index_view |> element("[name='auix-filter_toggle_open']") |> render_click()

      for {key, listed?} <- [{"id_1", true}, {"id_2", true}, {"id_3", false}] do
        option =
          "select[name='filter_from__product_location_id'] option[value='#{scoped[key].id}']"

        assert has_element?(index_view, option) == listed?, "filter #{key}"
      end

      {:ok, view, _html} = live(conn, mirror_path(backend, "options", "products", "/new"))

      for {key, listed?} <- [{"id_1", true}, {"id_2", true}, {"id_3", false}] do
        option = "#{@location_select} option[value='#{scoped[key].id}']"
        assert has_element?(view, option) == listed?, "new #{key}"
      end

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-one-queries", "products", "/new"))

      assert has_element?(view, @location_select)

      assert has_element?(
               view,
               "#{@location_select} option[value='#{locations["id_10"].id}']"
             )
    end)
  end

  test "parent fields of a many-to-one follow the selected record", %{conn: conn} do
    each_backend(fn backend ->
      {:ok, view, _html} = live(conn, mirror_path(backend, "many-to-one", "products"))
      assert has_element?(view, ".auix-header-title", "Listing Products")

      view |> element("a[name='auix-new-product']") |> render_click()
      assert has_element?(view, ".auix-header-title", "New Product")

      view
      |> form("#auix-product-form",
        product: %{reference: "test-001", name: "the product name", quantity_initial: 14.45}
      )
      |> render_submit()

      locations = create_sample_product_locations(2)
      %{id: location_id_1} = locations["id_1"]
      %{id: location_id_2} = locations["id_2"]

      %{"id_test-1" => product} =
        create_sample_products(1, :test, %{
          product_location_id: location_id_1,
          quantity_initial: 1
        })

      edit_path = mirror_path(backend, "many-to-one", "products", "/#{product.id}/edit")
      {:ok, view, _html} = live(conn, edit_path)

      assert view
             |> render()
             |> LazyHTML.from_document()
             |> LazyHTML.query("[name='product[name]']")
             |> Enum.count() == 1

      refute has_element?(view, ".auix-group-title", "Product")
      assert has_element?(view, "input[name='name'][value='test-name-1']")
      assert has_element?(view, "input[name='type'][value='test-type-1']")

      view
      |> form("#auix-product-form", product: %{product_location_id: location_id_2})
      |> render_submit()

      {:ok, view, _html} = live(conn, edit_path)
      assert has_element?(view, "input[name='name'][value='test-name-2']")
      assert has_element?(view, "input[name='type'][value='test-type-2']")

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-one", "products", "/#{product.id}/show"))

      assert has_element?(view, "input[name='name'][value='test-name-2']")

      parent_path =
        mirror_path(backend, "many-to-one-queries", "products", "/#{product.id}/edit")

      {:ok, view, _html} = live(conn, parent_path)

      assert view
             |> render()
             |> LazyHTML.from_document()
             |> LazyHTML.query("[name='product[name]']")
             |> Enum.count() == 1

      assert has_element?(view, ".auix-group-title", "Product")
      assert has_element?(view, "input[name='reference'][value='test-reference-2']")
      assert has_element?(view, "input[name='name'][value='test-name-2']")
      assert has_element?(view, "input[name='type'][value='test-type-2']")
    end)
  end

  test "a one-to-many list shows one row per child, and the empty state for none", %{conn: conn} do
    each_backend(fn backend ->
      %{"id_test-1" => product} = create_sample_products(3, :test)
      [{_key, with_rows}] = create_sample_products_with_transactions(1, 3, :rows)

      {:ok, view, _html} = live(conn, mirror_path(backend, "one-to-many", "products"))
      assert has_element?(view, ".auix-header-title", "Listing Products")
      assert has_element?(view, "#auix-table-mirror-#{backend.slug}-one-to-many-products-index")

      view
      |> element("tr[id^='products-#{product.id}'] td:nth-child(2) a[name='auix-show-product']")
      |> render_click()

      assert has_element?(view, @transactions_show)
      assert has_element?(view, "#{@transactions_show} table")

      view
      |> element("#auix-product-show-modal a[name='auix-edit-product']")
      |> render_click()

      {:ok, view, _html} = live(conn, mirror_path(backend, "one-to-many", "products"))
      view |> element("a[name='auix-new-product']") |> render_click()
      refute has_element?(view, "a[name='auix-new-product__product_transactions-form']")

      view
      |> form("#auix-product-form",
        product: %{
          reference: "created-product",
          name: "created product",
          description: "test item",
          quantity_initial: 345.67
        }
      )
      |> render_submit()

      {path, _flash} = assert_redirect(view)
      {:ok, created_view, _html} = live(conn, path)
      created_id = Repo.get_by!(MirrorCtx.Product, reference: "created-product").id
      assert has_element?(created_view, ".auix-one-to-many-field")

      transactions = [
        %{quantity: 10, type: "in", cost: 13.4},
        %{quantity: 15, type: "out", cost: 14.5},
        %{quantity: 20, type: "in", cost: 15.6}
      ]

      form_view =
        Enum.reduce(transactions, created_view, fn transaction, acc_view ->
          add_transaction(conn, acc_view, created_id, transaction)
        end)

      assert has_element?(form_view, "[name='auix-one_to_many-header-actions']")

      for transaction <- transactions do
        assert has_element?(
                 form_view,
                 "#{@transactions_form} table tr",
                 "#{transaction.cost}"
               )
      end

      transactions_query =
        from(t in MirrorCtx.ProductTransaction,
          where: t.product_id == ^created_id,
          order_by: t.id,
          limit: 1
        )

      first_transaction = Repo.one!(transactions_query)

      {:ok, edit_view, _html} =
        form_view
        |> element(
          "#{@transactions_form} table a[name='auix-edit-product__product_transaction-#{first_transaction.id}']"
        )
        |> render_click()
        |> follow_redirect(conn)

      assert has_element?(edit_view, "#auix-product_transaction-edit-modal")

      assert has_element?(
               edit_view,
               "select[name='product_transaction[product_id]'] option[selected][value='#{created_id}']"
             )

      edit_view
      |> form("#auix-product_transaction-form",
        product_transaction: %{quantity: "444", type: "out", cost: 11.5}
      )
      |> render_submit()

      {path, _flash} = assert_redirect(edit_view)
      {:ok, submitted_view, _html} = live(conn, path)

      assert has_element?(submitted_view, "#{@transactions_form} table tr", "444.000")

      delete_link =
        "#{@transactions_form} table a[phx-click*='#{first_transaction.id}'][name^='auix-delete-product__product_transaction-'][data-confirm='Are you sure?']"

      assert has_element?(submitted_view, delete_link)
      submitted_view |> element(delete_link) |> render_click()
      refute has_element?(submitted_view, delete_link)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "one-to-many", "products", "/#{with_rows.id}/edit"))

      c = "div[name='auix-one_to_many-product'] [name='auix-card']"

      assert has_element?(
               view,
               "#{c} > [name='auix-card-show']:first-child > a.auix-index-row-action[name^='auix-show-product__product_transaction-']"
             )

      assert has_element?(
               view,
               "#{c} [name='auix-card-menu-actions'] a.auix-index-row-action[name^='auix-show-product__product_transaction-']"
             )

      assert has_element?(
               view,
               "#{c} [name='auix-card-menu-actions'] a.auix-index-row-action[name^='auix-edit-product__product_transaction-']"
             )

      assert has_element?(
               view,
               "#{c} [name='auix-card-menu-destructive'] a.auix-index-row-action[name^='auix-delete-product__product_transaction-']"
             )

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "one-to-many", "products", "/#{product.id}/show"))

      assert column_texts(view, "tbody#product__product_transactions-show tr td:nth-of-type(1)") ==
               []

      assert has_element?(view, "#{@transactions_show} .auix-items-table-empty")
    end)

    check_a_one_to_many_child_delete_ignores_client_functions_rec(conn)
    check_a_parent_key_in_the_url_applies_only_to_a_new_child_of(conn)
  end

  test "metadata query_opts and layout options order and filter a one-to-many list", %{conn: conn} do
    each_backend(fn backend ->
      [{_key, product}] = create_sample_products_with_transactions(1, 10, :one2)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "one-to-many", "products", "/#{product.id}/show"))

      # The list's state lives in the show view: a list event sent to its rows changes nothing.
      rows = with_target(view, "div[name='auix-one_to_many-product'] [data-phx-component]")

      for {event, params} <- [
            {"filter-toggle", %{}},
            {"pagination_next", %{}},
            {"selected-toggle_all", %{"state" => "true"}},
            {"delete", %{"id" => product.id}}
          ] do
        assert is_binary(render_click(rows, event, params)), "#{event}"
      end

      quantities =
        view
        |> column_texts("tbody#product__product_transactions-show tr td:nth-of-type(2)")
        |> Enum.map(&(&1 |> Decimal.new() |> Decimal.to_integer()))

      assert quantities == Enum.map(10..1//-1, &(&1 * 2))

      %{id: location_id} =
        1 |> create_sample_product_locations(:test) |> Map.fetch!("id_1")

      create_sample_products(5, :test, %{product_location_id: location_id, quantity_initial: 1})

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "one-to-many", "product_locations", "/#{location_id}/edit")
        )

      assert column_texts(view, "tbody#product_location__products-form tr td:nth-of-type(1)") ==
               ["item_test-4", "item_test-3", "item_test-2"]
    end)
  end

  test "a one-to-many list is the index component of the related resource", %{conn: conn} do
    assert_raise ArgumentError,
                 ~r/the one-to-many field :products needs an index component for :product/,
                 fn ->
                   OneToMany.render(%{
                     field: %{
                       type: :one_to_many_association,
                       key: :products,
                       data: %{resource: :product}
                     },
                     auix: %{configurations: %{product: %{artifacts: %{index_component: nil}}}}
                   })
                 end

    one_to_many = %{
      field: %{key: :products},
      auix: %{entity: %{products: [%{id: 1}]}, layout_tree: %{order_by: nil, where: nil}}
    }

    assert OneToMany.load_rows(one_to_many) == [%{id: 1}]

    assert one_to_many
           |> put_in([:auix, :entity], %{products: %Ecto.Association.NotLoaded{}})
           |> OneToMany.load_rows() == []

    assert one_to_many |> put_in([:auix, :entity], nil) |> OneToMany.load_rows() == []

    each_backend(fn backend ->
      %{id: location_id} = 1 |> create_sample_product_locations(:test) |> Map.fetch!("id_1")

      products =
        create_sample_products(2, :test, %{product_location_id: location_id, quantity_initial: 1})

      product = products["id_test-1"]

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(
            backend,
            "one-to-many-component",
            "product_locations",
            "/#{location_id}/show"
          )
        )

      assert has_element?(
               view,
               "#auix-one_to_many-product_location__products-show.auix-one-to-many-container[data-phx-component]"
             )

      assert has_element?(
               view,
               "div[name='auix-one_to_many-product_location'] th[name='auix-column-label']",
               "Reference"
             )

      refute has_element?(
               view,
               "div[name='auix-one_to_many-product_location'] th[name='auix-column-label']",
               "Description"
             )

      {:error, {:live_redirect, %{to: to}}} =
        view
        |> element(
          "#auix-one_to_many-product_location__products-show table a[name='auix-show-product_location__product-#{product.id}']"
        )
        |> render_click()

      assert String.starts_with?(
               to,
               "/mirror-#{backend.slug}-one-to-many-component-products/#{product.id}/show"
             )
    end)
  end

  test "one-to-many header, row and footer actions are replaced and added", %{conn: conn} do
    each_backend(fn backend ->
      [{_key, product}] = create_sample_products_with_transactions(1, 3, :test)

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "one-to-many-actions", "products", "/#{product.id}/edit")
        )

      assert column_texts(
               view,
               "div[name='auix-one_to_many-product'] [name='auix-one_to_many-header-actions'] a"
             ) == ["", "custom new"]

      assert column_texts(
               view,
               "div[name='auix-one_to_many-product'] tbody tr:nth-of-type(1) a"
             ) == ["", "Custom edit", ""]

      c = "div[name='auix-one_to_many-product'] [name='auix-card']"

      assert has_element?(
               view,
               "#{c} > [name='auix-card-show']:first-child a[name^='auix-show-product__product_transaction-']"
             )

      assert has_element?(
               view,
               "#{c} [name='auix-card-menu-actions'] > .auix-items-card-menu-item:nth-child(1) a[name^='auix-show-product__product_transaction-']"
             )

      assert has_element?(
               view,
               "#{c} [name='auix-card-menu-actions'] > .auix-items-card-menu-item:nth-child(2) a",
               "Custom edit"
             )

      assert has_element?(
               view,
               "#{c} [name='auix-card-menu-destructive'] a[name^='auix-delete-product__product_transaction-']"
             )

      assert column_texts(
               view,
               "div[name='auix-one_to_many-product'] [name='auix-one_to_many-footer_actions'] a"
             ) == ["Custom footer", "Custom footer second"]
    end)
  end

  test "one-to-many actions take the action_icons of the field", %{conn: conn} do
    each_backend(fn backend ->
      %{id: location_id} = 1 |> create_sample_product_locations(:test) |> Map.fetch!("id_1")
      create_sample_products(1, :test, %{product_location_id: location_id, quantity_initial: 1})

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "one-to-many-actions", "product_locations", "/#{location_id}/edit")
        )

      assert has_element?(
               view,
               "div[name='auix-one_to_many-product_location'] [name='auix-one_to_many-header-actions'] a span.hero-sparkles"
             )

      assert has_element?(
               view,
               "div[name='auix-one_to_many-product_location'] tbody tr:nth-of-type(1) a[name^='auix-edit-'] span.hero-pencil-square"
             )

      assert has_element?(
               view,
               "div[name='auix-one_to_many-product_location'] tbody tr:nth-of-type(1) a[name^='auix-show-'] span.hero-eye"
             )
    end)
  end

  test "a one-to-one child is created and updated with its parent", %{conn: conn} do
    each_backend(fn backend ->
      [product, second | _rest] = create_sample_products_with_barcodes(2)
      create_sample_products(1, :test)

      {:ok, view, _html} = live(conn, mirror_path(backend, "one-to-one", "products", "/new"))

      assert has_element?(view, "#auix-one-to-one-product_barcode-form")

      view
      |> form("#auix-product-form", %{
        "product" => %{
          "reference" => "blank_code_ref",
          "name" => "Blank code",
          "quantity_initial" => "3",
          "product_barcode" => %{"code" => ""}
        }
      })
      |> render_submit()

      assert has_element?(view, "#auix-product-form")
      assert has_element?(view, ".auix-flash--error")
      assert Repo.get_by(MirrorCtx.Product, reference: "blank_code_ref") == nil

      for field <- ~w(code symbology registered_at) do
        assert has_element?(view, "input[name='product[product_barcode][#{field}]']")
      end

      refute has_element?(view, "select[name='product[product_barcode][product_id]']")
      refute has_element?(view, "input[name='product[product_barcode][product_id]']")

      view
      |> form("#auix-product-form", %{
        "product" => %{
          "reference" => "nested_ref",
          "name" => "Nested product",
          "quantity_initial" => "3",
          "product_barcode" => %{
            "code" => "5901234123457",
            "symbology" => "EAN-13",
            "registered_at" => "2026-03-04"
          }
        }
      })
      |> render_submit()

      created =
        MirrorCtx.Product
        |> Repo.get_by!(reference: "nested_ref")
        |> Repo.preload(:product_barcode)

      assert created.name == "Nested product"
      assert created.product_barcode.code == "5901234123457"
      assert created.product_barcode.registered_at == ~D[2026-03-04]
      assert created.product_barcode.product_id == created.id

      edit_path = mirror_path(backend, "one-to-one", "products", "/#{product.id}/edit")
      {:ok, view, _html} = live(conn, edit_path)

      assert has_element?(
               view,
               "input[name='product[product_barcode][code]'][value='4006381330001']"
             )

      assert has_element?(view, "input[name='product[product_barcode][id]'][type='hidden']")

      barcodes_before = Repo.aggregate(MirrorCtx.ProductBarcode, :count)

      view
      |> form("#auix-product-form", %{
        "product" => %{
          "product_barcode" => %{"code" => "9781234567897", "symbology" => "UPC-A"}
        }
      })
      |> render_submit()

      assert Repo.aggregate(MirrorCtx.ProductBarcode, :count) == barcodes_before

      updated = Repo.get_by!(MirrorCtx.ProductBarcode, product_id: product.id)
      assert updated.code == "9781234567897"

      %{id: barcode_id, scans: [s1, s2]} = updated
      {:ok, view, _html} = live(conn, edit_path)
      form_target = "#auix-product-edit-modal [data-phx-component]:has(> #auix-product-form)"

      view
      |> with_target(form_target)
      |> render_change("validate", %{
        "product" => %{
          "product_barcode" => %{
            "id" => barcode_id,
            "scans" => %{
              "0" => %{"id" => s2.id, "location" => "Shelf"},
              "1" => %{"location" => "Gate"}
            }
          }
        }
      })

      assert has_element?(
               view,
               "input[name='product[product_barcode][scans][0][id]'][value='#{s2.id}']"
             )

      refute has_element?(
               view,
               "input[name='product[product_barcode][scans][0][id]'][value='#{s1.id}']"
             )

      assert has_element?(
               view,
               "input[name='product[product_barcode][scans][0][note]'][value='stored']"
             )

      for id <- [s1.id, s2.id] do
        refute has_element?(
                 view,
                 "input[name='product[product_barcode][scans][1][id]'][value='#{id}']"
               )
      end

      view |> form("#auix-product-form") |> render_submit()

      assert [%{id: kept, location: "Shelf", note: "stored"}, %{id: added, location: "Gate"}] =
               Repo.get_by!(MirrorCtx.ProductBarcode, product_id: product.id).scans

      assert kept == s2.id
      assert added not in [s1.id, s2.id]

      {:ok, view, _html} = live(conn, edit_path)

      view
      |> with_target(form_target)
      |> render_change("validate", %{
        "product" => %{
          "product_barcode" => %{
            "id" => barcode_id,
            "scans" => %{"0" => %{"id" => Ecto.UUID.generate(), "location" => "Ghost"}}
          }
        }
      })

      assert has_element?(view, "#auix-product-form")

      # Entries of an embeds-many inside the one-to-one child are removed and added in place.
      [_dock, shelf] = Repo.get_by!(MirrorCtx.ProductBarcode, product_id: second.id).scans

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "one-to-one", "products", "/#{second.id}/edit"))

      remove_embeds_entry(view, "product_product_barcode_0_scans", 0)
      add_embeds_entry(view, "--product_barcode", %{"location" => "Gate"})
      view |> form("#auix-product-form") |> render_submit()

      assert [%{id: kept, location: "Shelf", note: "stored"}, %{location: "Gate", id: added}] =
               Repo.get_by!(MirrorCtx.ProductBarcode, product_id: second.id).scans

      assert kept == shelf.id
      assert added != shelf.id
    end)
  end

  test "a one-to-one child is shown read-only and is no index column", %{conn: conn} do
    each_backend(fn backend ->
      [product | _rest] = create_sample_products_with_barcodes(2)
      %{"id_test-1" => bare} = create_sample_products(1, :test)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "one-to-one", "products", "/#{product.id}/show"))

      assert has_element?(view, "#auix-one-to-one-product_barcode-show")

      assert has_element?(
               view,
               "#auix-one-to-one-product_barcode-show input[value='4006381330001']"
             )

      refute has_element?(view, "#auix-one-to-one-product_barcode-show input:not([disabled])")

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "one-to-one", "products", "/#{bare.id}/show"))

      assert has_element?(
               view,
               "#auix-one-to-one-product_barcode-show > .auix-header .auix-one-to-one-empty-msg"
             )

      {:ok, view, _html} = live(conn, mirror_path(backend, "one-to-one", "products"))
      refute has_element?(view, "table.auix-items-table thead", "Product Barcode")
    end)
  end

  test "many-to-many membership is selected, toggled and saved", %{conn: conn} do
    each_backend(fn backend ->
      {[product_1, product_2], suppliers} = create_sample_products_with_suppliers(2, 4)
      [first | _rest] = suppliers
      all_ids = suppliers |> Enum.map(& &1.id) |> Enum.sort()
      new_path = mirror_path(backend, "many-to-many", "products", "/new")

      {:ok, view, _html} = live(conn, new_path)
      assert has_element?(view, "input[type='checkbox'][name='product[suppliers][]']")
      assert has_element?(view, "input[type='hidden'][name='product[suppliers][]']")
      assert options_count(view) == 4
      assert checked_ids(view) == []

      {:ok, _} =
        product_1
        |> Repo.preload(:suppliers)
        |> then(&MirrorCtx.update_product(&1, %{"suppliers" => [first.id]}))

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-many", "products", "/#{product_1.id}/edit"))

      assert options_count(view) == 4
      assert checked_ids(view) == [first.id]

      {:ok, view, _html} = live(conn, new_path)
      assert toggle_state(view) == :none
      toggle_all(view, "true")
      assert view |> checked_ids() |> Enum.sort() == all_ids
      assert toggle_state(view) == :all

      edit_2_path = mirror_path(backend, "many-to-many", "products", "/#{product_2.id}/edit")
      {:ok, view, _html} = live(conn, edit_2_path)
      assert toggle_state(view) == :all
      toggle_all(view, "false")
      assert checked_ids(view) == []
      assert toggle_state(view) == :none

      {:ok, view, _html} = live(conn, edit_2_path)

      view
      |> form("#auix-product-form", %{"product" => %{"suppliers" => [first.id]}})
      |> render_change(%{"_target" => ["product", "suppliers"]})

      assert toggle_state(view) == :mixed
      toggle_all(view, "true")
      assert view |> checked_ids() |> Enum.count() == 4
      assert toggle_state(view) == :all

      {:ok, view, _html} = live(conn, new_path)
      chosen = suppliers |> Enum.take(2) |> Enum.map(& &1.id)

      view
      |> form("#auix-product-form", %{
        "product" => %{
          "reference" => "m2m_ref",
          "name" => "Many suppliers",
          "quantity_initial" => "5",
          "suppliers" => chosen
        }
      })
      |> render_submit()

      added =
        MirrorCtx.Product |> Repo.get_by!(name: "Many suppliers") |> Repo.preload(:suppliers)

      assert Enum.count(added.suppliers) == 2
      assert join_row_count() == 7

      {:ok, view, _html} = live(conn, edit_2_path)

      view
      |> form("#auix-product-form", %{"product" => %{"suppliers" => [first.id]}})
      |> render_submit()

      assert join_row_count() == 4
      assert Repo.aggregate(MirrorCtx.Supplier, :count) == 4

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-many", "products", "/#{product_1.id}/edit"))

      view
      |> form("#auix-product-form", %{"product" => %{"suppliers" => [""]}})
      |> render_submit()

      assert join_row_count() == 3
      assert Repo.aggregate(MirrorCtx.Supplier, :count) == 4

      {:ok, view, _html} = live(conn, new_path)
      toggle_all(view, "true")

      view
      |> form("#auix-product-form", %{
        "product" => %{
          "reference" => "m2m_all",
          "name" => "All suppliers",
          "quantity_initial" => "5"
        }
      })
      |> render_submit()

      assert join_row_count() == 7

      # A supplier the suppliers' own `where` leaves out is no candidate, and toggle-all does
      # not select it, unless the product already holds it.
      outside = Repo.insert!(%MirrorCtx.Supplier{name: "Outside", country: "Abroad"})

      {:ok, view, _html} = live(conn, new_path)
      assert options_count(view) == 4
      toggle_all(view, "true")
      assert view |> checked_ids() |> Enum.sort() == all_ids

      {:ok, _} =
        product_1
        |> Repo.preload(:suppliers)
        |> then(&MirrorCtx.update_product(&1, %{"suppliers" => [outside.id]}))

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-many", "products", "/#{product_1.id}/edit"))

      assert options_count(view) == 5
      assert checked_ids(view) == [outside.id]
      toggle_all(view, "true")
      assert view |> checked_ids() |> Enum.sort() == Enum.sort([outside.id | all_ids])
    end)
  end

  test "many-to-many membership is shown read-only and is no index column", %{conn: conn} do
    each_backend(fn backend ->
      {[product | _rest], suppliers} = create_sample_products_with_suppliers(2, 4)
      %{"id_test-1" => bare} = create_sample_products(1, :test, %{quantity_initial: 1})

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-many", "products", "/#{product.id}/show"))

      refute has_element?(view, "#auix-many-to-many-suppliers-show input[type='checkbox']")

      for supplier <- suppliers do
        assert has_element?(
                 view,
                 "#auix-many-to-many-suppliers-show-options .auix-selected-list-item",
                 supplier.name
               )
      end

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-many", "products", "/#{bare.id}/show"))

      assert has_element?(
               view,
               "#auix-many-to-many-suppliers-show-options .auix-selected-list-empty-msg",
               "No items to show"
             )

      {:ok, view, _html} = live(conn, mirror_path(backend, "many-to-many", "products"))
      refute has_element?(view, "table.auix-items-table thead", "Supplier")
    end)
  end

  test "many-to-many label, header and footer actions are replaced and added", %{conn: conn} do
    each_backend(fn backend ->
      {[product | _rest], _suppliers} = create_sample_products_with_suppliers(2, 4)

      {:ok, view, _html} =
        live(
          conn,
          mirror_path(backend, "many-to-many-actions", "products", "/#{product.id}/edit")
        )

      refute has_element?(view, @toggle_all)

      assert has_element?(
               view,
               ".auix-checkbox-group-label-actions button[name='auix-custom-label-suppliers']"
             )

      assert has_element?(
               view,
               ".auix-checkbox-group-actions button[name='auix-custom-header-suppliers']"
             )

      assert has_element?(
               view,
               "[name='auix-many-to-many-footer-actions-suppliers'] button[name='auix-custom-footer-suppliers']"
             )
    end)
  end

  test "many-to-many options take their label from the related resource", %{conn: conn} do
    each_backend(fn backend ->
      {_products, suppliers} = create_sample_products_with_suppliers(2, 4)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "many-to-many-actions", "products", "/new"))

      assert view |> option_labels() |> Enum.sort() ==
               suppliers |> Enum.map(& &1.name) |> Enum.sort()
    end)
  end

  test "an embeds-one renders and saves its nested fields", %{conn: conn} do
    each_backend(fn backend ->
      [product] = create_sample_products_with_embeds(1)

      {:ok, view, _html} = live(conn, mirror_path(backend, "embeds", "products"))
      refute has_element?(view, "th", "Packaging")
      assert has_element?(view, "th", "Reference")
      assert view |> column_texts("table.auix-items-table tbody tr") |> Enum.count() == 1

      {:ok, view, _html} = live(conn, mirror_path(backend, "embeds", "products", "/new"))
      assert has_element?(view, ".auix-header-title", "Embeds")

      assert has_element?(
               view,
               ".auix-header-subtitle",
               "Creates a new 'Product' record in your database"
             )

      assert has_element?(view, ".auix-embeds-one-container")
      assert has_element?(view, "[name='product[packaging][material]']")
      assert has_element?(view, "[name='product[packaging][fragile]']")
      assert has_element?(view, "[name='product[packaging][notes]']")

      view
      |> form("#auix-product-form",
        product: %{
          reference: "John Test",
          name: "thetest@test.com",
          quantity_initial: 1,
          packaging: %{material: "bag", fragile: true, notes: "friends only"}
        }
      )
      |> render_submit()

      created = Repo.get_by!(MirrorCtx.Product, reference: "John Test")
      assert created.name == "thetest@test.com"
      assert created.packaging.fragile == true
      assert created.packaging.material == :bag

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "embeds", "products", "/#{product.id}/edit"))

      assert has_element?(view, ".auix-embeds-one-container")
      assert has_element?(view, "[name='product[packaging][material]']")
      assert has_element?(view, "[name='product[packaging][fragile]']")
      assert has_element?(view, "[name='product[packaging][notes]'][value='note 1']")

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "embeds", "products", "/#{product.id}/show"))

      assert has_element?(view, "div.auix-show-container input[name='notes'][value='note 1']")
    end)

    check_a_save_writes_only_the_embed_fields_the_embed_layout_of(conn)
    check_an_embed_value_no_input_of_the_form_sends_changes_nothi(conn)
  end

  test "an embeds-many lists its entries and opens expanded", %{conn: conn} do
    each_backend(fn backend ->
      [product] = create_sample_products_with_embeds(1)
      %{"id_test-1" => bare} = create_sample_products(1, :test, %{quantity_initial: 1})

      {:ok, view, _html} = live(conn, mirror_path(backend, "embeds", "products"))
      refute has_element?(view, "th", "Contacts")
      assert has_element?(view, "th", "Reference")

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "embeds", "products", "/#{product.id}/show"))

      assert has_element?(view, "div.auix-show-container a[name='auix-edit-product'] button")

      # The show view lists the entries: the events of the form's entry list change nothing.
      embeds = with_target(view, ".auix-embeds-many-container")

      for {event, params} <- [
            {"toggle-add-embeds", %{}},
            {"validate", %{"email" => "x@y.z"}},
            {"add-embeds-many", %{"email" => "x@y.z", "name" => "N"}},
            {"remove-entry", %{"entry_index" => 0}}
          ] do
        assert is_binary(render_click(embeds, event, params)), event
      end

      assert has_element?(
               view,
               "div.auix-show-container input[name='reference'][value='#{product.reference}']"
             )

      assert has_element?(
               view,
               "div.auix-show-container input[name='name'][value='#{product.name}']"
             )

      assert has_element?(view, ".auix-embeds-many-container")

      for contact <- product.contacts do
        assert has_element?(
                 view,
                 ".auix-embeds-many-container details input[name='email'][value='#{contact.email}']"
               )

        assert has_element?(
                 view,
                 ".auix-embeds-many-container details input[name='name'][value='#{contact.name}']"
               )
      end

      refute has_element?(view, ".auix-embeds-many-container details[open]")

      # The show view has no entries to remove, and an index that is not a number removes none.
      embeds = with_target(view, ".auix-embeds-many-container")

      for {event, params} <- [
            {"remove-entry", %{"entry_index" => 0}},
            {"remove-entry", %{"entry_index" => "0"}},
            {"no_such_event", %{}}
          ] do
        assert is_binary(render_click(embeds, event, params)), "#{event} #{inspect(params)}"
      end

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "embeds", "products", "/#{product.id}/edit"))

      for contact <- product.contacts do
        assert has_element?(
                 view,
                 ".auix-embeds-many-container input[value='#{contact.email}']"
               )
      end

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "embeds", "products", "/#{bare.id}/show"))

      assert has_element?(view, ".auix-embeds-many-container")
      refute has_element?(view, ".auix-embeds-many-container input[name='email']")

      for suffix <- ["show", "edit"] do
        {:ok, view, _html} =
          live(
            conn,
            mirror_path(backend, "embeds-expanded", "products", "/#{product.id}/#{suffix}")
          )

        assert has_element?(view, ".auix-embeds-many-container details[open]")
      end

      [nested] = create_sample_products_with_nested_embeds(1)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "default", "products", "/#{nested.id}/edit"))

      for {contact, i} <- Enum.with_index(nested.contacts),
          {phone, j} <- Enum.with_index(contact.phones) do
        assert has_element?(
                 view,
                 "details[name$='--contacts-#{i}'] input[name='product[contacts][#{i}][phones][#{j}][number]'][value='#{phone.number}']"
               )
      end

      assert has_element?(
               view,
               "details[name$='--packaging'] input[name='product[packaging][inserts][0][name]'][value='Foam']"
             )

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "default", "products", "/#{nested.id}/show"))

      for {contact, i} <- Enum.with_index(nested.contacts), phone <- contact.phones do
        assert has_element?(
                 view,
                 "details[name$='--contacts-#{i}'] input[name='number'][value='#{phone.number}']"
               )
      end

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "default", "products", "/#{bare.id}/edit"))

      refute has_element?(view, "details[name$='--contacts-0']")
    end)
  end

  test "embeds-many actions take the action_icons of the field", %{conn: conn} do
    each_backend(fn backend ->
      [product] = create_sample_products_with_embeds(1)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "embeds-expanded", "products", "/#{product.id}/edit"))

      assert has_element?(
               view,
               "div[name='auix-embeds_many-header_actions'] > button[title='Add new entry'] span.hero-sparkles"
             )

      assert has_element?(
               view,
               "div[name='auix-embeds_many-header_actions'] > button span.auix-action-label",
               "Add new entry"
             )

      assert has_element?(
               view,
               "div[name='auix-embeds_many-footer_actions'] button span.hero-plus"
             )

      assert has_element?(view, "#auix-remove-button-product_contacts-0 button span.hero-x-mark")

      view
      |> element(
        "div[name='auix-embeds_many-header_actions'] > button[phx-click='toggle-add-embeds']"
      )
      |> render_click()

      entry = %{"email" => "early@test.com", "name" => "Early"}

      # An add-entry event before the entry form is validated is ignored
      view
      |> with_target(".auix-embeds-many-container")
      |> render_hook("add-embeds-many", entry)

      refute has_element?(view, "div[name='auix-embeds_many-header_actions']")
      refute has_element?(view, ".auix-embeds-many-container input[value='early@test.com']")
    end)
  end

  test "two embeds on one schema save in one submit", %{conn: conn} do
    each_backend(fn backend ->
      {:ok, view, _html} = live(conn, mirror_path(backend, "embeds", "products", "/new"))

      view
      |> form("#auix-product-form")
      |> render_submit(%{
        product: %{
          reference: "two-embeds",
          name: "Two embeds",
          quantity_initial: 1,
          packaging: %{material: "box", fragile: "true", notes: "n"},
          contacts: %{
            "0" => %{email: "a@test.com", name: "A"},
            "1" => %{email: "b@test.com", name: "B"}
          }
        }
      })

      created = Repo.get_by!(MirrorCtx.Product, reference: "two-embeds")
      assert created.packaging.material == :box
      assert created.packaging.fragile == true
      assert created.packaging.notes == "n"

      assert created.contacts |> Enum.map(& &1.email) |> Enum.sort() == [
               "a@test.com",
               "b@test.com"
             ]

      edit_path = mirror_path(backend, "embeds", "products", "/#{created.id}/edit")
      {:ok, view, _html} = live(conn, edit_path)

      # Removing the first saved entry keeps the second one, in the form and once saved (#634)
      view |> element("#auix-remove-button-product_contacts-0 button") |> render_click()

      view
      |> element(
        "#auix-remove-button-product_contacts-0 .auix-confirm-button--actions button:first-of-type"
      )
      |> render_click()

      assert has_element?(view, "input[name='product[contacts][0][email]'][value='b@test.com']")
      refute has_element?(view, "input[name='product[contacts][1][email]']")
      kept_id = Enum.find(created.contacts, &(&1.email == "b@test.com")).id
      removed_id = Enum.find(created.contacts, &(&1.email == "a@test.com")).id

      # An entry added in the same edit, as the form holds it once it has validated.
      view
      |> form("#auix-product-form")
      |> render_change(%{product: %{contacts: %{"1" => %{email: "n@test.com", name: "N"}}}})

      assert has_element?(view, "input[name='product[contacts][1][email]'][value='n@test.com']")

      view
      |> form("#auix-product-form")
      |> render_submit(%{
        product: %{
          name: "Two embeds edited",
          packaging: %{material: "bag", fragile: "true", notes: "n"}
        }
      })

      edited = Repo.get!(MirrorCtx.Product, created.id)
      assert edited.name == "Two embeds edited"
      assert edited.packaging.material == :bag
      # The entry left is the stored one, under its own key, and the one added in the same edit
      # is a new one, not the removed one.
      assert [%{email: "b@test.com", id: ^kept_id}, %{email: "n@test.com", id: added_id}] =
               edited.contacts

      assert added_id not in [kept_id, removed_id]

      # A validation error on a nested record keeps the form open with the error.
      {:ok, view, _html} = live(conn, edit_path)

      view
      |> form("#auix-product-form")
      |> render_submit(%{
        product: %{
          name: "Invalid contact",
          contacts: %{"0" => %{email: "not-an-email", name: "A"}}
        }
      })

      assert has_element?(view, "#auix-product-form")
      assert has_element?(view, ".auix-flash--error")
      assert Repo.get!(MirrorCtx.Product, created.id).name == "Two embeds edited"

      # Entries of an embeds-many inside an embed, and inside a list entry, are removed and added
      # in place, and the save keeps the stored ones under their own keys.
      [nested] = create_sample_products_with_nested_embeds(1)
      nested_path = mirror_path(backend, "default-inline", "products", "/#{nested.id}/edit")
      {:ok, view, _html} = live(conn, nested_path)

      remove_embeds_entry(view, "product_packaging_0_inserts", 0)

      assert has_element?(
               view,
               "input[name='product[packaging][inserts][0][name]'][value='Divider']"
             )

      add_embeds_entry(view, "--packaging", %{"name" => "Tray"})

      assert has_element?(
               view,
               "input[name='product[packaging][inserts][1][name]'][value='Tray']"
             )

      remove_embeds_entry(view, "product_contacts_1_phones", 0)
      add_embeds_entry(view, "--contacts-1", %{"number" => "555-09"})
      [_first, second] = Enum.at(nested.contacts, 1).phones

      assert has_element?(
               view,
               "details[name$='--contacts-1'] input[name='product[contacts][1][phones][0][number]'][value='#{second.number}']"
             )

      assert has_element?(
               view,
               "details[name$='--contacts-1'] input[name='product[contacts][1][phones][1][number]'][value='555-09']"
             )

      for {phone, j} <- Enum.with_index(Enum.at(nested.contacts, 0).phones),
          do:
            assert(
              has_element?(
                view,
                "details[name$='--contacts-0'] input[name='product[contacts][0][phones][#{j}][number]'][value='#{phone.number}']"
              )
            )

      view |> form("#auix-product-form") |> render_submit()

      saved = Repo.get!(MirrorCtx.Product, nested.id)
      [foam, divider] = nested.packaging.inserts

      assert [%{id: kept, name: "Divider", note: "middle"}, %{name: "Tray", id: tray}] =
               saved.packaging.inserts

      assert kept == divider.id
      assert tray not in [foam.id, divider.id]

      assert [%{id: second_id, kind: "mobile"}, %{number: "555-09", id: added}] =
               Enum.at(saved.contacts, 1).phones

      assert second_id == second.id
      assert added not in Enum.map(Enum.at(nested.contacts, 1).phones, & &1.id)

      assert Enum.map(Enum.at(saved.contacts, 0).phones, &{&1.id, &1.kind}) ==
               Enum.map(Enum.at(nested.contacts, 0).phones, &{&1.id, &1.kind})

      # Removing every nested entry submits the field empty, and keeps the form id of the list.
      {:ok, view, _html} = live(conn, nested_path)
      remove_embeds_entry(view, "product_packaging_0_inserts", 0)
      remove_embeds_entry(view, "product_packaging_0_inserts", 0)
      assert has_element?(view, "input[type='hidden'][name='product[packaging][inserts]']")
      view |> form("#auix-product-form") |> render_submit()
      assert Repo.get!(MirrorCtx.Product, nested.id).packaging.inserts == []

      # A value the entry layout does not place is kept when another entry is removed.
      home = Enum.at(Repo.get!(MirrorCtx.Product, nested.id).contacts, 1)

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "embeds", "products", "/#{nested.id}/edit"))

      remove_embeds_entry(view, "product_contacts", 0)
      view |> form("#auix-product-form") |> render_submit()

      assert [%{id: home_id, phones: phones}] = Repo.get!(MirrorCtx.Product, nested.id).contacts
      assert home_id == home.id

      assert Enum.map(phones, &{&1.id, &1.number, &1.kind}) ==
               Enum.map(home.phones, &{&1.id, &1.number, &1.kind})
    end)

    check_removing_the_last_embeds_many_entry_then_changing_and_s(conn)
  end

  # Removes the entry at `index` of the embeds-many whose form field has the id `form_field_id`,
  # confirming the removal.
  @spec remove_embeds_entry(View.t(), binary(), non_neg_integer()) :: binary()
  defp remove_embeds_entry(view, form_field_id, index) do
    view |> element("#auix-remove-button-#{form_field_id}-#{index} button") |> render_click()

    view
    |> element(
      "#auix-remove-button-#{form_field_id}-#{index} .auix-confirm-button--actions button:first-of-type"
    )
    |> render_click()
  end

  # Adds `entry` to the embeds-many whose details name ends in `suffix`, through its add modal,
  # and closes the modal: two open add modals render the same flash id twice.
  @spec add_embeds_entry(View.t(), binary(), map()) :: binary()
  defp add_embeds_entry(view, suffix, entry) do
    view
    |> element(
      "details[name$='#{suffix}'] div[name='auix-embeds_many-header_actions'] > button[phx-click='toggle-add-embeds']"
    )
    |> render_click()

    target = with_target(view, ".auix-embeds-many-container:has(> details[name$='#{suffix}'])")
    render_hook(target, "validate", entry)
    render_hook(target, "add-embeds-many", entry)
    render_click(target, "toggle-add-embeds", %{})
  end

  @spec add_transaction(Plug.Conn.t(), View.t(), binary(), map()) :: View.t()
  defp add_transaction(conn, view, product_id, transaction) do
    {:ok, new_view, _html} =
      view
      |> element("a[name='auix-new-product__product_transactions-form']")
      |> render_click()
      |> follow_redirect(conn)

    assert has_element?(new_view, "#auix-product_transaction-new-modal")

    assert has_element?(
             new_view,
             "select[name='product_transaction[product_id]'] option[selected][value='#{product_id}']"
           )

    assert new_view
           |> render()
           |> LazyHTML.from_document()
           |> LazyHTML.query("select[name='product_transaction[product_id]']")
           |> LazyHTML.attribute("readonly") != []

    new_view
    |> form("#auix-product_transaction-form",
      product_transaction: %{
        quantity: "#{transaction.quantity}",
        type: transaction.type,
        cost: transaction.cost
      }
    )
    |> render_submit()

    {path, _flash} = assert_redirect(new_view)
    {:ok, reloaded_view, _html} = live(conn, path)
    reloaded_view
  end

  @spec column_texts(View.t(), binary()) :: [binary()]
  defp column_texts(view, selector) do
    view
    |> render()
    |> LazyHTML.from_document()
    |> LazyHTML.query(selector)
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
  end

  @spec option_texts(View.t(), binary(), binary()) :: [binary()]
  defp option_texts(view, select, prefix),
    do:
      view
      |> column_texts("#{select} option")
      |> Enum.filter(&String.starts_with?(&1, prefix))

  @spec join_row_count() :: non_neg_integer()
  defp join_row_count, do: Repo.aggregate(MirrorCtx.ProductSupplier, :count)

  @spec options_count(View.t()) :: non_neg_integer()
  defp options_count(view),
    do:
      view
      |> render()
      |> LazyHTML.from_document()
      |> LazyHTML.query(@checkbox_group)
      |> Enum.count()

  @spec option_labels(View.t()) :: [binary()]
  defp option_labels(view), do: column_texts(view, ".auix-checkbox-group-option-label")

  @spec checked_ids(View.t()) :: [binary()]
  defp checked_ids(view) do
    view
    |> render()
    |> LazyHTML.from_document()
    |> LazyHTML.query("#{@checkbox_group}[checked]")
    |> Enum.map(&(&1 |> LazyHTML.attribute("value") |> List.first()))
  end

  @spec toggle_all(View.t(), binary()) :: binary()
  defp toggle_all(view, state) do
    view
    |> form("#auix-product-form", %{"auix_toggle_all__suppliers" => state})
    |> render_change(%{"_target" => ["auix_toggle_all__suppliers"]})
  end

  @spec toggle_state(View.t()) :: :all | :none | :mixed
  defp toggle_state(view) do
    toggle = view |> render() |> LazyHTML.from_document() |> LazyHTML.query(@toggle_all)

    cond do
      LazyHTML.attribute(toggle, "checked") != [] -> :all
      toggle |> LazyHTML.attribute("class") |> to_string() =~ "auix-checkbox--mixed" -> :mixed
      true -> :none
    end
  end

  # Part of "a one-to-many list shows one row per child, and the empty state for no".
  @spec check_a_one_to_many_child_delete_ignores_client_functions_rec(Plug.Conn.t()) :: term()
  defp check_a_one_to_many_child_delete_ignores_client_functions_rec(conn) do
    each_backend(fn backend ->
      Process.register(self(), :auix_delete_probe)

      [{_owner_key, owner}] = create_sample_products_with_transactions(1, 1, :owner)
      [{_other_key, other}] = create_sample_products_with_transactions(1, 1, :other)

      owner_query = from(t in MirrorCtx.ProductTransaction, where: t.product_id == ^owner.id)
      other_query = from(t in MirrorCtx.ProductTransaction, where: t.product_id == ^other.id)

      owner_txn = Repo.one!(owner_query)
      other_txn = Repo.one!(other_query)

      # A child the child resource's own `where` leaves out is no row of the list.
      outside_txn =
        Repo.insert!(%MirrorCtx.ProductTransaction{
          product_id: owner.id,
          type: "outside-where",
          quantity: Decimal.new(-1),
          cost: Decimal.new(1)
        })

      {:ok, view, _html} =
        live(conn, mirror_path(backend, "one-to-many", "products", "/#{owner.id}/edit"))

      rows = "div[name='auix-one_to_many-product'] tbody tr"
      assert has_element?(view, rows, owner_txn.type)
      refute has_element?(view, rows, "outside-where")

      # Nor does its delete reach it.
      render_click(view, "auix_delete_child", %{
        "id" => outside_txn.id,
        "association" => "product_transactions"
      })

      assert Repo.get(MirrorCtx.ProductTransaction, outside_txn.id)

      # A legacy "delete" carrying function references evaluates nothing and deletes nothing.
      render_click(view, "delete", %{
        "id" => owner_txn.id,
        "get_function" => "send(:auix_delete_probe, :evaluated)",
        "delete_function" => "nil"
      })

      refute_receive :evaluated, 200
      assert Process.alive?(view.pid)
      assert Repo.get(MirrorCtx.ProductTransaction, owner_txn.id)

      # An unknown association deletes nothing.
      render_click(view, "auix_delete_child", %{
        "id" => owner_txn.id,
        "association" => "does_not_exist"
      })

      assert Repo.get(MirrorCtx.ProductTransaction, owner_txn.id)

      # A child of another parent deletes nothing.
      render_click(view, "auix_delete_child", %{
        "id" => other_txn.id,
        "association" => "product_transactions"
      })

      assert Repo.get(MirrorCtx.ProductTransaction, other_txn.id)

      # The child of the parent being edited still deletes.
      render_click(view, "auix_delete_child", %{
        "id" => owner_txn.id,
        "association" => "product_transactions"
      })

      refute Repo.get(MirrorCtx.ProductTransaction, owner_txn.id)

      # A child of the edited parent that the list's `where` leaves out deletes nothing.
      %{id: location_id} = 1 |> create_sample_product_locations(:del) |> Map.fetch!("id_1")
      located = create_sample_products(5, :test, %{product_location_id: location_id})
      hidden = Map.fetch!(located, "id_test-5")
      shown = Map.fetch!(located, "id_test-3")

      {:ok, location_view, _html} =
        live(
          conn,
          mirror_path(backend, "one-to-many", "product_locations", "/#{location_id}/edit")
        )

      render_click(location_view, "auix_delete_child", %{
        "id" => hidden.id,
        "association" => "products"
      })

      assert Repo.get(MirrorCtx.Product, hidden.id)

      render_click(location_view, "auix_delete_child", %{
        "id" => shown.id,
        "association" => "products"
      })

      refute Repo.get(MirrorCtx.Product, shown.id)

      # A list whose layout removed the row delete deletes nothing.
      kept = Map.fetch!(located, "id_test-1")

      {:ok, no_delete_view, _html} =
        live(
          conn,
          mirror_path(backend, "one-to-many-actions", "product_locations", "/#{location_id}/edit")
        )

      list = "div[name='auix-one_to_many-product_location']"
      assert has_element?(no_delete_view, "#{list} tbody tr a[name^='auix-edit-']")
      refute has_element?(no_delete_view, "#{list} a[name^='auix-delete-']")

      render_click(no_delete_view, "auix_delete_child", %{
        "id" => kept.id,
        "association" => "products"
      })

      assert Repo.get(MirrorCtx.Product, kept.id)

      # A form layout that leaves the list out deletes nothing.
      {:ok, no_list_view, _html} =
        live(conn, mirror_path(backend, "many-to-one", "products", "/#{other.id}/edit"))

      refute has_element?(no_list_view, "div[name='auix-one_to_many-product']")

      render_click(no_list_view, "auix_delete_child", %{
        "id" => other_txn.id,
        "association" => "product_transactions"
      })

      assert Repo.get(MirrorCtx.ProductTransaction, other_txn.id)

      Process.unregister(:auix_delete_probe)
    end)
  end

  # Part of "a one-to-many list shows one row per child, and the empty state for no".
  @spec check_a_parent_key_in_the_url_applies_only_to_a_new_child_of(Plug.Conn.t()) :: term()
  defp check_a_parent_key_in_the_url_applies_only_to_a_new_child_of(conn) do
    each_backend(fn backend ->
      [{_mine_key, mine}] = create_sample_products_with_transactions(1, 1, :mine)
      [{_victim_key, victim}] = create_sample_products_with_transactions(1, 1, :victim)
      path = mirror_path(backend, "one-to-many", "products")

      # A key that is no one-to-many parent key, such as the primary key, is ignored: the edit
      # saves the record it opened.
      {:ok, view, _html} =
        live(conn, "#{path}/#{mine.id}/edit?related_key=id&parent_id=#{victim.id}")

      view
      |> form("#auix-product-form", product: %{name: "Saved mine", quantity_initial: "1"})
      |> render_submit()

      assert Repo.get!(MirrorCtx.Product, mine.id).name == "Saved mine"
      assert Repo.get!(MirrorCtx.Product, victim.id).name == victim.name

      # A new child takes its parent from the URL, whatever key the client submits.
      child_path = mirror_path(backend, "one-to-many", "product_transactions")

      {:ok, new_view, _html} =
        live(conn, "#{child_path}/new?related_key=product_id&parent_id=#{mine.id}")

      new_view
      |> element("#auix-product_transaction-form")
      |> render_submit(%{
        "product_transaction" => %{
          "product_id" => victim.id,
          "type" => "test-type-parent",
          "quantity" => "4",
          "cost" => "1"
        }
      })

      created = Repo.get_by!(MirrorCtx.ProductTransaction, type: "test-type-parent")
      assert created.product_id == mine.id

      # A key no one-to-many field of a registered resource keeps on the child is not taken
      # from the URL either, and the log says why.
      Logger.configure(level: :warning)

      log =
        capture_log(fn ->
          assert {:ok, _view, _html} =
                   live(conn, "#{child_path}/new?related_key=type&parent_id=#{mine.id}")
        end)

      Logger.configure(level: :error)
      assert log =~ "`related_key` and `parent_id` were ignored for a new :product_transaction"

      # A parent the parent resource's own read does not return is not taken from the URL.
      unknown = Ecto.UUID.generate()

      {:ok, new_view, _html} =
        live(conn, "#{child_path}/new?related_key=product_id&parent_id=#{unknown}")

      new_view
      |> element("#auix-product_transaction-form")
      |> render_submit(%{
        "product_transaction" => %{
          "product_id" => mine.id,
          "type" => "test-type-unknown",
          "quantity" => "4",
          "cost" => "1"
        }
      })

      created = Repo.get_by!(MirrorCtx.ProductTransaction, type: "test-type-unknown")
      assert created.product_id == mine.id

      # The links send the value of the key the association keeps on the parent, which is not
      # always its primary key: the parent is then read by that key, within its `where`.
      {:ok, fresh_view, _html} = live(conn, "#{child_path}/new")
      %{socket: socket} = :sys.get_state(fresh_view.pid)

      by_reference =
        update_in(
          socket.assigns.auix.configurations.product.resource_config,
          &with_owner_key(&1, :product_transactions, :reference)
        )

      blank = struct(socket.assigns.auix.entity.__struct__)

      for {reference, expected} <- [{mine.reference, mine.reference}, {"no-such-reference", nil}] do
        params = %{"related_key" => "product_id", "parent_id" => reference}
        assigned = BasicHelpers.assign_new_entity(by_reference, params, blank)

        assert assigned.assigns.auix.entity.product_id == expected, reference
      end
    end)
  end

  # Part of "an embeds-one renders and saves its nested fields".
  @spec check_a_save_writes_only_the_embed_fields_the_embed_layout_of(Plug.Conn.t()) :: term()
  defp check_a_save_writes_only_the_embed_fields_the_embed_layout_of(conn) do
    each_backend(fn backend ->
      [product] = create_sample_products_with_embeds(1)
      path = mirror_path(backend, "embeds-expanded", "products")
      {:ok, view, _html} = live(conn, "#{path}/#{product.id}/edit")

      assert has_element?(view, "input[name='product[packaging][notes]'][readonly]")

      view
      |> element("#auix-product-form")
      |> render_submit(%{
        "product" => %{"packaging" => %{"material" => "bag", "notes" => "forged"}}
      })

      saved = Repo.get!(MirrorCtx.Product, product.id)
      assert saved.packaging.material == :bag
      assert saved.packaging.notes == "note 1"

      # A new embed takes no read-only value.
      {:ok, view, _html} = live(conn, "#{path}/new")

      view
      |> element("#auix-product-form")
      |> render_submit(%{
        "product" => %{
          "reference" => "embed-new",
          "name" => "Embed new",
          "quantity_initial" => "1",
          "packaging" => %{"material" => "crate", "notes" => "forged"}
        }
      })

      created = Repo.get_by!(MirrorCtx.Product, reference: "embed-new")
      assert created.packaging.material == :crate
      assert created.packaging.notes == nil

      # An embed whose form offers nothing for editing submits only its read-only values: a record
      # without the embed gets none, and a record with it keeps its own.
      %{socket: %{assigns: %{auix: auix}}} = :sys.get_state(view.pid)

      form_auix = %{
        configurations: auix.configurations,
        resource_name: :product,
        layout_tree: BasicHelpers.get_layout(auix, :product, :form),
        fields_to_reject: [:material, :fragile],
        entity: nil
      }

      params = %{"name" => "N", "packaging" => %{"material" => "bag", "notes" => "forged"}}

      assert FormParams.for_save(form_auix, params) == %{"name" => "N"}

      assert FormParams.for_save(%{form_auix | entity: saved}, params) ==
               %{"name" => "N", "packaging" => %{"notes" => "note 1"}}
    end)
  end

  # Part of "an embeds-one renders and saves its nested fields".
  @spec check_an_embed_value_no_input_of_the_form_sends_changes_nothi(Plug.Conn.t()) :: term()
  defp check_an_embed_value_no_input_of_the_form_sends_changes_nothi(conn) do
    each_backend(fn backend ->
      [product] = create_sample_products_with_embeds(1)
      path = mirror_path(backend, "embeds-expanded", "products")
      {:ok, view, _html} = live(conn, "#{path}/#{product.id}/edit")
      form = with_target(view, "#auix-product-edit-modal [data-phx-component]")

      # An embed without its id is the record's own embed while the form validates, as it is on
      # a save; no value at all for an embed leaves the embed as it is.
      # Inside an embed, the keys the form library reads as its own are text, the form type follows
      # from the record, and the entries of a list come under their position.
      for params <- [
            %{"packaging" => %{"material" => "bag"}},
            %{"packaging" => nil},
            %{"packaging" => ""},
            %{"contacts" => nil},
            %{"packaging" => %{"_form_type" => "destroy"}},
            %{"packaging" => %{"_form_type" => "nope", "_index" => %{"a" => 1}}},
            %{"packaging" => %{"_form_type" => %{"a" => 1}, "_persistent_id" => %{"a" => 1}}},
            %{"contacts" => %{"0" => %{"_persistent_id" => %{"a" => 1}, "email" => "a@b.c"}}},
            %{"contacts" => %{"0" => %{"_form_type" => "destroy", "email" => "a@b.c"}}},
            %{"contacts" => %{"abc" => %{"name" => "n"}, "-1" => %{"name" => "m"}}}
          ] do
        assert is_binary(render_click(form, "validate", %{"product" => params})), inspect(params)
      end

      # Entries that do not come under their position are not an emptied list: the save keeps
      # the stored ones.
      render_click(form, "save", %{
        "product" => %{"packaging" => nil, "contacts" => %{"abc" => %{"name" => "n"}}}
      })

      saved = Repo.get!(MirrorCtx.Product, product.id)
      assert saved.packaging.material == :box
      assert saved.packaging.notes == "note 1"
      assert length(saved.contacts) == 2
    end)
  end

  # Part of "two embeds on one schema save in one submit".
  @spec check_removing_the_last_embeds_many_entry_then_changing_and_s(Plug.Conn.t()) :: term()
  defp check_removing_the_last_embeds_many_entry_then_changing_and_s(conn) do
    each_backend(fn backend ->
      [product] = create_sample_products_with_nested_embeds(1)
      path = mirror_path(backend, "embeds", "products", "/#{product.id}/edit")
      {:ok, view, _html} = live(conn, path)

      # Each removal leaves the entries not removed yet, and no removed one comes back.
      for remaining <- [1, 0] do
        view |> element("#auix-remove-button-product_contacts-0 button") |> render_click()

        view
        |> element(
          "#auix-remove-button-product_contacts-0 .auix-confirm-button--actions button:first-of-type"
        )
        |> render_click()

        assert has_element?(view, "input[name='product[contacts][0][email]']") == (remaining == 1)
        refute has_element?(view, "input[name='product[contacts][#{remaining}][email]']")
      end

      # The field now renders one hidden input, which the form submits as "".
      assert has_element?(view, "input[type='hidden'][name='product[contacts]']")
      assert view |> form("#auix-product-form") |> render_change() |> is_binary()
      assert has_element?(view, "input[type='hidden'][name='product[contacts]']")

      # An entry added once every stored one is removed is a new one, not a removed one.
      view
      |> form("#auix-product-form")
      |> render_change(%{product: %{contacts: %{"0" => %{email: "n@test.com", name: "N"}}}})

      view |> form("#auix-product-form") |> render_submit()

      assert [%{email: "n@test.com", id: added_id}] =
               Repo.get!(MirrorCtx.Product, product.id).contacts

      assert added_id not in Enum.map(product.contacts, & &1.id)

      # Removing it, the only entry, saves an empty list.
      {:ok, view, _html} = live(conn, path)
      view |> element("#auix-remove-button-product_contacts-0 button") |> render_click()

      view
      |> element(
        "#auix-remove-button-product_contacts-0 .auix-confirm-button--actions button:first-of-type"
      )
      |> render_click()

      view |> form("#auix-product-form") |> render_submit()

      assert Repo.get!(MirrorCtx.Product, product.id).contacts == []
    end)
  end

  # The resource configuration with the one-to-many field keeping `owner_key` on its parent.
  @spec with_owner_key(map(), atom(), atom()) :: map()
  defp with_owner_key(resource_config, field_key, owner_key) do
    field = resource_config.fields[field_key]
    owned = %{field | data: Map.put(field.data, :owner_key, owner_key)}

    %{resource_config | fields: Map.put(resource_config.fields, field_key, owned)}
  end
end
