# Custom Backends

## Defining Custom Backends

Besides the built-in Context (Ecto) and Ash integrations, you can connect Aurora UIX to another
data source: an external API, an in-memory store or another database library. A backend is made of
three modules:

| Module | Role |
|---|---|
| Fields parser | Describes the fields of a schema as `Aurora.Uix.Field` structs |
| Parser defaults | Returns one `Aurora.Uix.Integration.Connector` for each operation |
| CRUD | Implements the `Aurora.Uix.Integration.Crud` behaviour |

The example below keeps notes in memory. It covers listing, pagination, show, create, edit and
delete. It does not sort, filter or load associations.

### Step 1: The Record and Its Store

A schema is any struct module. It defines two `__schema__/1` clauses: Aurora UIX takes the paths
and stream names from `:source`, and identifies records by `:primary_key`.

```elixir
defmodule MyApp.Notes.Note do
  defstruct [:id, :title, :body]

  def __schema__(:source), do: "notes"
  def __schema__(:primary_key), do: [:id]
  def __fields__, do: [id: :string, title: :string, body: :string]
end
```

```elixir
defmodule MyApp.Notes.Store do
  use Agent

  def start_link(_opts), do: Agent.start_link(fn -> %{} end, name: __MODULE__)
  def all, do: __MODULE__ |> Agent.get(&Map.values/1) |> Enum.sort_by(& &1.title)
  def get(id), do: Agent.get(__MODULE__, &Map.get(&1, id))
  def put(note), do: Agent.update(__MODULE__, &Map.put(&1, note.id, note))
  def delete(id), do: Agent.update(__MODULE__, &Map.delete(&1, id))
end
```

Add `MyApp.Notes.Store` to your application's supervision tree.

### Step 2: The Fields Parser

```elixir
defmodule MyApp.MemoryBackend.FieldsParser do
  alias Aurora.Uix.Field

  def parse_fields(nil, _resource_name), do: []

  def parse_fields(schema, resource_name),
    do: Enum.map(schema.__fields__(), &parse_field(schema, resource_name, &1))

  # Also called by the index, for its selection column
  def parse_field(_schema, resource_name, {key, type}) do
    Field.new(%{
      key: key,
      type: type,
      html_type: html_type(type),
      name: to_string(key),
      label: key |> to_string() |> String.capitalize(),
      resource: resource_name,
      disabled: key == :id,
      filterable?: false,
      sortable?: false
    })
  end

  # No associations or embeds. The fields are expected back in reverse order.
  def parse_associations(_schema, _resource_name, _resources, fields), do: Enum.reverse(fields)
  def embedded_resource(_parent_resource, resources), do: resources
  def embedded_schema?(_schema), do: false

  defp html_type(:boolean), do: :checkbox
  defp html_type(:integer), do: :number
  defp html_type(_type), do: :text
end
```

### Step 3: The Parser Defaults

This module implements the `Aurora.Uix.Integration.ContextParserDefaults` behaviour. It returns a
connector whose second argument is the backend type. The first one is a map with whatever your CRUD
module needs to run the operation; the CRUD callbacks receive it.

```elixir
defmodule MyApp.MemoryBackend.ParserDefaults do
  @behaviour Aurora.Uix.Integration.ContextParserDefaults

  alias Aurora.Uix.Integration.Connector

  # The `backend_opts` the backend accepts
  @impl true
  def backend_opts_schema, do: []

  # Which of the operations to resolve
  @impl true
  def filter_options(operations, _resource_opts), do: operations

  @impl true
  def option_value(_parsed_opts, _resource_config, _opts, operation),
    do: Connector.new(%{operation: operation}, :memory)

  @impl true
  def fill_missing_options(parsed_opts, _resource_config), do: parsed_opts
end
```

The operations are `:list_function`, `:list_function_paginated`, `:get_function`,
`:create_function`, `:update_function`, `:delete_function`, `:change_function` and
`:new_function`.

### Step 4: The CRUD Module

The behaviour has nine callbacks:

