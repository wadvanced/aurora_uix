# Advanced Usage

This guide covers advanced topics for customizing and extending Aurora UIX. To share resource metadata
and layouts between modules, see [Reusing Resource Metadata and Layouts](../core/organizing_modules.md). To connect another
data source, see [Custom Backends](custom_backends.md).

## How Templates Work

Templates are the core of Aurora UIX's code generation system. A template is a module that implements the `Aurora.Uix.Template` behaviour and is responsible for:

1. **Code Generation**: Converting layout configurations into LiveView modules
2. **Component Rendering**: Generating the HTML/component markup for different view types
3. **Event Handling**: Creating the logic for user interactions

The library ships one template, `Aurora.Uix.Templates.Basic`.

### Using Your Own Template

A template of your application implements the [callbacks](#template-callbacks). The shortest way to
start is to delegate to the Basic template and change what you need:

```elixir
defmodule MyAppWeb.AuixTemplate do
  @behaviour Aurora.Uix.Template

  alias Aurora.Uix.Templates.Basic

  @impl true
  def generate_module(parsed_opts), do: Basic.generate_module(parsed_opts)

  @impl true
  def layout_tags, do: Basic.layout_tags()

  @impl true
  def default_core_components_module, do: Basic.default_core_components_module()

  @impl true
  def default_theme_name, do: Basic.default_theme_name()
end
```

Configure it in `config/config.exs`:

```elixir
config :aurora_uix, :template, MyAppWeb.AuixTemplate
```

The setting is read at compile time, and one template serves the whole application.

To change only parts of the generated UI, you don't need a template: use
[component overrides](../customization/overriding_components.md),
[custom renderers](../core/resource_metadata.md#custom-field-types-and-rendering) or
[handler modules](../core/handlers.md).

### The Template Lifecycle

When a module calls `auix_create_ui`, Aurora UIX:

1. Takes the resources declared with `auix_resource_metadata`, with their parsed fields
2. Builds the render tree of each layout from the layouts you declared (see [Layout Structures](#layout-structures))
3. Calls the template's `generate_module/1` callback for each resource and layout type
4. The template returns the code of the modules for that layout type (index, show, form)

### Template Callbacks

A template module implements:

- **`generate_module(parsed_opts)`**: Returns the quoted code of the generated modules. It receives
  the options parsed for the resource, plus:
  - `:layout_type` - The layout being generated (`:index`, `:show` or `:form`)
  - `:layout_tree` - Its render tree, an `Aurora.Uix.Layout.Node` struct
  - `:resource_name` - The resource
  - `:configurations` - The configuration of every resource, with its fields in
    `configurations[resource_name].resource_config.fields`
  - `:modules` - Module references
  - `:artifacts`, `:used`, `:generate`, `:exposed_layouts` - Which modules to generate and under
    what names

- **`default_core_components_module()`**: Returns the module of the core UI components (forms,
  tables, buttons, modals, etc.) that your own modules import through `use Aurora.Uix.Renderer` or
  `use Aurora.Uix.CoreComponentsImporter`. The built-in renderers keep the Basic components when the
  template belongs to your application, because the library compiles first; replace those with
  [component overrides](../customization/overriding_components.md)

- **`layout_tags()`**: Returns the supported layout tags (`:index`, `:form`, `:show`)

- **`default_theme_name()`**: Returns the theme used when `:theme_name` is not configured; the
  Basic template returns `:white_charcoal`

## Understanding Macro Type Conversions

Aurora UIX macros convert your declarative configurations into strongly-typed Elixir structures. Understanding this conversion is key to extending the system.

### Field Macro Conversion

When you write:

```elixir
field(:name, placeholder: "Enter name", required: true)
```

This converts to an `Aurora.Uix.Field` struct:

```elixir
%Aurora.Uix.Field{
  key: :name,
  type: :string,           # Auto-detected from schema
  name: "name",
  label: "Name",           # Auto-generated from field name
  placeholder: "Enter name",
  required: true,
  # ... other defaults
}
```

### Resource Macro Conversion

`auix_resource_metadata` converts to an `Aurora.Uix.Resource` struct containing:

- `:name` - Resource identifier
- `:schema` - Ecto schema module
- `:context` - Context module for data operations
- `:fields` - Map of field configurations
- `:order_by` - Query ordering preferences

### Layout Structures

The layout macros (`index_columns`, `edit_layout`, `show_layout`, `inline`, `stacked`, `group`,
`sections`, `section`) produce **layout nodes**, one struct per node kind under
`Aurora.Uix.Layout.Node` (`Index`, `Form`, `Show`, `Inline`, `Stacked`, `Group`, `Sections`,
`Section`, `Field`), holding what you wrote:

```elixir
%Aurora.Uix.Layout.Node.Form{
  resource: :product,
  children: [
    %Aurora.Uix.Layout.Node.Inline{
      children: [
        %Aurora.Uix.Layout.Node.Field{key: :name},
        %Aurora.Uix.Layout.Node.Field{key: :price}
      ]
    }
  ],
  options: [edit_title: "Edit product"]
}
```

At compile time each layout is built: the build fills in, on the same structs, what the
renderers need. Renderers receive the current node as `@auix.layout_tree` and dispatch on its
struct. The build adds:

- `id` - Built from the resource, the layout type and the node's position, so it is the same on every compile.
- `Field` nodes - `field` holds the resolved `Aurora.Uix.Field`: the resource field with the layout's options (`overrides`) merged over it.
- `Sections` and `Section` nodes - The tab state (`tabs`, `active?`, `sections_id`, `tab_index`, ...).
- `Index`, `Form` and `Show` nodes - `options` holds the layout options read through `Aurora.Uix.Layout.Options`, and `actions` holds the `*_action` entries.

A custom renderer reads a node's keys directly:

```elixir
def render(%{auix: %{layout_tree: %Aurora.Uix.Layout.Node.Group{title: title}}} = assigns) do
  ...
end
```

### Learning More About Conversions

The repository's tests show these conversions:

- `test/cases/resource_metadata_test.exs` - Resource metadata structures
- `test/cases/generation_test.exs` - Layouts and the generated modules

## Related guides

- [Custom Backends](custom_backends.md) — another data source
- [Customizing & Extending Aurora UIX](../customization/customization.md) — the central customization hub
- [Custom Actions](../customization/custom_actions.md) — the action system reference
- [Creating Custom Registered Themes](../customization/theming.md) — theme authoring
- [Overriding Components](../customization/overriding_components.md) — runtime component replacement
- [Resource Metadata](../core/resource_metadata.md) — field configuration the templates consume
- [Reusing Resource Metadata and Layouts](../core/organizing_modules.md) — separating metadata and reusing modules
