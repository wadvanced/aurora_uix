# Resource Metadata

Aurora UIX uses resource metadata to describe your data models and their UI behavior. This declarative system enables rich, metadata-driven UI configuration for Ecto schemas and custom data structures in Phoenix LiveView applications.

Resource metadata transforms schema definitions into complete UI configurations, automatically handling type inference, associations, and field rendering strategies.

## Overview

Resource metadata bridges the gap between data schema definitions and UI requirements. While schemas (Ecto or Ash) define data structure and validation rules, they don't contain presentation logic. Aurora UIX's metadata system adds UI-specific properties to fields and associations, enabling complete CRUD UI generation with minimal boilerplate.

Aurora UIX supports two backend types:

- **Context-based** - Traditional Phoenix Context modules with Ecto schemas
- **Ash Framework** - Ash resources with declarative actions

## Key Concepts

### Resources

A **Resource** is the central configuration object that describes how a schema should be rendered in the UI. It maps a schema's fields and associations to field metadata that drives rendering and interaction.

### Fields and Associations

Fields and associations are the central elements driving UI rendering:

- **Fields** - Individual attributes mapped to HTML input elements (text, number, checkbox, etc.)
- **Associations** - Schema relationships that create complex UI interactions:
  - **Many-to-One** (`belongs_to`) - Rendered as select dropdowns with options
  - **One-to-Many** (`has_many`) - Rendered as nested lists with add/edit/delete actions
  - **Embeds** (`embeds_one`, `embeds_many`) - Nested schema structures rendered inline

### Configuration via Macro

The `auix_resource_metadata/3` macro provides a declarative interface for configuring both fields and associations with UI-specific properties. It processes the schema at compile-time, generating a `Aurora.Uix.Resource` struct with complete metadata.


## Metadata Generation Process

Resource metadata generation follows a multi-step compile-time process that adapts based on the backend type (Context-based or Ash Framework):

### Common Steps (Both Backends)

1. **Backend Detection** - Determines resource type (`:ctx` for Context-based, `:ash` for Ash Framework) based on provided options
2. **Configuration Application** - Applies user-defined customizations from the resource metadata block to fields
3. **Field Ordering** - Maintains field order as defined in configuration, with unconfigured fields appended at the end
4. **Finalization** - Converts field lists to maps for efficient runtime access and generates a `fields_order` list

### Context-based Resources (Ecto)

For traditional Phoenix Context modules with Ecto schemas:

1. **Schema Parsing** - Inspects schema fields, types, and associations at compile-time using Ecto's reflection API (`__schema__/1`, `__changeset__/0`)
2. **Field Initialization** - Creates `Aurora.Uix.Field` structs with default values based on Ecto types (`:string` → `:text`, `:boolean` → `:checkbox`, etc.)
3. **Association Processing** - Detects and configures:
   - `belongs_to` → Many-to-one associations (rendered as select dropdowns)
   - `has_many` → One-to-many associations (rendered as nested lists)
   - `embeds_one`/`embeds_many` → Embedded schemas (rendered inline)
4. **Context Function Discovery** - Infers CRUD function names from context module (e.g., `list_products/1`, `get_product/2`)

### Ash Framework Resources

For Ash resources with declarative actions:

1. **Resource Parsing** - Inspects Ash resource attributes, relationships, and actions using `Ash.Resource.Info` API
2. **Type Conversion** - Maps Ash types to Ecto-compatible types:
   - `Ash.Type.String` → `:string`
   - `Ash.Type.Integer` → `:integer`
   - `Ash.Type.Decimal` → `:decimal`
   - `Ash.Type.UtcDatetime` → `:utc_datetime`
   - Parameterized types and custom types are handled appropriately
3. **Field Initialization** - Creates `Aurora.Uix.Field` structs with Ash-specific metadata (constraints, validations)
4. **Relationship Processing** - Detects and configures:
   - `belongs_to` → Many-to-one relationships (rendered as select dropdowns)
   - `has_many` → One-to-many relationships (rendered as nested lists)
   - Embedded resources → Nested Ash resources (rendered inline with `__` naming convention)
