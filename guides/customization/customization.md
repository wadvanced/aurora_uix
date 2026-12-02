# Customizing & Extending Aurora UIX

Aurora UIX generates complete CRUD UIs out of the box — this hub catalogs every mechanism for making that generated UI **look and behave like your application**. Each section gives you just enough to recognize the right tool; depth lives in the linked guides.

## In this guide

1. [Theming & Styling](#1-theming-styling): variables, theme modules, style bridges, class overrides
2. [Replacing Components at Runtime](#2-replacing-components-at-runtime)
3. [Custom Field Rendering](#3-custom-field-rendering)
4. [Customizing Actions](#4-customizing-actions)
5. [Customizing LiveView Behavior](#5-customizing-liveview-behavior)
6. [Field and Resource Options Reference](#6-field-and-resource-options-reference)
7. [Deep Extension Points](#7-deep-extension-points)
8. [Internationalization](#8-internationalization)

## At a glance

| I want to… | Mechanism | Guide |
|---|---|---|
| Change colors, spacing, fonts | `--auix-*` variable overrides | [Styling](styling.md) |
| Follow my design system's theme (daisyUI, Material, …) | Style bridge | [Writing a Style Bridge](writing_a_style_bridge.md) |
| Ship a reusable, switchable theme | Registered theme module | [Theming](theming.md) |
| Replace a button/input/modal implementation | Runtime component override | [Overriding Components](overriding_components.md) |
| Render one field differently | Field `renderer:` option | [Predefined Renderers](predefined_renderers.md) |
| Add/remove/replace action buttons | Action operations | [Custom Actions](custom_actions.md) |
| Hook into mount/save/events | Handler modules (`auix_*` callbacks) | [Handlers and Events](../core/handlers.md) |
| Share metadata and layouts, reuse modules | `auix_resource/1`, `include:`, `use:` | [Reusing Resource Metadata and Layouts](../core/organizing_modules.md) |
| Connect another data source | Custom backends | [Custom Backends](../advanced/custom_backends.md) |

## 1. Theming & Styling

### 1.1 CSS variable overrides

**What it is:** every generated component is styled exclusively through `--auix-*` CSS custom properties, organized in cascade layers (`auix.baseline → auix.variables → auix.bridge → auix.rules`).
**When to use it:** quick visual alignment — colors, radii, spacing, fonts — without touching any library file.

→ **See:** [Styling Aurora UIX in a Host Application](styling.md)

### 1.2 Custom theme modules

**What it is:** themes are Elixir modules (`use Aurora.Uix.Templates.Theme`) that declare CSS rules with `rule` and compose by including a parent theme.
**When to use it:** you want a named, switchable theme (light/dark variants, brand palettes) rather than ad-hoc overrides.

→ **See:** [Creating Custom Registered Themes](theming.md)

### 1.3 Style bridges

**What it is:** a plain CSS file mapping your design system's tokens (daisyUI, Bootstrap, your own `--ds-*` set) onto `--auix-*` variables, so Aurora UIX follows your theme automatically.
**When to use it:** your host app already has a token-based design system and you want dark mode / theme switching to "just work".

→ **See:** [Writing a Style Bridge](writing_a_style_bridge.md)

### 1.4 Semantic class overrides (escape hatch)

**What it is:** overriding `.auix-*` component class rules directly — a semi-public API that may change between releases.
**When to use it:** only when no variable can express the change (e.g. restructuring flex layout). Prefer 1.1–1.3.

→ **See:** [Styling → Escape hatch](styling.md#escape-hatch-semantic-class-overrides)

## 2. Replacing Components at Runtime

**What it is:** four Application-env slots let you swap component modules without forking the library: `:core_components`, `:basic_components`, `:basic_filtering_components`, `:basic_routing_components`. Overrides are **partial** — define only the functions you replace; everything else falls back to the defaults.
**When to use it:** the markup of a specific component (button, input, modal, table…) must change, not just its styling.

→ **See:** [Overriding Components](overriding_components.md)

## 3. Custom Field Rendering

**What it is:** per-field control over how a value is rendered.
**When to use it:** one field needs special display (avatar, badge, computed format) while the rest of the UI stays generated.

Three places to attach it:

- **Resource metadata** (applies everywhere the field appears) → [Resource Metadata](../core/resource_metadata.md#custom-field-types-and-rendering)
- **Layout DSL field options** (per-layout: `name: [renderer: ...]`) → [Layouts → Field-Level Options](../core/layouts.md#field-level-options)
- **Template-level renderers** (whole-view generation) → [Advanced Usage](../advanced/advanced_usage.md#how-templates-work)

The generic `renderer` covers the form (edit) and show layouts. For layout-specific control —
including index columns, which `renderer` does not cover — use `index_renderer`, `edit_renderer`,
and `show_renderer`.

→ **See:** [Predefined Renderers](predefined_renderers.md) — built-in renderers, your own, and which slot wins

## 4. Customizing Actions

**What it is:** actions are the buttons/links Aurora UIX renders in headers, footers, rows, and selection bars. Four operation verbs — `add_`, `insert_`, `replace_`, `remove_` — combined with a position suffix customize any group from layout options. (These are **UI actions**, not Ash resource actions.)
**When to use it:** add an Export button, swap the Edit icon, remove Delete from a read-only view, etc.

Positions by context: index (row / header / footer / selected / selected-all), form (header / footer), show (header / footer), one-to-many (row / header / footer), embeds-many (header / footer / new-entry / existing), many-to-many and multi-select (label / header / footer).

→ **See:** [Custom Actions](custom_actions.md)

## 5. Customizing LiveView Behavior

**What it is:** generated LiveViews delegate to handler modules. Provide your own (`handler_module`, `edit_handler_module`, `show_handler_module`) and override `auix_*` callbacks (`auix_mount`, `auix_handle_event`, `auix_save_entity`, …), calling `super` for the default behavior. Phoenix callbacks remain overridable for advanced cases.
**When to use it:** custom save logic, authorization, extra assigns, custom events — anything behavioral rather than visual.

→ **See:** [Handlers and Events](../core/handlers.md)

## 6. Field and Resource Options Reference

The most-used field options, all configured in `auix_resource_metadata` (some also accepted inline in layouts):

| Option | Effect | Details |
|---|---|---|
| `readonly` | Rendered but not editable | [Field Properties](../core/resource_metadata.md#presentation-state) |
| `hidden` | Included but not visible | [Field Properties](../core/resource_metadata.md#presentation-state) |
| `disabled` | Appears disabled, no form interaction | [Field Properties](../core/resource_metadata.md#presentation-state) |
| `omitted` | Completely excluded from the UI | [Field Properties](../core/resource_metadata.md#presentation-state) |
| `label` | Display label (auto-generated otherwise) | [Display and Interaction](../core/resource_metadata.md#display-and-interaction) |
| `placeholder` | Input placeholder text | [Display and Interaction](../core/resource_metadata.md#display-and-interaction) |
| `renderer` | Custom rendering function/component (form/edit + show) | [Custom Field Types](../core/resource_metadata.md#custom-field-types-and-rendering) |
| `index_renderer` / `edit_renderer` / `show_renderer` | Per-layout custom rendering function/component | [How a renderer is chosen](predefined_renderers.md#how-a-renderer-is-chosen) |
| `option_label` | Label source for select dropdowns (atom or function) | [Many-to-One](../core/resource_metadata.md#many-to-one-belongs_to) |
| `query_opts: [order_by: …]` | Sort order for the options of many-to-one and many-to-many fields, and the rows of one-to-many lists | [Query Options](../core/resource_metadata.md#query-options-for-many-to-one) |
| `query_opts: [where: …]` | Filter for the options of many-to-one and many-to-many fields, and the rows of one-to-many lists | [Query Options](../core/resource_metadata.md#query-options-for-many-to-one) |
| `generated?` | Mark a calculation or aggregate loaded with the entity, not stored with it | [Field Properties](../core/resource_metadata.md#validation-and-constraints) |
| `upload` block | Turn a field into a managed LiveView upload | [File Uploads](../core/resource_metadata.md#file-uploads) |

Options of the resource itself that shape its index list (an `index_columns` layout can set the same ones for one layout):

| Option | Effect | Details |
|---|---|---|
| `order_by` | Initial order of the index entries | [Index Query Options](../core/resource_metadata.md#index-query-options) |
| `where` | Filter of the index entries; the filter bar adds to it | [Index Query Options](../core/resource_metadata.md#index-query-options) |
| `preload` | Associations the index loads besides the ones its layout renders | [Index Query Options](../core/resource_metadata.md#index-query-options) |

## 7. Deep Extension Points

**What it is:** deeper changes to the generation pipeline — custom layout trees, [your own template](../advanced/advanced_usage.md#using-your-own-template), [custom data backends](../advanced/custom_backends.md), [your own layout options](../core/layouts.md#your-own-layout-options), and [metadata/UI module separation](../core/organizing_modules.md#separating-resource-metadata-from-ui-modules) for reuse across views.
**When to use it:** you need different generated modules, the Ecto/Ash backends don't fit (GraphQL/REST data source) or you need multi-representation metadata.

→ **See:** [Advanced Usage](../advanced/advanced_usage.md) — how templates work, macro conversions

## 8. Internationalization

**What it is:** all generated labels and messages pass through a configurable Gettext backend — translating the UI is itself a customization point (custom domain, custom backend, POT auto-generation).
**When to use it:** translating the generated UI, or logging missing translations.

→ **See:** [Internationalization](../core/internationalization.md)

## Related guides

- [Styling Aurora UIX in a Host Application](styling.md)
- [Creating Custom Registered Themes](theming.md)
- [Writing a Style Bridge](writing_a_style_bridge.md)
- [Overriding Components](overriding_components.md)
- [Predefined Renderers](predefined_renderers.md)
- [Custom Actions](custom_actions.md)
- [Reusing Resource Metadata and Layouts](../core/organizing_modules.md)
- [Advanced Usage](../advanced/advanced_usage.md)
- [Custom Backends](../advanced/custom_backends.md)
