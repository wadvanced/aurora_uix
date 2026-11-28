# Organizing Modules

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

The examples share three schemas. `Product` has many `ProductTransaction` (`:product_transactions`, a
one-to-many) and belongs to a `ProductLocation` (`:product_location_id`, a many-to-one).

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

### Resources in one module, the UI in another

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

`InventoryMetadata` generates no module. `InventoryViews` generates the twelve modules of the first
example, under the same names. The resources can also be imported one by one:
`@auix_resource_metadata %{product: InventoryMetadata.auix_resource(:product)}`.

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

`ProductViews` generates the twelve modules of the first example, except that the product form is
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

The module generates the twelve modules of the first example, and two more:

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

## Separating Resource Metadata from UI Modules

Resource metadata can be defined **outside** the module that generates the UI. This separation enables powerful reusability patterns where metadata can be shared across multiple UI modules, views, and layouts.

### Why Separate Metadata?

Separating resource metadata from UI modules provides several benefits:

**1. Metadata Reusability**
- Define different metadata variants for the same schema
- Share metadata across multiple UI modules without duplication
- Create focused metadata sets for different use cases

**2. Avoiding Duplication**
- Field attributes (placeholders, validation rules, formatting) are defined once
- Field configurations don't need to be repeated across different UIs
- Changes to field behavior apply everywhere automatically

**3. One Schema, Many Representations**
Resource metadata is **not** a 1:1 relationship with schemas. One schema can have multiple metadata representations based on role/scope:
- **Product (Admin)** - All fields including stock, cost, inactive flag
- **Product (Customer)** - Only public fields like name, description, price
- **Product (Audit)** - Only audit fields like timestamps and who modified it
- **Product (Internal)** - Fields needed by internal teams

This allows you to define how each schema is represented once, then use those representations across different views based on who's viewing the data.

### Example Use Cases

You can create multiple metadata sets for the same schema:

```elixir
# Full product metadata - admin representation
auix_resource_metadata :product_admin do
  context Inventory
  schema Product
  field :id, hidden: true
  field :reference, required: true, length: 50
  field :name, required: true, length: 200
  field :description, html_type: :textarea
  field :quantity_at_hand, precision: 12, scale: 2
  field :quantity_initial, precision: 12, scale: 2
  field :list_price, precision: 12, scale: 2
  field :rrp, precision: 12, scale: 2
  field :inactive, disabled: false
  field :inserted_at, readonly: true
  field :updated_at, readonly: true
end

# Customer-facing product metadata
auix_resource_metadata :product_customer do
  context Inventory
  schema Product
  field :reference, required: true
  field :name, required: true
  field :description
  field :list_price
  field :rrp
end

# Audit/logging metadata
auix_resource_metadata :product_audit do
  context Inventory
  schema Product
  field :reference
  field :inserted_at, readonly: true
  field :updated_at, readonly: true
end
```

A view module takes the resources it needs from the metadata module and generates its UI from
them:

```elixir
# Admin portal uses the admin representation
defmodule MyAppWeb.Admin.ProductViews do
  use Aurora.Uix

  alias MyAppWeb.Metadata.Inventory.Product, as: ProductMetadata

  @auix_resource_metadata %{product_admin: ProductMetadata.auix_resource(:product_admin)}

  auix_create_ui do
    index_columns(:product_admin, [:reference, :name, :quantity_at_hand, :list_price])
  end
end
```

The generated modules are named after the view module and the schema, so route this one with
`auix_live_resources("/products", Admin.ProductViews.Product)` inside your web scope.

### Accessing Separated Metadata

To access metadata defined in another module, use the `auix_resource/1` function:

```elixir
@auix_resource_metadata %{product: MyApp.ResourceMetadata.auix_resource(:product)}
```

`auix_resource/1` returns the resolved `%Aurora.Uix.Resource{}`. `@auix_resource_metadata` takes a map of
resources by name, so the view refers to the resource by that name.

### Introspecting generated UI modules

A module that calls `auix_create_ui` exposes functions that are useful for debugging and for tooling that inspects the generated UI structure:

- **`auix_layouts/0`** — returns the layouts as you defined them, before the build (excluding the defaults Aurora UIX injects automatically). Useful for verifying that custom layout macros were applied correctly.

  ```elixir
  MyAppWeb.Admin.ProductViews.auix_layouts()
  ```

- **`auix_configurations/0`** — returns the full configuration map from which all LiveView code is generated. This is the "fat" intermediate representation: fields, metadata, module references, and resolved options. Useful when debugging unexpected rendering or when building tooling on top of Aurora UIX.

  ```elixir
  MyAppWeb.Admin.ProductViews.auix_configurations()
  ```

- **`auix_modules/0`** — maps the names of the generated and the imported modules to the modules. `auix_module/1` returns one of them.

  ```elixir
  MyAppWeb.Admin.ProductViews.auix_modules()
  ```

A generated module, such as `MyAppWeb.Admin.ProductViews.Product.Index`, tells its kind with
`auix_kind/0` and the fields its layout places with `auix_fields/0`.

### Recommended Project Structure

Organize your application with metadata modules in the web layer, grouped by the **schema context** they represent, while views are grouped by **role/app context**:

```
lib/my_app_web/
├── metadata/                    # Organized by SCHEMA CONTEXT
│   ├── inventory/               # (What domain data it represents)
│   │   ├── product.ex           # Product representations (admin, customer, audit)
│   │   └── order.ex             # Order representations (admin, customer, audit)
│   └── accounts/                # Another schema context
│       └── user.ex              # User representations
├── live/                        # Organized by ROLE/VIEW CONTEXT
│   ├── admin/                   # (Who uses it - admin users)
│   │   ├── product_views.ex
│   │   └── order_views.ex
│   ├── customer/                # (Who uses it - customers)
│   │   ├── product_views.ex
│   │   └── order_views.ex
│   └── public/                  # (Who uses it - public/guests)
│       └── catalog_views.ex
└── ...
```

**Key Insight:**
- **Metadata folder structure** mirrors **schema contexts** (inventory, accounts, etc.)
  - This shows *what data* the metadata represents
  - One schema can have many metadata variants (admin, customer, audit, etc.)
  
- **Live folder structure** mirrors **role/view contexts** (admin, customer, public, etc.)
  - This shows *who* uses each view
  - Each role-based view uses the appropriate metadata variant for that role

### Example Metadata Module

Create metadata modules in the web layer, organized by schema context:

```elixir
# lib/my_app_web/metadata/inventory/product.ex
defmodule MyAppWeb.Metadata.Inventory.Product do
  use Aurora.Uix
  
  alias MyApp.Inventory
  alias MyApp.Inventory.Product

  # Admin representation - all fields including sensitive data
  auix_resource_metadata :product_admin do
    context Inventory
    schema Product
    field :id, hidden: true
    field :reference, required: true, length: 50
    field :name, required: true, length: 200
    field :description, html_type: :textarea
    field :quantity_at_hand
    field :quantity_initial
    field :list_price, precision: 12, scale: 2
    field :rrp, precision: 12, scale: 2
    field :inactive, disabled: false
    field :inserted_at, readonly: true
    field :updated_at, readonly: true
  end

  # Customer representation - only public fields
  auix_resource_metadata :product_customer do
    context Inventory
    schema Product
    field :reference, required: true
    field :name, required: true
    field :description
    field :list_price
    field :rrp
  end

  # Audit representation - only audit/tracking fields
  auix_resource_metadata :product_audit do
    context Inventory
    schema Product
    field :reference
    field :inserted_at, readonly: true
    field :updated_at, readonly: true
  end
end
```

Then use the metadata in views organized by role:

```elixir
# lib/my_app_web/live/admin/product_views.ex
# The admin role sees the full product information
defmodule MyAppWeb.Admin.ProductViews do
  use Aurora.Uix

  alias MyAppWeb.Metadata.Inventory.Product, as: ProductMetadata

  @auix_resource_metadata %{product_admin: ProductMetadata.auix_resource(:product_admin)}

  auix_create_ui do
    index_columns(:product_admin, [
      :reference, :name, :quantity_at_hand, :list_price, :inactive
    ])

    edit_layout :product_admin do
      inline([:reference, :name])
      inline([:quantity_at_hand, :quantity_initial])
      inline([:list_price, :rrp])
      inline([:inserted_at, :updated_at, :inactive])
    end
  end
end
```

```elixir
# lib/my_app_web/live/customer/product_views.ex
# The customer role sees only public product information
defmodule MyAppWeb.Customer.ProductViews do
  use Aurora.Uix

  alias MyAppWeb.Metadata.Inventory.Product, as: ProductMetadata

  @auix_resource_metadata %{product_customer: ProductMetadata.auix_resource(:product_customer)}

  auix_create_ui do
    index_columns(:product_customer, [:reference, :name, :list_price, :rrp])

    show_layout :product_customer do
      inline([:reference, :name])
      inline([:description])
      inline([:list_price, :rrp])
    end
  end
end
```

### Single vs Multiple Resources

A metadata module may describe one schema in several ways, as above, or group related schemas:

```elixir
# lib/my_app_web/metadata/inventory/catalog.ex
defmodule MyAppWeb.Metadata.Inventory.Catalog do
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.Product
  alias MyApp.Inventory.ProductLocation

  auix_resource_metadata :product_admin, context: Inventory, schema: Product
  auix_resource_metadata :location_admin, context: Inventory, schema: ProductLocation
end
```

A view writes one `@auix_resource_metadata` line for each resource it takes:

```elixir
defmodule MyAppWeb.Admin.CatalogViews do
  use Aurora.Uix

  alias MyAppWeb.Metadata.Inventory.Catalog

  @auix_resource_metadata %{product_admin: Catalog.auix_resource(:product_admin)}
  @auix_resource_metadata %{location_admin: Catalog.auix_resource(:location_admin)}

  auix_create_ui()
end
```

A view that takes two resources over the same schema gives one of them its own module names; see
[Naming and reusing generated modules](../core/components.md#naming-and-reusing-generated-modules).

**Choose based on your preferences:**
- **Single module** - Good for small contexts with few schemas
- **Grouped module** - Good for related schemas (e.g., inventory catalog items)
- **Separate modules** - Good for large contexts or when schemas have complex, independent metadata

The repository's `test/support/mirror_web/variants/separated.ex` is a complete example.

### Reusable Layouts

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
