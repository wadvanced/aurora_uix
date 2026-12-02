# Reusing Resource Metadata and Layouts

An Aurora UIX application has two parts that can live apart. The **resource metadata** describes
what each schema offers: its fields and associations and how they may be rendered
(`auix_resource_metadata`). The **UI** chooses what each view shows and generates the modules
(`auix_create_ui`, with its layouts). In a small application one module declares both.

As the application grows, separate them. Declare the resources once and generate several UIs from
them, such as an admin and a customer view of the same schema; share a layout between modules; and
reuse a module already generated instead of generating it again.

| To... | Read |
|---|---|
| Declare resources once and generate several UIs | [Separating resource metadata](#separating-resource-metadata-from-ui-modules) |
| Share a layout between modules | [Reusable Layouts](#reusable-layouts) |
| Name a generated module, or use one again | [Naming and reusing generated modules](#naming-and-reusing-generated-modules) |
| See what a module generated | [Inspecting a views module](#inspecting-a-views-module) |

Most examples share three schemas. `Product` has many `ProductTransaction` (`:product_transactions`, a
one-to-many) and belongs to a `ProductLocation` (`:product_location_id`, a many-to-one).

## Separating Resource Metadata from UI Modules

A module can declare resources and generate no UI. The views modules take the resources they need from it:

```elixir
defmodule MyAppWeb.InventoryMetadata do
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.{Product, ProductLocation, ProductTransaction}

  auix_resource_metadata :product, context: Inventory, schema: Product
  auix_resource_metadata :product_transaction, context: Inventory, schema: ProductTransaction
  auix_resource_metadata :product_location, context: Inventory, schema: ProductLocation
end

defmodule MyAppWeb.InventoryViews do
  use Aurora.Uix

  alias MyAppWeb.InventoryMetadata

  @auix_resource_metadata InventoryMetadata.auix_resources()

  auix_create_ui do
    index_columns :product, [:reference, :name]

    edit_layout :product do
      inline [:reference, :name]
      stacked [:product_location_id, :product_transactions]
    end

    index_columns :product_transaction, [:type, :quantity, :cost]
    index_columns :product_location, [:reference, :name]
  end
end
```

`InventoryMetadata` generates no module. `InventoryViews` generates the four modules of each resource,
twelve in all (see [their names](#one-module)).

`@auix_resource_metadata` takes a map of resources by name, and the view refers to each resource by
that name:

| In the views module | Takes |
|---|---|
| `@auix_resource_metadata InventoryMetadata.auix_resources()` | Every resource |
| `@auix_resource_metadata %{product: InventoryMetadata.auix_resource(:product)}` | One resource; add entries to the map, or lines, for more |

`auix_resource/1` returns the resolved `%Aurora.Uix.Resource{}`.

### One schema, several representations

A resource is not tied one to one to its schema. Describe a schema once for each audience, with the
field options that audience needs. Each views module then lays out the fields it shows:

```elixir
# lib/my_app_web/metadata/product_metadata.ex
defmodule MyAppWeb.ProductMetadata do
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.Product

  auix_resource_metadata :product_admin do
    context Inventory
    schema Product
    field :reference, required: true
    field :list_price, precision: 12, scale: 2
    field :inserted_at, readonly: true
  end

  auix_resource_metadata :product_customer do
    context Inventory
    schema Product
    field :name, label: "Product"
    field :list_price, precision: 12, scale: 2
  end
end
```

```elixir
# lib/my_app_web/live/admin/product_views.ex
defmodule MyAppWeb.Admin.ProductViews do
  use Aurora.Uix

  alias MyAppWeb.ProductMetadata

  @auix_resource_metadata %{product_admin: ProductMetadata.auix_resource(:product_admin)}

  auix_create_ui do
    index_columns :product_admin, [:reference, :name, :quantity_at_hand, :list_price]
  end
end
```

```elixir
# lib/my_app_web/live/customer/product_views.ex
defmodule MyAppWeb.Customer.ProductViews do
  use Aurora.Uix

  alias MyAppWeb.ProductMetadata

  @auix_resource_metadata %{product_customer: ProductMetadata.auix_resource(:product_customer)}

  auix_create_ui do
    index_columns :product_customer, [:reference, :name, :list_price]

    show_layout :product_customer do
      inline [:reference, :name]
      stacked [:description, :list_price]
    end
  end
end
```

The generated modules are named after the views module and the schema, so route the first one with
`auix_live_resources("/products", Admin.ProductViews.Product)` inside your web scope. A views module
that takes two resources over one schema names the modules of one of them; see
[Two resources on one schema](#two-resources-on-one-schema).

A layout that leaves a field out does not protect it. Restrict who reaches each view with your router
and your data layer.

In a project of this size, group the metadata modules by the data they describe, and the views modules by
who uses them:

```text
lib/my_app_web/
├── metadata/      # product_metadata.ex, user_metadata.ex
└── live/
    ├── admin/     # product_views.ex
    └── customer/  # product_views.ex
```

## Reusable Layouts

Declare layouts in their own module with `auix_create_layout`, and bring them into any module
that generates a UI with `auix_create_ui include:`:

```elixir
defmodule MyAppWeb.ProductLayouts do
  use Aurora.Uix

  auix_create_layout do
    edit_layout :product do
      inline [:reference, :name]
    end
  end
end

defmodule MyAppWeb.ProductViews do
  use Aurora.Uix

  auix_resource_metadata :product, context: MyApp.Inventory, schema: MyApp.Product

  auix_create_ui include: MyAppWeb.ProductLayouts do
    show_layout :product do
      inline [:name]
    end
  end
end
```

`include` takes one module or a list. Each module returns its layouts from `auix_layouts/0`, so a
module with `auix_create_ui` can be included too. For one resource and layout type, the module's
own layout replaces an included one, and a later included module replaces an earlier one.
Included layouts are checked against the including module's resources, and the including module
recompiles when an included module changes.

## Naming and reusing generated modules

Every generated module has a name, an atom, in the module that declares it:

| Module | Default name | Named with |
|---|---|---|
| `.Index` | `:<schema>_index` | an `index_live` line |
| `.IndexComponent` | `:<schema>_index_component` | `module_name:` on `index_columns` |
| `.FormComponent` | `:<schema>_form_component` | `module_name:` on `edit_layout` |
| `.ShowComponent` | `:<schema>_show_component` | `module_name:` on `show_layout` |

`<schema>` is the last part of the schema module, in snake case. A name you give is the last part of the
module, as you wrote it: no suffix is added. `auix_modules/0` returns the modules by name, and
`auix_module/1` returns one. A generated module tells its kind with `auix_kind/0` and the fields its
layout places with `auix_fields/0`.

### One module

```elixir
defmodule MyAppWeb.InventoryViews do
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.{Product, ProductLocation, ProductTransaction}

  auix_resource_metadata :product, context: Inventory, schema: Product
  auix_resource_metadata :product_transaction, context: Inventory, schema: ProductTransaction
  auix_resource_metadata :product_location, context: Inventory, schema: ProductLocation

  auix_create_ui do
    index_columns :product, [:reference, :name]

    edit_layout :product do
      inline [:reference, :name]
      stacked [:product_location_id, :product_transactions]
    end

    index_columns :product_transaction, [:type, :quantity, :cost]
    index_columns :product_location, [:reference, :name]
  end
end
```

Every resource with a schema generates its four modules, also without a layout line. The modules, under
`MyAppWeb.InventoryViews`:

| Name | Module |
|---|---|
| `:product_index` | `Product.Index` |
| `:product_index_component` | `Product.IndexComponent` |
| `:product_form_component` | `Product.FormComponent` |
| `:product_show_component` | `Product.ShowComponent` |
| `:product_transaction_index` | `ProductTransaction.Index` |
| `:product_transaction_index_component` | `ProductTransaction.IndexComponent` |
| `:product_transaction_form_component` | `ProductTransaction.FormComponent` |
| `:product_transaction_show_component` | `ProductTransaction.ShowComponent` |
| `:product_location_index` | `ProductLocation.Index` |
| `:product_location_index_component` | `ProductLocation.IndexComponent` |
| `:product_location_form_component` | `ProductLocation.FormComponent` |
| `:product_location_show_component` | `ProductLocation.ShowComponent` |

The transactions list in the product form is rendered by `ProductTransaction.IndexComponent`. Each
association finds its resource by the schema it relates to, so neither field needs `resource:`.

### Reusing components from another views module

```elixir
defmodule MyAppWeb.ProductViews do
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.{Product, ProductLocation, ProductTransaction}

  auix_resource_metadata :product, context: Inventory, schema: Product
  auix_resource_metadata :product_transaction, context: Inventory, schema: ProductTransaction
  auix_resource_metadata :product_location, context: Inventory, schema: ProductLocation

  auix_create_ui do
    index_columns :product, [:reference, :name]

    # Without module_name: the name is :product_form_component and the module Product.FormComponent.
    edit_layout :product, module_name: :product_form do
      inline [:reference, :name]
      stacked [:product_location_id, :product_transactions]
    end

    index_columns :product_transaction, [:type, :quantity, :cost]
    index_columns :product_location, [:reference, :name]
  end
end

defmodule MyAppWeb.CatalogViews do
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.Product
  alias MyAppWeb.ProductViews

  auix_resource_metadata :catalog_product, context: Inventory, schema: Product

  @auix_resource_metadata %{
    product_transaction: ProductViews.auix_resource(:product_transaction),
    product_location: ProductViews.auix_resource(:product_location)
  }
  @auix_modules %{
    catalog_form: ProductViews.auix_module(:product_form),
    transactions_list: ProductViews.auix_module(:product_transaction_index_component)
  }

  auix_create_ui do
    index_columns :catalog_product, [:name]
    edit_layout :catalog_product, use: :catalog_form
    index_columns :product_transaction, use: :transactions_list
    index_columns :product_location, [:name]
  end
end
```

`ProductViews` generates the twelve modules of the [One module](#one-module) example, except that the product form is
`:product_form`, the module `Product.ProductForm`.

`:catalog_product` links its associations to the two resources `CatalogViews` imports, so the reused form
shows its location select and its transactions list. The list is rendered by `:transactions_list`.

`@auix_modules` imports a module under a name of your choice, and `use:` takes it for the resource of its
line instead of generating one. A `use:` line has no field list, no block and no other option. `CatalogViews`
imports `:catalog_form` and `:transactions_list`, and generates, under `MyAppWeb.CatalogViews`:

| Name | Module |
|---|---|
| `:product_index` | `Product.Index` |
| `:product_index_component` | `Product.IndexComponent` |
| `:product_show_component` | `Product.ShowComponent` |
| `:product_transaction_index` | `ProductTransaction.Index` |
| `:product_transaction_form_component` | `ProductTransaction.FormComponent` |
| `:product_transaction_show_component` | `ProductTransaction.ShowComponent` |
| `:product_location_index` | `ProductLocation.Index` |
| `:product_location_index_component` | `ProductLocation.IndexComponent` |
| `:product_location_form_component` | `ProductLocation.FormComponent` |
| `:product_location_show_component` | `ProductLocation.ShowComponent` |

Two rules are checked when the module compiles: the kind of the component matches the layout line, and
the resource has every field the layout of the component places. The two resources may have different
schemas. A LiveView cannot be taken this way. Two views modules that import from each other do not
compile.

### Two resources on one schema

```elixir
defmodule MyAppWeb.InventoryViews do
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.{Product, ProductLocation, ProductTransaction}

  auix_resource_metadata :product do
    context Inventory
    schema Product
    field :product_transactions, resource: :product_transaction_compact
  end

  auix_resource_metadata :product_transaction, context: Inventory, schema: ProductTransaction

  auix_resource_metadata :product_transaction_compact do
    context Inventory
    schema ProductTransaction
    field :cost, readonly: true
  end

  auix_resource_metadata :product_location, context: Inventory, schema: ProductLocation

  auix_create_ui do
    index_columns :product, [:reference, :name]

    edit_layout :product do
      inline [:reference, :name]
      stacked [:product_location_id, :product_transactions]
    end

    index_columns :product_transaction, [:type, :quantity, :cost, :inserted_at]

    edit_layout :product_transaction do
      inline [:type, :quantity, :cost]
      stacked [:product_id]
    end

    show_layout :product_transaction do
      inline [:type, :quantity, :cost]
    end

    index_columns :product_transaction_compact, [:type, :quantity], module_name: :transactions_compact
    edit_layout :product_transaction_compact, use: :product_transaction_form_component
    show_layout :product_transaction_compact, use: :product_transaction_show_component
    index_live :product_transaction_compact, module_name: :compact_transactions

    index_columns :product_location, [:reference, :name]
  end
end
```

The module generates the twelve modules of the [One module](#one-module) example, and two more:

| Name | Module |
|---|---|
| `:transactions_compact` | `ProductTransaction.TransactionsCompact` |
| `:compact_transactions` | `ProductTransaction.CompactTransactions`, the LiveView |

Two generated modules with one name do not compile. `:product_transaction` and
`:product_transaction_compact` describe the same schema, so the second one names its index component and
its LiveView, and takes the form and the show view of the first with `use:`, by their default names. The
transactions list in the product form is `ProductTransaction.TransactionsCompact`: the `resource:` option
of the field says which of the two resources the list shows. An association needs `resource:` only then.

`auix_resource_metadata` takes its options on the line, or a block that holds them with the field
options. It does not take both.

### In a LiveView you write

A LiveView you write attaches the components it needs with `auix_create_ui`, and generates nothing with
`generate: []`. `use:` takes the module that `auix_module/1` of the other views module returns, so the
LiveView needs no `@auix_modules`. With `MyAppWeb.ProductViews` from the example above:

```elixir
defmodule MyAppWeb.ProductReviewLive do
  use MyAppWeb, :live_view
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.{Product, ProductLocation, ProductTransaction}
  alias MyAppWeb.ProductViews

  auix_resource_metadata :product_review do
    context Inventory
    schema Product
    field :reference, readonly: true
  end

  auix_resource_metadata :product_transaction, context: Inventory, schema: ProductTransaction
  auix_resource_metadata :product_location, context: Inventory, schema: ProductLocation

  auix_create_ui generate: [] do
    edit_layout :product_review, use: ProductViews.auix_module(:product_form)
    index_columns :product_transaction, use: ProductViews.auix_module(:product_transaction_index_component)
  end

  def mount(%{"id" => id}, _session, socket), do: {:ok, assign(socket, :id, id)}

  def render(assigns) do
    ~H"""
    <.live_component
      module={ProductViews.auix_module(:product_form)}
      id="product-review-form"
      resource={:product_review}
      entity_id={@id}
    />
    """
  end
end
```

The LiveView generates no module. `resource` is a name: the component looks it up in the LiveView that
renders it, and serves it with the layout its `use:` line attached. It raises `ArgumentError` in three
cases: that LiveView has no `auix_create_ui`; it has no such resource; it attaches another module to the
resource. Without `resource` a component serves the resource it was generated for.
A component keeps its resource: give another resource a component with its own `id`.

`:product_review` describes `Product` with its own field options. The second `use:` line attaches the
index component that lists the transactions inside the form.

### Routes

Route to a renamed LiveView with `index_live:`:

```elixir
auix_live_resources("/compact-transactions", MyAppWeb.InventoryViews.ProductTransaction,
  index_live: :compact_transactions
)
```

## Inspecting a views module

A module that calls `auix_create_ui` has these functions, useful when debugging and for tools:

| Function | Returns |
|---|---|
| `auix_modules/0` | The generated and the imported modules, by name |
| `auix_module/1` | The module of one name |
| `auix_layouts/0` | The layouts as you declared them, without the defaults Aurora UIX adds |
| `auix_configurations/0` | Everything the code is generated from: fields, metadata, modules and resolved options |

A generated module, such as `MyAppWeb.Admin.ProductViews.Product.Index`, tells its kind with
`auix_kind/0` and the fields its layout places with `auix_fields/0`.

## Related guides

- [Reusable Components](components.md) — embed the generated views in your own LiveViews
- [Resource Metadata](resource_metadata.md) — what a resource declares
- [Layout System](layouts.md) — the layout DSL
- [Getting Started](../introduction/getting_started.md#add-routes-to-the-router) — routes of the views