```elixir
defmodule MyApp.MemoryBackend.Crud do
  @behaviour Aurora.Uix.Integration.Crud

  alias Aurora.Ctx.Pagination
  alias MyApp.Notes.Note
  alias MyApp.Notes.Store

  @types %{title: :string, body: :string}

  # The index reads pages; association lists and selects read everything
  @impl true
  def list(%{operation: :list_function_paginated}, opts) do
    %{page: page, per_page: per_page} = Keyword.fetch!(opts, :paginate)
    read_page(page, per_page)
  end

  def list(%{operation: :list_function}, _opts), do: Store.all()

  @impl true
  def to_page(_spec, %{pages_count: pages_count} = pagination, page, _opts)
      when page < 1 or page > pages_count,
      do: pagination

  def to_page(_spec, pagination, page, _opts), do: read_page(page, pagination.per_page)

  @impl true
  def get(_spec, id, _opts), do: Store.get(id)

  @impl true
  def new(_spec, attrs, _opts), do: struct(Note, attrs)

  @impl true
  def change(_spec, note, _form_name, attrs, _opts), do: changeset(note, attrs)

  @impl true
  def create(_spec, params, _opts),
    do: save(%Note{id: Integer.to_string(System.unique_integer([:positive]))}, params)

  @impl true
  def update(_spec, note, params, _opts), do: save(note, params)

  @impl true
  def delete(_spec, note, _opts) do
    Store.delete(note.id)
    {:ok, note}
  end

  # Options read from the socket and passed to the calls above, such as an actor
  @impl true
  def socket_opts(_spec, _socket), do: []

  defp changeset(note, attrs) do
    {note, @types}
    |> Ecto.Changeset.cast(attrs, Map.keys(@types))
    |> Ecto.Changeset.validate_required([:title])
  end

  defp save(note, params) do
    with {:ok, note} <- note |> changeset(params) |> Ecto.Changeset.apply_action(:save) do
      Store.put(note)
      {:ok, note}
    end
  end

  defp read_page(page, per_page) do
    notes = Store.all()
    count = length(notes)

    %Pagination{
      entries: Enum.slice(notes, (page - 1) * per_page, per_page),
      entries_count: count,
      pages_count: ceil(count / per_page),
      page: page,
      per_page: per_page
    }
  end
end
```

### Step 5: Register Your Backend

Register each module under your backend's type. The built-in `:ash` and `:ctx` backends stay
registered, so list only yours:

```elixir
# config/config.exs
config :aurora_uix, :crud_integration_modules, memory: MyApp.MemoryBackend.Crud

config :aurora_uix, :parser_defaults_integration_modules,
  memory: MyApp.MemoryBackend.ParserDefaults

config :aurora_uix, :fields_parser_integration_modules,
  memory: MyApp.MemoryBackend.FieldsParser
```

These keys are read when Aurora UIX compiles. An entry under a built-in key (`:ash` or `:ctx`)
replaces that built-in module.

### Step 6: Use Your Backend

Give the resource its `type`; it is not detected for a custom backend.

```elixir
defmodule MyAppWeb.NoteViews do
  use Aurora.Uix

  auix_resource_metadata :note do
    schema MyApp.Notes.Note
    type :memory
  end

  auix_create_ui do
    index_columns(:note, [:title, :body])

    edit_layout :note do
      stacked([:title, :body])
    end
  end
end
```

Route it like any other resource:

```elixir
auix_live_resources("/notes", NoteViews.Note)
```

### Beyond the Example

- **Sorting and filtering**: the list operations receive `:where` and `:order_by` options. Apply
  them before you mark a field `filterable?: true` or `sortable?: true`.
- **Bounded reads**: an index whose resource or layout has a `where` calls `get` with that `:where`
  in its options, and expects `nil` for a record it leaves out. Apply it before you give a resource
  or layout a `where`.
- **Associations and embeds**: `parse_associations/4` and `embedded_resource/2` describe them. See
  the built-in parsers.
- **Errors**: `create` and `update` return `{:error, changeset}` or `{:error, message}`.

The built-in backends are in `lib/aurora_uix/integration/ctx/` and
`lib/aurora_uix/integration/ash/`.

## Related guides

- [Resource Metadata](../core/resource_metadata.md#how-resource-metadata-is-built) — how the backend of a resource is chosen
- [Advanced Usage](advanced_usage.md) — templates and macro conversions
- [Customizing & Extending Aurora UIX](../customization/customization.md) — the central customization hub
