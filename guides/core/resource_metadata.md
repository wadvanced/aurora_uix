# Resource Metadata

A **resource** describes how the fields and associations of one schema may be rendered in the generated UI: their labels, input types, constraints, option lists and renderers, and where the data comes from (a context module or an Ash resource). Your schema keeps the data structure and its validation rules; the resource adds what the UI needs to know. Which of those fields each view shows, and where, is the work of the [layouts](layouts.md).

You declare a resource with the `auix_resource_metadata` macro. Aurora UIX reads the schema at compile time, applies what you declared on top of what it found, and builds an `Aurora.Uix.Resource` for the generated views. Two backends are supported: Ecto schemas with [`aurora_ctx`](https://hexdocs.pm/aurora_ctx) contexts, and Ash resources. This guide has three parts:

1. **The common part**: key concepts, how the metadata is built, the macro, the field properties and the associations. All of it applies to both backends.
2. **[Context-Based Resources (Ecto)](#context-based-resources-ecto)**: the options, the context functions and the saving that are specific to Ecto.
3. **[Ash Resources](#ash-resources)**: the options, the actions and the saving that are specific to Ash.

A data layer of another kind plugs in through [Custom Backends](../advanced/custom_backends.md#defining-custom-backends).

## Key Concepts

### Resources

A **Resource** is the central configuration object. It lays out how the fields and associations of a schema may be rendered in the UI, mapping each of them to field metadata that drives its rendering and interaction. It does not decide which of them a view shows or where: a [layout](layouts.md) does.

### Fields and Associations

Fields and associations are the central elements driving UI rendering:

- **Fields** - Individual attributes mapped to HTML input elements (text, number, checkbox, etc.)
- **Associations** - Schema relationships that create complex UI interactions:
  - **Many-to-One** (`belongs_to`) - Rendered as select dropdowns with options
  - **One-to-Many** (`has_many`) - Rendered as nested lists with add/edit/delete actions
  - **Embeds** (`embeds_one`, `embeds_many`) - Nested schema structures rendered inline

### Configuration via Macro

The `auix_resource_metadata` macro provides a declarative interface for configuring both fields and associations with UI-specific properties. It processes the schema at compile-time, generating a `Aurora.Uix.Resource` struct with complete metadata.

## How Resource Metadata Is Built

The metadata is built at compile time, so the generated views carry no runtime cost for it. These steps are the same for both backends:

1. **Backend Detection** - Determines the resource type from the schema module: `:ash` for an Ash resource, `:ctx` for an Ecto schema. Either option names the schema (`:schema` or `:ash_resource`). The `:type` option overrides the detection
2. **Schema Parsing** - The backend parser inspects the schema's fields, types and associations and creates an `Aurora.Uix.Field` struct for each, with defaults based on its type (see [Context-Based Resources](#how-an-ecto-schema-is-parsed) and [Ash Resources](#how-an-ash-resource-is-parsed))
3. **Configuration Application** - Applies the customizations declared in the resource metadata block to the fields
4. **Field Ordering** - Keeps the order the schema declares, with associations after the other fields. The order of the `field` entries does not change it; a `field` entry for a key the schema lacks is appended at the end. Use a [layout](layouts.md) to choose what each view shows and in which order
5. **Finalization** - Converts field lists to maps for efficient runtime access and generates a `fields_order` list

The backend decides how CRUD operations are resolved: the context backend looks for functions such as `list_products/1`, `get_product/2` and `create_product/1` in the context module, and the Ash backend resolves actions such as `:read`, `:create`, `:update` and `:destroy` from the Ash resource.

## Defining Resource Metadata

Use `auix_resource_metadata` in your module. It accepts:
- `name` - A unique identifier for the resource (atom)
- options - Configuration options for the resource backend, either as a keyword list
  (`auix_resource_metadata :product, schema: Product, context: Inventory`) or, when fields
  are configured, as calls inside the `do` block (`schema Product`)
- `do` block - Field configuration using `field` or `fields`

Options are validated at compile time: an unknown or mistyped option fails compilation
with the line that declares it. The options that name the schema and its CRUD functions depend on the backend; see [Context-Based Resources (Ecto)](#context-based-resources-ecto) and [Ash Resources](#ash-resources). The following apply to both.

### Index Query Options

A resource can shape the query behind its index list. An `index_columns` layout can set the same
options for one layout, and the layout's value replaces the resource's.

- `:order_by` - Initial order of the entries, in `Ecto.Query.order_by/3` form.
- `:where` - Filter of the entries. Conditions submitted from the filter bar are added to it.
- `:preload` (list()) - Associations the index list loads besides the ones its layout renders, for
  an `option_label` function, a custom renderer or a hook that reads them. Entries are association
  names or nested keyword lists, such as `[:category, posts: :author]`. It works on both backends.

The `where` also bounds what the generated views reach. A record it leaves out does not open by URL:
its show, edit and show-edit routes redirect to the index with "Item not found". It is not deleted
either, from its row or through the selection. The record is read by the get function with the
`where` added, so the get function stays the authority for reading one record: a list function or
list action that filters more does not stop a record from opening, and a record that a show handler
moves out of the list keeps its view open. A `get_function` you write passes the `:where` option to
its query. The filter bar and the pagination play no part, since they only narrow what the user
chose to see. What a save writes is still the host's to check, in its changeset or Ash action, and
on Ash resources the actions' policies apply as well.

```elixir
auix_resource_metadata :product do
  context Inventory
  schema Product
  order_by :reference
  preload [:product_location]
end
```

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
[Layout System → Dynamic Titles and Subtitles](layouts.md#dynamic-titles-and-subtitles) for that.

### Generated Resource Structure

The macro generates a `Aurora.Uix.Resource` struct containing:

- `name` - The resource identifier (`:product`)
- `schema` - The Ecto schema or Ash resource module
- `context` - Context module
- `type` - Backend type (`:ctx` for Context, `:ash` for Ash)
- `order_by`, `where`, `preload` - As declared (see [Index Query Options](#index-query-options))
- `renderers` - The resource-level `:renderers` option: an `html_type => renderer` table applied to
  every field of the resource. Per-field renderers (`renderer`, `index_renderer`, `edit_renderer`,
  `show_renderer`) stay on each `Aurora.Uix.Field`
- `display_name`, `title` - The `:name` and `:title` options
- `backend_opts` - Options owned by the backend, such as `:ash_actor_assign` or the CRUD
  action and function overrides
- `field_overrides` - The `field` entries as partial `Aurora.Uix.Field` structs: unset options
  are `nil` and `resolved?` is `false`
- `fields` - A map of field configurations by key, each with `resolved?: true`
- `fields_order` - List of field keys in display order
- `resolved?` - `true` once the schema is parsed and the defaults are filled

**Example output**, abridged:

```elixir
%{
  product: %Aurora.Uix.Resource{
    name: :product,
    schema: MyApp.Inventory.Product,
    context: MyApp.Inventory,
    type: :ctx,
    order_by: nil,
    renderers: %{},
    backend_opts: [],
    fields: %{
      name: %Aurora.Uix.Field{key: :name, type: :string, html_type: :text},
      product_location_id: %Aurora.Uix.Field{
        key: :product_location_id,
        type: :binary_id,
        html_type: :select,
        option_label: nil,
        data: %{resource: :product_location}
      }
    },
    fields_order: [:id, :name, :product_location_id]
  }
}
```

## Field Properties

Each field in the resource metadata is a `Aurora.Uix.Field` struct with the following properties:

### Field Metadata

- `key` - Schema's unique identifier for the field (atom)
- `name` - The field key as a binary string
- `type` - Ecto schema type (e.g., `:string`, `:integer`, `:decimal`, `:boolean`, `:utc_datetime`, 
    `:one_to_many_association`, `:many_to_one_association`, `:one_to_one_association`,
    `:many_to_many_association`, `:embeds_one`, `:embeds_many`)
- `html_type` - The HTML type inferred from Ecto type. Common values: `:text`, `textarea`, `:number`,
    `:checkbox`, `:select`, `:datetime-local`, `:time` 
    
- `resource` - Name of the resource that owns the field. The `resource:` field option does not change it: it sets `data.resource` (see [Field Data](#field-data))

### Display and Interaction

- `label` - Display label for the field (auto-generated from field name if not specified)
- `placeholder` - Placeholder text for input fields
- `html_id` - A unique HTML id for the field (auto-generated)
- `renderer` - Optional custom rendering function or component, applied to the **form (edit)** and **show** layouts unless a more specific per-layout renderer is set
- `index_renderer` - Optional custom rendering function or component, applied only to the **index** layout (does not fall back to `renderer`)
- `edit_renderer` - Optional custom rendering function or component, applied only to the **form (edit)** layout (falls back to `renderer` when not set)
- `show_renderer` - Optional custom rendering function or component, applied only to the **show** layout (falls back to `renderer` when not set)
- `renderer_opts` - Keyword list of settings the field's renderer reads, such as `[max: 10]` for the [predefined renderers](../customization/predefined_renderers.md) `:rating` and `:progress_bar`. Your own renderer reads it as `@field.renderer_opts`

### Validation and Constraints

- `length` - Maximum allowed length of input (typically 255 for strings)
- `precision` - Total number of digits for numeric fields (`:decimal`, `:float`)
- `scale` - Number of digits to the right of decimal separator for numeric fields
- `required` - If true, the field should not be empty
- `filterable?` - If true, the field can participate in filtering UI interfaces. The index filter applies only
  these fields, each with the conditions its filter bar lists; a filter the client sends for another field or
  condition is ignored. The filter compares the stored value, not the rendered one, so set it to `false` on a
  column whose renderer masks or shortens its value, or the full value can be searched
- `generated?` - If true, the value is not stored with the entity (an Ash calculation or aggregate) and is loaded with it
  wherever a layout renders the field. The Ash parser detects the calculations and aggregates of a resource; declare it for
  any other field that needs the same load. `data: %{generated: true}` is no longer accepted
- `sortable?` - If true, the index column header offers sorting. The parser sets it from the column type; fields no parser produced default to `false`

### Presentation State

- `hidden` - If true, the field is included but not visible
- `readonly` - If true, the field should not accept changes (rendered but not editable)
- `disabled` - If true, the field does not participate in form interaction (appears disabled)
- `omitted` - If true, the field is completely excluded from the UI (as if it doesn't exist)

A save keeps only the fields the form layout places that are neither `readonly`, `disabled` nor
`omitted`, and that the handler does not hide with `:fields_to_reject`; a value the client sends for
any other field is dropped before your changeset or action sees it. Keys that start with `_` are
kept: name a control of your own under the form that way, such as a submit button
`product[_send_now]`. A key that names no field the form offers is dropped with no error on the
page, and the save logs a warning that names it.

A renderer of your own writes a field in its own shape, and the save takes what it sends, when it
is declared for the form: with `edit_renderer:`, with `renderer:` on the field in the form layout
itself, or in the form layout's `renderers:` table. A `renderer:` of the resource metadata, which
the layouts share, and an entry of another `renderers:` table, do so for a field of
one input only. An association, an embed and a list the default renderer only shows keep the rules
of the default renderer under such a renderer, because it may leave the form to the default one:
declare `edit_renderer:` for a renderer that writes their inputs in the form. The renderers of the
library's catalog, such as `:badge` or `:toggle_switch`, take the single value their input submits.

Inside an embed or a one-to-one form the rule applies with that form's own
layout: an `embeds_one` or one-to-one form takes its `readonly` values from the record it edits,
and one that offers nothing for editing writes nothing to a record without it. An
`embeds_many` entry of a schema without a primary key keeps the read-only values it submits, because
the backend rebuilds each such entry from the form. A list the default renderer shows read-only,
such as an array of values, is not saved unless a renderer declared for the form renders an input
for it.

`omitted` and `hidden` shape the forms, the show views and the default index. A field you name in
`index_columns` is a column of that index whatever they say.

### Selector, Embed and Upload Options

These field options have their own keys on `Aurora.Uix.Field`:

- `option_label` - For many-to-one and many-to-many selectors: the field name (atom) shown for each
  option, or a function of arity 1 (`entity`) or 2 (`assigns`, `entity`) returning the label
- `query_opts` - Keyword list with `:order_by` and `:where`, applied when listing the options of a
  many-to-one or many-to-many selector, or the rows of a one-to-many list (see
  [One-to-Many](#one-to-many-has_many))
- `resource` - (embedded fields and associations) The name of the resource that renders the
  related entries, kept in `data.resource`. On an association it also preloads the association
  fields that the layouts of the named resource render (see
  [Preloading Associations](liveview.md#preloading-associations)). See
  [Embedded Resources](#embedded-resources) and
  [Two resources on one schema](organizing_modules.md#two-resources-on-one-schema)
- `upload` - An `Aurora.Uix.Field.Upload` with the upload options described under
  "For file-upload fields" below
- `expanded` - (`:embeds_many` only) Controls whether the embedded collection renders expanded or
  collapsed on initial load, in both show and edit modes. Defaults to `false` (collapsed). Accepts a
  boolean or a captured function of arity 1 (`&MyApp.fun/1`, not an inline `fn` — field options are
  escaped at compile time) that receives the rendering assigns and returns a boolean. The runtime
  collapse/expand toggle stays available regardless. Configure it with the `:expanded` field option
  of the resource metadata, or on the field in an `edit_layout` or `show_layout`, which takes
  precedence in that view:

  ```elixir
  # Always expanded
  field :addresses, expanded: true

  # Expanded conditionally, based on the rendering assigns
  field :addresses, expanded: &MyApp.Inventory.addresses_expanded?/1
  ```

### Field Data

The `data` property is a versatile map that holds configuration specific to the field's purpose and type. The backend parser fills it; the only key a host may set is `select`, to override the choices of a select field. Its structure varies depending on the field's functionality:

**For many-to-one associations (`:many_to_one_association`):**

- `resource` - The resource name of the related entity: the one `resource:` names, else the latest resource declared for the related schema
- `owner_key` - The foreign key field on this schema
- `related` - The related schema module
- `related_key` - The primary key of the related entity

**For one-to-many associations (`:one_to_many_association`):**

- `resource` - The resource name of the related entities: the one `resource:` names, else the latest resource declared for the related schema (`nil` when there is none)
- `owner_key` - The primary key on this schema
- `related` - The related schema module
- `related_key` - The foreign key field on the related schema

**For embedded schemas (`:embeds_one`, `:embeds_many`):**

- `owner` - The owner schema module
- `resource` - The name of the resource that renders the embedded record: the one `resource:` names, else `<parent>__<field>`
- `related` - The embedded schema module

**For select fields with fixed options:**

- `select` - Map containing:
  - `opts` - Keyword list of `{label, value}` pairs defining available options
  - `multiple` - Boolean indicating if multiple selection is allowed (default: `false`)

**For microsecond precision time fields (`:time_usec`, `:naive_datetime_usec`, `:utc_datetime_usec`):**

- `step` - Set to `1` to enable microsecond precision in HTML datetime inputs

**For other field types:**

- Empty map `%{}` when no special configuration is needed

### File Uploads

Add an `upload` block to a field to turn it into a managed LiveView upload field. The
options are stored in the field's `upload` key:

```elixir
auix_resource_metadata :template do
  context MyApp.Templates
  schema MyApp.Template

  field :uploaded_blob_ref do
    upload allow: [accept: ~w(.xlsx), max_entries: 1, max_file_size: 5_000_000],
           consume: &MyApp.Templates.store_xlsx/1
  end
end
```

- `:allow` — keyword list forwarded verbatim to `Phoenix.LiveView.allow_upload/3`.
  Supports `:accept`, `:max_entries`, `:max_file_size`, `:auto_upload?`, and any other
  option that `allow_upload/3` accepts.
- `:consume` — callback receiving `[binary()]` (the read bytes of each selected file). It accepts
  arity 1 (`binaries`), 2 (`socket, binaries`) or 3 (`socket, binaries, key`).
  Return values:
  - `{:ok, value}` — `value` is written onto the entity params under the field key before save.
  - `:no_change` — the field is left untouched; the helper also short-circuits to `:no_change`
    when no file is selected, so the callback need not handle an empty list.
  - `{:error, reason}` — save aborts and `reason` is displayed as an error flash.
- `:download` — **optional** producer callback invoked when the user clicks the Download button
  on show and edit views. It produces the file; the button shows through `:downloadable?`. Accepts
  arity 1, 2, or 3:
  - Arity 1: `download.(value)` — field value only.
  - Arity 2: `download.(socket, value)` — socket available for actor/assign access.
  - Arity 3: `download.(socket, value, key)` — one callback handles multiple upload fields.
  Return values:
  - `{:ok, %{name: filename, content: binary}}` — triggers a client-side file download.
  - `:no_download` — does nothing (button click is a no-op).
  - `{:error, reason}` — displays `reason` as an error flash.
- `:downloadable?` — a boolean, or a callback evaluated when the component mounts or updates, that
  controls whether the file downloads, and whether the Download button is visible. The download
  event serves only a field the layout renders, not one it marks `omitted`, and that
  `:downloadable?` allows, whoever sends it. It is only read when `:download` is also set:
  without `:download` no button is rendered and the callback is not invoked. A callback accepts arity 1, 2, or 3 (same dispatch as `:download`) and must return a boolean.
  **When omitted, the button is hidden**: set `downloadable?: true` to show it always, or use a
  callback such as one that checks the value is not `nil`.
- `:file_info` — **optional** callback describing the stored file, evaluated when the component
  mounts or updates and only when the field holds a value. It accepts arity 1, 2, or 3 (same
  dispatch as `:download`) and returns a map with any of `:name` (binary), `:size` (bytes) and
  `:content_type` (binary), or `nil`:

  ```elixir
  field :uploaded_blob_ref do
    upload allow: [accept: ~w(.xlsx), max_entries: 1],
           consume: &MyApp.Templates.store_xlsx/1,
           download: &MyApp.Templates.fetch_xlsx/1,
           downloadable?: true,
           file_info: &MyApp.Templates.xlsx_info/1
  end
  ```

  ```elixir
  defmodule MyApp.Templates do
    def xlsx_info(ref),
      do: %{name: "#{ref}.xlsx", size: blob_size(ref), content_type: "application/xlsx"}

    # store_xlsx/1, fetch_xlsx/1 and blob_size/1 are your storage functions.
  end
  ```

A stored file is shown as a card: a file icon, the name from `:file_info` (or the field label when
there is none), its type and size when given, a download button when the field is downloadable and,
in the form, a replace button that opens the file picker. A field without a value shows "No file"
on the show page and a "Choose file" button with the accepted types in the form. Selected files are
listed as cards with their progress and a cancel button. The field container carries
`data-upload-field` with the field key, and the card is styled by the theme's `auix-upload-*` rules
(see the [class reference](../customization/styling.md#class-reference)).

<img src="./images/features/uploads_form-desktop.png" width="600" alt="Edit form with a stored upload shown as a file card with download and replace buttons, and an empty upload field with a Choose file button">

Aurora UIX handles the full lifecycle automatically: `allow_upload` registration (guarded
against double registration on re-renders), `live_file_input` rendering (visually hidden, opened by
the "Choose file" and replace buttons) with per-entry progress, cancel buttons, upload/entry-level
error display, and client-side download dispatch via the `phx:auix_download` event (requires `hooks.js` — see the Getting Started guide).

## Custom Field Types and Rendering

You can specify custom HTML types and provide custom renderers for specialized field display:

```elixir
auix_resource_metadata :product do
  context MyApp.Inventory
  schema MyApp.Inventory.Product
  field :status, html_type: :select,
    data: %{select: %{opts: [Active: "active", Inactive: "inactive", Archived: "archived"]}}
  field :avatar, html_type: :image, renderer: &MyAppWeb.Helpers.render_avatar/1
end
```

The `html_type` option overrides the automatic HTML type inference. The `renderer` option allows providing a custom function or component for rendering the field.

To render a field differently in the index, form and show views, to pick a built-in renderer or to write
one, see [Predefined Renderers](../customization/predefined_renderers.md).

A renderer of the form or the show view can send an event to the component with `phx-target={@auix._myself}`; see
[Targeting the Component](handlers.md#targeting-the-component).

## Associations

Aurora UIX handles **many_to_one** (`belongs_to`), **one_to_many** (`has_many`), **one_to_one** (`has_one`) and **many_to_many** associations, and **embeds_one** and **embeds_many** fields. You can configure their behavior in the resource metadata.

### Automatic Association Detection

Association detection behavior depends on the backend implementation. The mapping described below corresponds to the current implemented backends (Context-based and Ash Framework).

Associations are automatically detected from your schema and converted to association fields:

- `belongs_to` → `many_to_one_association` type
- `has_many` → `one_to_many_association` type
- `has_one` → `one_to_one_association` type
- `many_to_many` → `many_to_many_association` type
- `embeds_one` → `embeds_one` type
- `embeds_many` → `embeds_many` type

Custom backend implementations may provide different association detection mechanisms while maintaining compatibility with Aurora UIX's rendering system.

An association shows the related records through their own resource, so declare one for each related
schema. Without it, a one-to-one or many-to-many field renders nothing. A layout places the field by
its name, like any other.

The library renders the inputs and sends their values to your create and update functions. Saving
them is the work of your changeset or Ash action, as each section below shows.

### Many-to-One (belongs_to)

When the module declares a resource for the related schema, the foreign key field of a `belongs_to`
association renders as a dropdown. Without `option_label`, each option shows the related primary
key.

The `option_label` option controls the label of each option. Set it on the foreign key field. It
supports three patterns:

- **As an atom (field name)** - Shows a single field of the related entity:
  ```elixir
  field :category_id, option_label: :name
  ```

- **As a function (arity 1)** - Receives the related entity and returns the label:
  ```elixir
  field :category_id, option_label: &MyApp.Category.label/1
  ```

- **As a function (arity 2)** - Receives the rendering assigns and the entity:
  ```elixir
  # In your Category module:
  def label(%{auix: %{layout_type: :index}}, category), do: category.code
  def label(_assigns, category), do: "#{category.code} - #{category.name}"
  ```
  ```elixir
  field :category_id, option_label: &MyApp.Category.label/2
  ```

### Query Options for Many-to-One

`query_opts` shapes the query behind the dropdown, with or without `option_label`:

- `:order_by` - Controls the ordering of options in the dropdown
- `:where` - Filters the options to display

**Examples:**

```elixir
# Renders a selector displaying names ordered ascending
auix_resource_metadata :product do
  context MyApp.Inventory
  schema MyApp.Inventory.Product
  field :category_id, option_label: :name, query_opts: [order_by: :name]
end
```

```elixir
# Renders a selector with filtered options ordered descending by reference
auix_resource_metadata :product do
  context MyApp.Inventory
  schema MyApp.Inventory.Product
  field :category_id, option_label: :name,
    query_opts: [order_by: [desc: :reference], where: [{:name, :between, "A", "Z"}]]
end
```

### One-to-Many (has_many)

A **one-to-many** (`has_many`) field renders as a list with actions for adding, editing and
deleting items. The list has no filters or sortable headers of its own.

To order or filter its rows, set `query_opts` on the field in the resource metadata, or these
options on the field in the layout:

- `:order_by` - Order of the rows, in Ecto's `order_by` syntax
- `:where` - Filter of the rows, in the syntax described under
  [QueryBuilder for Advanced Filtering](layouts.md#querybuilder-for-advanced-filtering)

```elixir
auix_resource_metadata :product do
  context Inventory
  schema Product
  field :product_transactions, query_opts: [order_by: [asc: :inserted_at], where: [{:quantity, :gt, 0}]]
end

auix_create_ui do
  edit_layout :product do
    stacked do
      field :reference
      field :product_transactions, order_by: [desc: :quantity]
    end
  end
end
```

An option set in the layout takes precedence over the same option in `query_opts`; the other one
still applies. Above, the rows keep the `where` of the metadata and follow the `order_by` of the
layout.

The options of a select, the candidates of a many-to-many and the rows of a one-to-many list are
read with the field's own `query_opts` and with the `where` the related resource's own views list
with: its index layout's, or else the resource's. A select or a many-to-many also lists the records
the field already holds, whatever that `where` says, so a form never loses the value it opened
with. That `where` bounds what a form lists, not what it saves: your changeset or action refuses an
id it must not take.

A row is deleted only when the list would show it: it belongs to the parent being edited and
matches the `where`.

### One-to-One (has_one)

A **one-to-one** field shows the form of the related record inside the parent form, with the inputs
of the related resource's `:form` layout, and saves both together. The inputs are there even when
there is no related record yet. The show page displays the record with its `:show` layout, or
"Field is empty". The foreign key that points back to the parent is left out.

<img src="./images/features/associations_form-desktop.png" width="600" alt="Edit form of a product with the inputs of its barcode in a framed block and its suppliers as checkboxes">

```elixir
auix_resource_metadata :product, context: MyApp.Inventory, schema: MyApp.Inventory.Product
auix_resource_metadata :barcode, context: MyApp.Inventory, schema: MyApp.Inventory.ProductBarcode

auix_create_ui do
  edit_layout :product do
    stacked([:name, :product_barcode])
  end

  edit_layout :barcode do
    stacked([:code, :registered_at])
  end
end
```

A form whose nested inputs are all blank still sends them. Whether that skips the related record or
is an error is decided by your changeset or action.

### Many-to-Many

A **many-to-many** field lists every record of the related resource with a checkbox; the checked
ones are the members. A checkbox beside the label checks or clears all of them. The show page lists
the members only.

- `option_label` sets the label of each option, as for [many-to-one](#many-to-one-belongs_to).
  Without it, the label is the first of `:name`, `:title`, `:label`, `:reference`, `:code`,
  `:description` or `:slug` among the index columns of the related resource, else its first column
  outside the primary key.
- `query_opts` orders and filters the options.
- The field's [actions](../customization/custom_actions.md#many-to-many-layout-actions) can be changed.

```elixir
auix_resource_metadata :supplier, context: MyApp.Inventory, schema: MyApp.Inventory.Supplier

auix_resource_metadata :product do
  context MyApp.Inventory
  schema MyApp.Inventory.Product
  field :suppliers, option_label: :name, query_opts: [order_by: :name]
end
```

The field sends the list of the checked primary keys, always with one blank entry, so that clearing
every checkbox still sends the field. Your code must drop the blank.

### Embeds (embeds_one, embeds_many)

An **embeds_one** field shows the inputs of the embedded record in a framed block. An
**embeds_many** field is a collapsible list: each entry has its inputs and a remove button, and
**Add new entry** opens a dialog for another one. Added and removed entries are saved with the parent
form. The list starts collapsed unless the field sets
[`expanded`](#selector-embed-and-upload-options).

<img src="./images/features/embeds_form-desktop.png" width="600" alt="Edit form of a post with an embedded comment in a framed block and an expanded list of embedded tags">

Field options of the embedded records come from their own resource; see
[Embedded Resources](#embedded-resources).

## Embedded Resources

An embedded field (`embeds_one`, `embeds_many`, an Ash attribute whose type is an embedded
resource) is rendered with a resource that describes the embedded schema. The library creates one
for every embedded field of a resource the module declares, named `<parent>__<field>`:

- Parent resource: `:post`
- Resource created for its `comment` field: `:post__comment`

To set field options for the embedded record, declare a resource on the embedded schema and name
it in the parent with `resource:`:

```elixir
auix_resource_metadata :employer do
  ash_resource Employer
  field :legal_rep, resource: :legal_contact
  field :hr_manager, resource: :hr_contact
end

auix_resource_metadata :legal_contact do
  ash_resource Contact
  field :phone, required: true
end

auix_resource_metadata :hr_contact, ash_resource: Contact
```

Without `resource:` an embedded field uses the resource named `<parent>__<field>`: the one the
module declares under that name, else the one the library creates.

The library creates no resource for an embed inside an embed whose resource it created. Declare
that resource under the name `<parent>__<field>__<nested field>`, on the nested schema. The inline
schema of an Ecto embed nested in another inline embed is a module inside the outer one's, such as
`Post.Comment.Like`:

```elixir
auix_resource_metadata :post__comment__likes, schema: Post.Comment.Like
```

The backend decides whether a schema is embedded-only: an Ash resource with
`data_layer: :embedded`, and an Ecto schema without a table (`embedded_schema`, and the inline
schema of `embeds_one` and `embeds_many`). A resource on such a schema generates no modules,
whatever its name, and on the Ecto backend it needs no `context:`.

An Ecto schema with a table can also be embedded. A resource declared on it is a standalone
resource: it needs `context:` with its CRUD functions and generates its modules. Remove the
declaration to use the resource the library creates.

`resource:` is checked when the module compiles: the name must be a resource of the module,
declared or imported; that resource must describe the schema the field relates to; and the field
must be an embedded field or an association.

## Context-Based Resources (Ecto)

A context-based resource describes an Ecto schema and reads and writes it through the functions of a Phoenix context. Declare it with:

- `:schema` (module()) - Required. Your Ecto schema module
- `:context` (module()) - Context module with CRUD functions. Required unless the schema has no table (see [Embedded Resources](#embedded-resources))

### Example

Given this schema:

```elixir
defmodule MyApp.Inventory.Product do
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
end
```

the resource metadata is:

```elixir
defmodule MyAppWeb.ProductViews do
  use Aurora.Uix

  alias MyApp.Inventory
  alias MyApp.Inventory.Product

  auix_resource_metadata :product do
    context Inventory
    schema Product
    field :name, placeholder: "Product name", length: 40, required: true
    field :description, length: 255
    field :list_price, precision: 12, scale: 2, readonly: true
  end
end
```

### How an Ecto Schema Is Parsed

1. **Schema Parsing** - Inspects schema fields, types, and associations at compile-time using Ecto's reflection API (`__schema__/1`, `__changeset__/0`)
2. **Field Initialization** - Creates `Aurora.Uix.Field` structs with default values based on Ecto types (`:string` → `:text`, `:boolean` → `:checkbox`, etc.)
3. **Association Processing** - Detects and configures:
   - `belongs_to` → Many-to-one associations (rendered as select dropdowns)
   - `has_many` → One-to-many associations (rendered as nested lists)
   - `has_one` → One-to-one associations
   - `many_to_many` → Many-to-many associations (rendered as a list of checkboxes)
   - `embeds_one`/`embeds_many` → Embedded schemas (rendered inline)
4. **Context Function Discovery** - Infers the CRUD function names from the context module, such as
   `list_products_paginated/1` and `get_product/2` (see [Context Functions](#context-functions))

<a id="context-functions"></a>

### Context Functions

The library looks in the context for one function per operation. The names come from the schema:
`<source>` is its table name (`products`) and `<module>` is the last part of the module name,
underscored (`product`). The first name found with the right arity is used, and compilation fails
when there is none. Contexts generated with
[Aurora.Ctx](https://hexdocs.pm/aurora_ctx) have these functions.

| Option | Names looked for | Called with | Returns |
|---|---|---|---|
| `:list_function` | `list_<source>/1`, `list_<module>/1` | Query options | The entries, for selectors and for ordered or filtered one-to-many lists |
| `:list_function_paginated` | `list_<source>_paginated/1`, `list_<module>_paginated/1` | Query options with `:paginate` | An `%Aurora.Ctx.Pagination{}` for the index, as `Aurora.Ctx.Core.list_paginated/3` builds |
| `:get_function` | `get_<module>/2`, `get_<module>!/2` | Id, options with `:preload` and, from an index with a `where`, `:where` | The record, or `nil` when the `where` leaves it out |
| `:new_function` | `new_<module>/2` | Attributes, options with `:preload` | A new struct |
| `:change_function` | `change_<module>/2` | Record, attributes | A changeset |
| `:create_function` | `create_<module>/1` | Attributes | `{:ok, record}` or `{:error, changeset}` |
| `:update_function` | `update_<module>/2` | Record, attributes | `{:ok, record}` or `{:error, changeset}` |
| `:delete_function` | `delete_<module>/1`, `delete_<module>!/1` | Record | `{:ok, record}`; any other value is reported as a refused delete |

> A context with only `delete_<module>!/1` returns the record itself, so each delete is reported as
> refused although it happened ([#725](https://github.com/wadvanced/aurora_uix/issues/725)). Give the
> context a `delete_<module>/1`.

To use a function with another name, give it in `backend_opts` as a captured function. It replaces
the discovery of that operation only:

```elixir
auix_resource_metadata :product,
  context: MyApp.Inventory,
  schema: MyApp.Inventory.Product,
  backend_opts: [
    list_function_paginated: &MyApp.Inventory.list_available_products/1,
    delete_function: &MyApp.Inventory.archive_product/1
  ]
```

### Saving Associations and Embeds (Ecto)

Use `cast_assoc/3` for a one-to-one association, `cast_embed/3` for embeds, and `put_assoc/4` with
the checked records for a many-to-many. The `on_replace` options let an update change and remove
them:

```elixir
defmodule MyApp.Inventory.Product do
  use Ecto.Schema

  import Ecto.Changeset
  import Ecto.Query, only: [from: 2]

  alias MyApp.Inventory.ProductBarcode
  alias MyApp.Inventory.Supplier
  alias MyApp.Repo

  @primary_key {:id, :binary_id, autogenerate: true}

  schema "products" do
    field :name, :string

    has_one :product_barcode, ProductBarcode, on_replace: :update
    many_to_many :suppliers, Supplier, join_through: "product_suppliers", on_replace: :delete

    embeds_one :packaging, Packaging, on_replace: :update do
      field :material, :string
    end

    embeds_many :contacts, Contact, on_replace: :delete do
      field :email, :string
    end
  end

  def changeset(product, attrs) do
    product
    |> cast(attrs, [:name])
    |> cast_assoc(:product_barcode)
    |> cast_embed(:packaging, with: &cast(&1, &2, [:material]))
    |> cast_embed(:contacts, with: &cast(&1, &2, [:email]))
    |> put_suppliers(attrs)
  end

  # Only a form that has the field changes the members
  defp put_suppliers(changeset, %{"suppliers" => ids}) do
    # The ids come from the form: cast them, so one that is no id of a supplier names none
    # instead of raising in the query.
    ids = for id <- List.wrap(ids), {:ok, uuid} <- [Ecto.UUID.cast(id)], do: uuid
    put_assoc(changeset, :suppliers, Repo.all(from s in Supplier, where: s.id in ^ids))
  end

  defp put_suppliers(changeset, _attrs), do: changeset
end
```

`cast_assoc(:product_barcode)` calls `ProductBarcode.changeset/2`.

## Ash Resources

An Ash resource is described with `:ash_resource`, and its CRUD runs through the resource's own actions:

- `:ash_resource` (module()) - Required. Your Ash resource module (`:schema` is accepted as an alias)
- `:ash_actor_assign` (atom()) - Optional, inside `backend_opts`. Name of the
  `socket.assigns` key that holds the actor used to authorize policy-protected
  resources. Default `nil` (no `actor:` forwarded). When set, every CRUD call
  generated by Aurora UIX receives `actor: socket.assigns[<assign>]`.
  `:actor_assign` is accepted as an alias.

  ```elixir
  auix_resource_metadata :template,
    ash_resource: MyApp.Templates.InterfaceDocumentTemplate,
    backend_opts: [ash_actor_assign: :current_user]
  ```

  See [Ash Authorization → Authorization and policies](ash_authorization.md#authorization-and-policies)
  for the worked example, troubleshooting checklist, and the full behaviour
  matrix.


### Example

```elixir
defmodule MyAppWeb.BlogViews do
  use Aurora.Uix

  alias MyApp.Blog.Author

  auix_resource_metadata :author do
    ash_resource Author
    field :name, required: true
    field :bio, html_type: :textarea
  end
end
```

### How an Ash Resource Is Parsed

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
   - `has_one` → One-to-one relationships
   - `many_to_many` → Many-to-many relationships (rendered as a list of checkboxes)
   - Embedded resources → Nested Ash resources, rendered inline (see [Embedded Resources](#embedded-resources))
5. **Calculations and Aggregates** - Discovers Ash calculations and aggregates and parses them into fields. A calculation takes its declared type and an aggregate the type Ash resolves for it (for example `count → :integer`, `exists → :boolean`; a `sum` or a `max` follows the aggregated field). Both are disabled in forms. Fields whose type can't be inferred can be overridden via the metadata block — see [Calculations and Aggregates](ash_integration.md#calculations-and-aggregates).
6. **Action Resolution** - Discovers CRUD actions from Ash resource:
   - Prioritizes primary actions (`:read`, `:create`, `:update`, `:destroy`)
   - Falls back to first available action of the required type
   - Validates pagination support for list operations
   - Creates function references wrapped in `Aurora.Uix.Integration.Connector` structs

### Saving Associations and Embeds (Ash)

Embedded attributes only need to be accepted by the action. A relationship needs an argument of the
same name and `manage_relationship`, in both the create and the update action:

```elixir
defmodule MyApp.Catalog.Product do
  use Ash.Resource, domain: MyApp.Catalog, data_layer: AshPostgres.DataLayer

  postgres do
    table "products"
    repo MyApp.Repo
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
    attribute :packaging, MyApp.Catalog.Packaging, public?: true
    attribute :contacts, {:array, MyApp.Catalog.Contact}, public?: true
  end

  relationships do
    has_one :product_barcode, MyApp.Catalog.ProductBarcode, public?: true

    many_to_many :suppliers, MyApp.Catalog.Supplier do
      through MyApp.Catalog.ProductSupplier
      source_attribute_on_join_resource :product_id
      destination_attribute_on_join_resource :supplier_id
      public? true
    end
  end

  actions do
    default_accept [:name, :packaging, :contacts]
    defaults [:destroy]

    read :read do
      primary? true
      pagination offset?: true, required?: false
    end

    create :create do
      primary? true
      argument :product_barcode, :map
      argument :suppliers, {:array, :uuid}, constraints: [nil_items?: true]
      change &__MODULE__.reject_blank_suppliers/2
      change manage_relationship(:product_barcode, type: :direct_control)
      change manage_relationship(:suppliers, type: :append_and_remove)
    end

    update :update do
      primary? true
      # manage_relationship cannot run as an atomic update
      require_atomic? false
      argument :product_barcode, :map
      argument :suppliers, {:array, :uuid}, constraints: [nil_items?: true]
      change &__MODULE__.reject_blank_suppliers/2
      change manage_relationship(:product_barcode, type: :direct_control)
      change manage_relationship(:suppliers, type: :append_and_remove)
    end
  end

  # Ash casts the blank entry of the checkboxes to nil
  def reject_blank_suppliers(changeset, _context) do
    case Ash.Changeset.fetch_argument(changeset, :suppliers) do
      {:ok, ids} when is_list(ids) ->
        Ash.Changeset.set_argument(changeset, :suppliers, Enum.reject(ids, &is_nil/1))

      _other ->
        changeset
    end
  end
end
```

Without the argument of a one-to-one relationship, opening the form raises
`AshPhoenix.Form.NoFormConfigured`.

## Related guides

- [Customizing & Extending Aurora UIX](../customization/customization.md) — the central customization hub, including a [field options reference table](../customization/customization.md#6-field-and-resource-options-reference)
- [Layout System](layouts.md) — arrange the configured fields in index, form, and show views
- [Ash Integration](ash_integration.md) — Ash-specific metadata options and action resolution
- [Reusing Resource Metadata and Layouts](organizing_modules.md) — separating resource metadata from UI modules