5. **Calculations and Aggregates** - Discovers Ash calculations and aggregates and parses them into fields when they yield a predictable type (`count → :integer`, `exists → :boolean`, `sum/max/min/avg → :float`, scalar calculation types). Both are disabled in forms. Fields whose type can't be inferred can be overridden via the metadata block — see [Calculations and Aggregates](ash_integration.md#calculations-and-aggregates).
6. **Action Resolution** - Discovers CRUD actions from Ash resource:
   - Prioritizes primary actions (`:read`, `:create`, `:update`, `:destroy`)
   - Falls back to first available action of the required type
   - Validates pagination support for list operations
   - Creates function references wrapped in `Aurora.Uix.Integration.Connector` structs

### Embedded Resource Naming

Both backends follow a consistent naming pattern for embedded/associated resources:

- Parent resource: `:post`
- Embedded resource: `:post__comment` (double underscore notation)
- Nested embedded: `:post__comment__reply` (continues the pattern)

This compile-time generation ensures minimal runtime overhead while providing complete UI configuration through introspection, regardless of the backend framework used.

## Defining Resource Metadata

Use the `auix_resource_metadata/3` macro in your module. This macro accepts:
- `name` - A unique identifier for the resource (atom)
- `opts` - Configuration options for the resource backend
- `do` block - Field configuration using the `field/2` or `fields/2` macros

Aurora UIX supports two types of resource backends:

1. **Context-based Resources** - Traditional Phoenix Context modules with Ecto schemas
2. **Ash Framework Resources** - Ash resources

### Context-based Resources

For traditional Ecto schemas with Phoenix Context modules:

- `:schema` (module()) - Required. Your Ecto schema module
- `:context` (module()) - Required. Context module with CRUD functions

### Ash Framework Resources

For Ash Framework resources:

