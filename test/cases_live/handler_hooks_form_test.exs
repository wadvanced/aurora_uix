defmodule Aurora.UixWeb.Test.HandlerHooksFormTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  use Aurora.Uix.CoreComponentsImporter

  import ExUnit.CaptureLog

  alias Aurora.Uix.Guides.Inventory
  alias Aurora.Uix.Guides.Inventory.Product
  alias Aurora.Uix.Repo

  require Logger

  auix_resource_metadata(:product, context: Inventory, schema: Product)

  # When you define a link in a test, add a line to test/support/app_web/routes.ex
  # See section `Including cases_live tests in the test server` in the README.md file.
  auix_create_ui do
    index_columns(:product, [:id, :reference, :name, :description, :quantity_at_hand])

    show_layout :product do
      inline([:reference, :name, :description])
      inline([:quantity_at_hand, :quantity_initial])
      inline([:list_price, :rrp])
    end

    edit_layout :product, edit_handler_module: Aurora.UixWeb.FormHandlerHook do
      inline([:reference, :name, :description])
      inline([:quantity_at_hand, :quantity_initial])
      inline([:list_price, :rrp])
    end
  end

  test "Test CREATE new, context, basic layout", %{conn: conn} do
    delete_all_inventory_data()
    {:ok, view, _html} = live(conn, "/handler-hooks-form-products/new")

    reference =
      :nanosecond
      |> System.system_time()
      |> to_string()
      |> then(&"test-#{&1}")

    assert view
           |> element("div#auix-product-new-modal header")
           |> render() =~ "New Product"

    view
    |> form("#auix-product-form",
      product: %{reference: reference, name: "This is the first test", quantity_initial: 11}
    )
    |> render_submit()

    {:ok, _view, new_html} = live(conn, "/handler-hooks-form-products")

    assert new_html =~ "Listing Products"
    assert new_html =~ reference
  end

  test "Test main edit link", %{conn: conn} do
    delete_all_inventory_data()

    product =
      1
      |> create_sample_products(:test)
      |> Map.get("id_test-1")

    unique_name =
      :nanosecond
      |> System.system_time()
      |> to_string()
      |> then(&"name-#{&1}")

    {:ok, view, _html} = live(conn, "/handler-hooks-form-products")

    view
    |> element(
      "tr[id^='products'] a[name='auix-edit-product'][phx-value-route_path$='#{product.id}/edit']"
    )
    |> render_click()
    |> tap(&assert &1 =~ "auix-save-product")

    view
    |> form("#auix-product-form",
      product: %{name: unique_name, quantity_initial: 11}
    )
    |> render_submit()

    refute product.id
           |> Inventory.get_product()
           |> Map.get(:name) == unique_name

    assert product.id
           |> Inventory.get_product()
           |> Map.get(:name) == product.name

    check_a_control_of_the_host_s_own_reaches_the_save_under_a_na(conn)
  end

  # Part of "Test main edit link".
  @spec check_a_control_of_the_host_s_own_reaches_the_save_under_a_na(Plug.Conn.t()) :: term()
  defp check_a_control_of_the_host_s_own_reaches_the_save_under_a_na(conn) do
    delete_all_inventory_data()
    {:ok, view, _html} = live(conn, "/handler-hooks-form-products/new")

    Logger.configure(level: :warning)
    on_exit(fn -> Logger.configure(level: :error) end)

    # Two submit buttons of the host's own, named under the form: `product[_send_now]` and
    # `product[send_now]`.
    log =
      capture_log(fn ->
        view
        |> with_target("#auix-product-new-modal [data-phx-component]")
        |> render_click("save", %{
          "product" => %{
            "reference" => "host-control",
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
             Repo.get_by!(Product, reference: "host-control")
  end
end

defmodule Aurora.UixWeb.FormHandlerHook do
  use Aurora.Uix.Templates.Basic.Handlers.FormImpl

  alias Aurora.Uix.Templates.Basic.Handlers.FormImpl
  alias Phoenix.LiveView.Socket

  @impl FormImpl
  @spec save_entity(map(), Socket.t()) :: {:ok, struct()} | {:error, Ecto.Changeset.t()}
  def save_entity(%{assigns: %{action: :edit, auix: auix}}, _entity_params) do
    {:ok, auix.entity}
  end

  # Reads two controls of its own, and records what it received of each.
  def save_entity(%{assigns: %{action: :new}} = socket, %{"_send_now" => send_now} = params) do
    description = "_send_now: #{inspect(send_now)}, send_now: #{inspect(params["send_now"])}"

    super(socket, params |> Map.delete("_send_now") |> Map.put("description", description))
  end

  def save_entity(socket, entity_params), do: super(socket, entity_params)
end