- `:ash_resource` (module()) - Required. Your Ash resource module
- `:ash_actor_assign` (atom()) - Optional. Name of the `socket.assigns` key that
  holds the actor used to authorize policy-protected resources. Default `nil`
  (no `actor:` forwarded). When set, every CRUD call generated by Aurora UIX
  receives `actor: socket.assigns[<assign>]`. `:actor_assign` is accepted as an
  alias.

  ```elixir
  auix_resource_metadata :template,
    ash_resource: MyApp.Templates.InterfaceDocumentTemplate,
    ash_actor_assign: :current_user
  ```

  See [Ash Integration → Authorization & policies](ash_integration.md#authorization--policies)
  for the worked example, troubleshooting checklist, and the full behaviour
  matrix.

When using Ash resources, you can also use `:schema` as an alias for `:ash_resource` 

### Display Name and Title

Both backends accept two optional presentation options, independent of the resource's
identifier (the macro's first positional `name` argument):

- `:name` (`binary()` or 0-arity `function()`) - Optional. The resource's display name, used
  to build default titles and action labels (e.g. `"New {name}"`, `"Edit {name}"`). Defaults
  to the capitalized schema module name (e.g. `MyApp.Product` → `"Product"`).
- `:title` (`binary()` or 0-arity `function()`) - Optional. The resource's display title, used
  in other title/subtitle defaults (e.g. `"Listing {title}"`, `"Back to {title}"`). Defaults
  to the capitalized schema source/table name (e.g. `"products"` → `"Products"`).

In addition to a plain `binary()`, both options accept a captured 0-arity function returning a
`binary()`, evaluated wherever the default is built:

```elixir
auix_resource_metadata :product,
  schema: MyApp.Inventory.Product,
  context: MyApp.Inventory,
  name: "Product",
  title: &MyApp.Inventory.Product.display_title/0
```

This is a different mechanism from the arity-1, `assigns`-receiving functions accepted by
per-layout title/subtitle options (`:page_title`, `:edit_title`, and similar) — see
[Layout System → Dynamic Titles & Subtitles](layouts.md#dynamic-titles--subtitles) for that.

Let's see examples for both approaches:

### Example Schema

```elixir
defmodule Aurora.Uix.Guides.Inventory.Product do
  use Ecto.Schema

  schema "products" do
    field(:reference, :string)
    field(:name, :string)
    field(:description, :string)
    field(:quantity_at_hand, :decimal)
    field(:quantity_initial, :decimal)
    field(:quantity_entries, :decimal)
    field(:quantity_exits, :decimal)
    field(:cost, :decimal)
    field(:msrp, :decimal)
    field(:rrp, :decimal)
    field(:list_price, :decimal)
    field(:discounted_price, :decimal)
    field(:weight, :decimal)
    field(:length, :decimal)
    field(:width, :decimal)
    field(:height, :decimal)
    field(:image, :binary)
    field(:thumbnail, :binary)
    field(:status, :string, default: "in_stock")
    field(:deleted, :boolean, default: false)
    field(:inactive, :boolean, default: false)

    timestamps()
  end

```

### Context-based Resource Configuration

To generate the resource metadata for a Context-based resource:

```elixir
defmodule MyAppWeb.ProductViews do
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.Product

  auix_resource_metadata :product, context: Inventory, schema: Product do
    field :name, placeholder: "Product name", max_length: 40, required: true
    field :description, max_length: 255
    field :price, precision: 12, scale: 2, readonly: true
  end
end
```

### Ash Resource Configuration

For Ash Framework resources, use `:ash_resource`:

```elixir
defmodule MyAppWeb.BlogViews do
  use Aurora.Uix

  alias MyApp.Blog
  alias MyApp.Blog.Post
  alias MyApp.Blog.Author

  auix_resource_metadata :author, ash_resource: Author do
    field :name, required: true
    field :bio, html_type: :textarea
  end
end
```

### Generated Resource Structure

The macro generates a `Aurora.Uix.Resource` struct containing:

- `name` - The resource identifier (`:product`)
- `schema` - The Ecto schema or Ash resource module
- `context` - Context module
- `type` - Backend type (`:ctx` for Context, `:ash` for Ash)
- `fields` - A map of field configurations by key
- `fields_order` - List of field keys in display order
- `opts` - Additional configuration options

**Example output:**

```elixir
%{
  product: %Aurora.Uix.Resource{
    name: :product,
    schema: Product,
    context: Inventory,
    type: :ctx,  # or :ash for Ash resources
    opts: [],
    fields: %{
      id: %Aurora.Uix.Field{key: :id, type: :binary_id, html_type: :text, ...},
      name: %Aurora.Uix.Field{key: :name, type: :string, html_type: :text, ...},
      description: %Aurora.Uix.Field{key: :description, type: :string, ...},
      product_location_id: %Aurora.Uix.Field{
        key: :product_location_id,
        type: :binary_id,
        html_type: :select,
        data: %{resource: :product_location, option_label: :name, ...}
      }
    },
    fields_order: [:id, :name, :description, :product_location_id, ...]
  }
}
```

### Backend Types

Aurora UIX automatically detects the backend type based on the options provided:

- **`:ctx`** - When using `:schema` and `:context` options with Ecto schemas
- **`:ash`** - When using `:ash_resource` (or Ash resource modules)

The backend type determines how CRUD operations are resolved:

- **Context backend** - Looks for functions like `list_products/1`, `get_product/2`, 
  `create_product/1` in the context module
- **Ash backend** - Resolves actions like `:read`, `:create`, `:update`, `:destroy` 
  from the Ash resource

> **Note:** Aurora UIX's architecture supports custom backend implementations beyond Context
> and Ash. You can integrate other data layers or frameworks by implementing the required
> behaviours. See [Defining Custom Backends](../advanced/advanced_usage.md#defining-custom-backends)
> in the Advanced Usage guide for details.

- `Aurora.Uix.Resource` - Holds information about the resource to be rendered.
- `Aurora.Uix.Field` - Struct for the available field properties.

## Field Properties

Each field in the resource metadata is a `Aurora.Uix.Field` struct with the following properties:

### Field Metadata

- `key` - Schema's unique identifier for the field (atom)
- `name` - The field key as a binary string
- `type` - Ecto schema type (e.g., `:string`, `:integer`, `:decimal`, `:boolean`, `:utc_datetime`, 
    `:one_to_many_association`, `:many_to_one_association`, `:embeds_one`, `:embeds_many`)
- `html_type` - The HTML type inferred from Ecto type. Common values: `:text`, `textarea`, `:number`,
    `:checkbox`, `:select`, `:datetime-local`, `:time` 
    
- `resource` - Reference to the resource this field belongs to

### Display and Interaction

- `label` - Display label for the field (auto-generated from field name if not specified)
- `placeholder` - Placeholder text for input fields
- `html_id` - A unique HTML id for the field (auto-generated)
- `renderer` - Optional custom rendering function or component, applied to the **form (edit)** and **show** layouts unless a more specific per-layout renderer is set
- `index_renderer` - Optional custom rendering function or component, applied only to the **index** layout (does not fall back to `renderer`)
- `edit_renderer` - Optional custom rendering function or component, applied only to the **form (edit)** layout (falls back to `renderer` when not set)
- `show_renderer` - Optional custom rendering function or component, applied only to the **show** layout (falls back to `renderer` when not set)

### Validation and Constraints

- `length` - Maximum allowed length of input (typically 255 for strings)
- `precision` - Total number of digits for numeric fields (`:decimal`, `:float`)
- `scale` - Number of digits to the right of decimal separator for numeric fields
- `required` - If true, the field should not be empty
- `filterable?` - If true, the field can participate in filtering UI interfaces. The index filter applies only
  these fields, each with the conditions its filter bar lists; a filter the client sends for another field or
  condition is ignored. The filter compares the stored value, not the rendered one, so set it to `false` on a
  column whose renderer masks or shortens its value, or the full value can be searched
- `sortable?` - If true, the index column header offers sorting. The parser sets it from the column type; fields no parser produced default to `false`

### Presentation State

- `hidden` - If true, the field is included but not visible
- `readonly` - If true, the field should not accept changes (rendered but not editable)
- `disabled` - If true, the field does not participate in form interaction (appears disabled)
- `omitted` - If true, the field is completely excluded from the UI (as if it doesn't exist)

A save keeps only the fields the form layout places that are neither `readonly`, `disabled` nor
`omitted`; a value the client sends for any other field is dropped before your changeset sees it.
Keys that start with `_` are kept: name a control of your own under the form that way, such as a
submit button `product[_send_now]`. A key that names no field the form offers is dropped with no
error on the page, and the save logs a warning that names it.

A renderer of your own writes a field in its own shape, and the save takes what it sends, when it
is declared for the form: with `edit_renderer:`, with `renderer:` on the field in the form layout
itself, or in the form layout's `renderers:` table. A `renderer:` of the resource metadata, which
the layouts share, and an entry of another `renderers:` table, do so for a field of
one input only. An association, an embed and a list the default renderer only shows keep the rules
of the default renderer under such a renderer, because it may leave the form to the default one:
declare `edit_renderer:` for a renderer that writes their inputs in the form. The renderers of the
library's catalog, such as `:badge` or `:toggle_switch`, take the single value their input submits.

Inside an embed or a one-to-one form the rule applies with that form's own layout: an `embeds_one`
or one-to-one form takes its `readonly` values from the record it edits, and one that offers
nothing for editing writes nothing to a record without it. An `embeds_many` entry of a schema
without a primary key keeps the read-only values it submits, because the backend rebuilds each
such entry from the form. A list the default renderer shows read-only, such as an array of values,
is not saved unless a renderer declared for the form renders an input for it.

`omitted` and `hidden` shape the forms, the show views and the default index. A field you name in
`index_columns` is a column of that index whatever they say.

The options of a select, the candidates of a many-to-many and the rows of a one-to-many list are
read with the field's own `query_opts` and with the `where` the related resource's own views list
with: its index layout's, or else the resource's. A select or a many-to-many also lists the records
the field already holds, whatever that `where` says, so a form never loses the value it opened
with. That `where` bounds what a form lists, not what it saves: your changeset or action refuses an
id it must not take.

### Field Data

The `data` property is a versatile map that holds configuration specific to the field's purpose and type. Its structure varies depending on the field's functionality:

**For many-to-one associations (`:many_to_one_association`):**

- `resource` - The resource name of the related entity
- `owner_key` - The foreign key field on this schema
- `related` - The related schema module
- `related_key` - The primary key of the related entity
- `option_label` - Field name (atom), or function (arity 1 or 2) to generate dropdown labels
- `query_opts` - Optional keyword list with `:order_by` and `:where` clauses for filtering options

**For one-to-many associations (`:one_to_many_association`):**

- `resource` - The resource name of the related entities (may be `nil` if not configured)
- `owner_key` - The primary key on this schema
- `related` - The related schema module
- `related_key` - The foreign key field on the related schema

**For embedded schemas (`:embeds_one`, `:embeds_many`):**

- `owner` - The owner schema module
- `resource` - The embedded resource name (follows `parent__embed` naming pattern)
- `related` - The embedded schema module
- `expanded` - (`:embeds_many` only) Controls whether the embedded collection renders expanded or
  collapsed on initial load, in both show and edit modes. Defaults to `false` (collapsed). Accepts a
  boolean or a captured function of arity 1 (`&MyApp.fun/1`, not an inline `fn` — field options are
  escaped at compile time) that receives the rendering assigns and returns a boolean. The runtime
  collapse/expand toggle stays available regardless. Configure it via the `:expanded` field option:

  ```elixir
  # Always expanded
  field :addresses, expanded: true

  # Expanded conditionally, based on the rendering assigns
  field :addresses, expanded: &MyApp.Inventory.addresses_expanded?/1
  ```

**For select fields with fixed options:**

- `select` - Map containing:
  - `opts` - Keyword list of `{label, value}` pairs defining available options
  - `multiple` - Boolean indicating if multiple selection is allowed (default: `false`)

**For microsecond precision time fields (`:time_usec`, `:naive_datetime_usec`, `:utc_datetime_usec`):**

- `step` - Set to `1` to enable microsecond precision in HTML datetime inputs

**For file-upload fields:**

Set `data: %{upload: %{allow: [...], consume: &fun/1}}` to turn any field into a managed
LiveView upload field:

```elixir
auix_resource_metadata :template, context: MyApp.Templates, schema: MyApp.Template do
  field :uploaded_blob_ref,
    data: %{
      upload: %{
        allow:   [accept: ~w(.xlsx), max_entries: 1, max_file_size: 5_000_000],
        consume: &MyApp.Templates.store_xlsx/1
      }
    }
end
```

- `:allow` — keyword list forwarded verbatim to `Phoenix.LiveView.allow_upload/3`.
  Supports `:accept`, `:max_entries`, `:max_file_size`, `:auto_upload?`, and any other
  option that `allow_upload/3` accepts.
- `:consume` — arity-1 callback receiving `[binary()]` (the read bytes of each selected file).
  Return values:
  - `{:ok, value}` — `value` is written onto the entity params under the field key before save.
  - `:no_change` — the field is left untouched; the helper also short-circuits to `:no_change`
    when no file is selected, so the callback need not handle an empty list.
  - `{:error, reason}` — save aborts and `reason` is displayed as an error flash.
- `:download` — **optional** producer callback invoked when the user clicks the Download button
  on show and edit views. Its presence is the opt-in master switch: without this key, no Download
  button is rendered. Accepts arity 1, 2, or 3:
  - Arity 1: `download.(value)` — field value only.
  - Arity 2: `download.(socket, value)` — socket available for actor/assign access.
  - Arity 3: `download.(socket, value, key)` — one callback handles multiple upload fields.
  Return values:
  - `{:ok, %{name: filename, content: binary}}` — triggers a client-side file download.
  - `:no_download` — does nothing (button click is a no-op).
  - `{:error, reason}` — displays `reason` as an error flash.
- `:downloadable?` — **optional** gate callback evaluated when the component mounts or updates.
  Controls whether the file downloads, and whether the Download button is visible; the download
  event serves only a field the layout renders, not one it marks `omitted`, and that this gate
  allows. Only evaluated when
  `:download` is also set.
  Accepts arity 1, 2, or 3 (same dispatch as `:download`). Must return a boolean. When omitted,
  the button is shown whenever `:download` is present and the current field value is non-nil.

Aurora UIX handles the full lifecycle automatically: `allow_upload` registration (guarded
against double registration on re-renders), `live_file_input` rendering with per-entry
progress, cancel buttons, upload/entry-level error display, and client-side download dispatch
via the `phx:auix_download` event (requires `hooks.js` — see the Getting Started guide).

**For other field types:**

- Empty map `%{}` when no special configuration is needed

## Custom Field Types and Rendering

You can specify custom HTML types and provide custom renderers for specialized field display:

```elixir
auix_resource_metadata :product, schema: MyApp.Product do
  field :status, html_type: :select, options: ["active", "inactive", "archived"]
  field :avatar, html_type: :image, renderer: &MyAppWeb.Helpers.render_avatar/1
end
```

The `html_type` option overrides the automatic HTML type inference. The `renderer` option allows providing a custom function or component for rendering the field.

### Per-layout renderers

`renderer` applies to the **form (edit)** and **show** layouts. To render a field differently
depending on the layout, use the per-layout renderer options — each is a 1-arity function (or
component) that receives the render assigns and returns a `Phoenix.LiveView.Rendered.t()`:

```elixir
auix_resource_metadata :product, schema: MyApp.Product do
  field :status,
    index_renderer: &MyAppWeb.Helpers.status_badge/1,
    edit_renderer: &MyAppWeb.Helpers.status_select/1,
    show_renderer: &MyAppWeb.Helpers.status_label/1
end
```

Precedence:

- **index** layout — uses `index_renderer` if set, otherwise the default rendering. The index
  layout never falls back to `renderer`.
- **form (edit)** layout — uses `edit_renderer` if set, otherwise `renderer`, otherwise the
  default rendering.
- **show** layout — uses `show_renderer` if set, otherwise `renderer`, otherwise the default
  rendering.

The render assigns available to a renderer include `@field` (the `Aurora.Uix.Field` struct) and
`@auix` (the render context, e.g. `@auix.entity` in show/index and `@auix.form` in the form
layout); index renderers also receive the row `@entity`.

A renderer set here applies wherever its layout renders the field. To override rendering for a
single layout at the layout-definition site instead, use
[field-level options in the layout DSL](layouts.md#field-level-options). For the full catalog of
rendering customization points, see
[Customizing & Extending Aurora UIX](../customization/customization.md#3-custom-field-rendering).

## Associations

Aurora UIX supports four types of associations: **many_to_one** (`belongs_to`),  **one_to_many** (`has_many`), **embeds_one** and **embeds_many**. You can configure their behavior in the resource metadata.

### Automatic Association Detection

Association detection behavior depends on the backend implementation. The mapping described below corresponds to the current implemented backends (Context-based and Ash Framework).

Associations are automatically detected from your schema and converted to association fields:

- `belongs_to` → `many_to_one_association` type
- `has_many` → `one_to_many_association` type
- `embeds_one` → `embeds_one` type
- `embeds_many` → `embeds_many` type

Custom backend implementations may provide different association detection mechanisms while maintaining compatibility with Aurora UIX's rendering system.

### Many-to-One (belongs_to)

By default, if a field represents a many-to-one association, if the foreign key field is used with `:select` html_type, association is rendered as a dropdown. You can customize this behavior.

The `option_label` option controls what is shown as the label for each option in the dropdown. It supports three patterns:

**Usage:**

- **As an atom (field name)** - Use a single field from the related entity:
  ```elixir
  field :category_id, html_type: :select, option_label: :name
  ```
  This will use the `:name` field of the related entity as the label in the dropdown.:what

- **As a function (arity 1)** - Use a custom function to generate labels:
  ```elixir
  field :category_id, html_type: :select, option_label: &MyApp.Category.label/1
  ```
  The function receives the entity instance and should return a string label.

- **As a function (arity 2)** - Use a function that receives both assigns and the entity:
  ```elixir
  # In your Category module:
  def label(assigns, category) do
    "#{assigns.prefix}_#{category.code} - #{category.name}"
  end
  ```
  ```elixir
  field :category_id, html_type: :select, option_label: &MyApp.Category.label/2
  ```

### Query Options for Many-to-One

When `option_label` is set to a field reference (atom), you can also specify query options:

- `:order_by` - Controls the ordering of options in the dropdown
- `:where` - Filters the options to display

**Examples:**

```elixir
# Renders a selector displaying names ordered ascending
auix_resource_metadata :product, schema: MyApp.Product do
  field :category_id, html_type: :select, option_label: :name, order_by: :name
end
```

```elixir
# Renders a selector with filtered options ordered descending by reference
auix_resource_metadata :product, context: Inventory, schema: Product do
  field :category_id, option_label: :name, 
    order_by: [desc: :reference], 
    where: [{:name, :between, "A", "Z"}]
end
```

### One-to-Many (has_many)

Fields representing a **one-to-many** (`has_many`) association are rendered as a list with customizable actions for adding, editing, and deleting items. You can sort and filter the list.

**Available options:**

- `:order_by` - Changes the order of how elements are initially rendered. Follows Ecto's order_by syntax.
- `:where` - Defines filtering. Follows Ecto's where syntax.

**Example:**

```elixir
auix_resource_metadata :product, schema: MyApp.Product do
  field :product_transactions, 
    order_by: [desc: :quantity], 
    where: {:quantity, :between, 8, 16}
end
```

A row is deleted only when the list would show it: it belongs to the parent being edited and
matches the `where`.

## Related guides

- [Customizing & Extending Aurora UIX](../customization/customization.md) — the central customization hub, including a [field options reference table](../customization/customization.md#6-field--resource-options-reference)
- [Layout System](layouts.md) — arrange the configured fields in index, form, and show views
- [Ash Integration](ash_integration.md) — Ash-specific metadata options and action resolution
- [Advanced Usage](../advanced/advanced_usage.md) — separating metadata from UI modules




