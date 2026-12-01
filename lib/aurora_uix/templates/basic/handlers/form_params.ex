defmodule Aurora.Uix.Templates.Basic.Handlers.FormParams do
  @moduledoc """
  Filters the params a form submits against the layouts that render it.

  ## Key Features
  - `for_save/2` keeps only what the form offers for editing: the keys of the fields the form
    layout places that are neither `readonly`, `disabled` nor `omitted`, that the handler does not
    hide with `:fields_to_reject`, and that are not uploads, associations shown read-only or values
    the default renderer shows read-only (`html_type: :unimplemented`). Keys starting with `_` are
    kept.
  - The filter goes into embeds and one-to-one forms, by the form layout of the embedded or related
    resource:
    - an `embeds_one` or one-to-one form takes its primary key, and the values of its `readonly`
      fields, from the record it edits, so the backend updates that record. These are the values
      a browser submits for it; a disabled, omitted or display-only field is not submitted, and
      is not added;
    - an `embeds_many` entry keeps the primary key the form renders for it. Without a primary key
      the backend rebuilds each entry from the form, so the entry keeps the read-only values it
      submits.
  - `for_validate/2` keeps every key and drops only a value whose shape no input of its field
    renders, such as a map for a text field, so the form can render the params again.
  - A field a renderer of the host's own renders (a field slot, a resource table or the application
    config) keeps the value as that renderer sends it, nested values included.

  ## Key Constraints
  - The params come from the client: their keys are compared as text and no atom is built.
  - A field the layout does not place is not checked by `for_validate/2`: a custom renderer may
    write it.
  """

  alias Aurora.Uix.Renderers
  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers

  @nested_types [:embeds_one, :embeds_many, :one_to_one_association]
  @read_only_types [:one_to_many_association, :many_to_one_association]
  # Types with a renderer of their own, whatever their `html_type`.
  @input_types [:embeds_one, :embeds_many, :one_to_one_association, :many_to_many_association]

  @doc """
  Keeps the submitted values the form offers for editing.

  ## Parameters
  - `auix` (map()) - The form's `auix` assigns: `:layout_tree`, `:configurations`,
    `:resource_name`, `:entity` and, when the handler hides fields, `:fields_to_reject`.
  - `params` (map()) - The params submitted under the form's name.

  ## Returns
  `map()` - The params to save.
  """
  @spec for_save(map(), map()) :: map()
  def for_save(auix, params) when is_map(params) do
    filter(params, %{
      mode: :save,
      auix: auix,
      layout: Map.get(auix, :layout_tree),
      resource_name: Map.get(auix, :resource_name),
      record: nil,
      rejected: rejected_keys(auix),
      entry_keys: [],
      read_only: :drop,
      in_entry: false
    })
  end

  @doc """
  Drops the submitted values that no input of their field renders, keeping every key.

  ## Parameters
  - `auix` (map()) - The form's `auix` assigns: `:layout_tree`, `:configurations` and
    `:resource_name`.
  - `params` (map()) - The params submitted under the form's name.

  ## Returns
  `map()` - The params to validate and render again.
  """
  @spec for_validate(map(), map()) :: map()
  def for_validate(auix, params) when is_map(params) do
    filter(params, %{
      mode: :validate,
      auix: auix,
      layout: Map.get(auix, :layout_tree),
      resource_name: Map.get(auix, :resource_name),
      record: nil,
      rejected: [],
      entry_keys: [],
      read_only: :drop,
      in_entry: false
    })
  end

  ## PRIVATE

  @spec filter(map(), map()) :: map()
  defp filter(params, scope) do
    placed = placed_fields(scope)

    params
    |> Enum.reduce(%{}, fn {key, value}, acc ->
      keep(acc, key, value, Map.get(placed, key), scope)
    end)
    |> put_record_values(placed, scope)
  end

  @spec keep(map(), term(), term(), {atom(), Aurora.Uix.Field.t()} | nil, map()) :: map()
  defp keep(acc, key, value, nil, %{mode: :validate}), do: Map.put(acc, key, value)

  defp keep(acc, "_" <> _rest = key, value, nil, _scope), do: Map.put(acc, key, value)

  defp keep(acc, key, value, nil, %{entry_keys: entry_keys}) do
    if key in entry_keys and scalar?(value), do: Map.put(acc, key, value), else: acc
  end

  # A renderer of the host's own writes the value in its own shape, nested ones included.
  defp keep(acc, key, value, {:offered, field}, scope) do
    with false <- custom_rendered?(field, scope),
         {:ok, kept_value} <- field_value(field, value, scope) do
      Map.put(acc, key, kept_value)
    else
      true -> Map.put(acc, key, value)
      :error -> acc
    end
  end

  # An entry keeps its primary key even where the layout shows it read-only, and a read-only value
  # only where the backend rebuilds the entry from the form.
  defp keep(acc, key, value, {:read_only, field}, scope) do
    kept? =
      scalar?(value) and
        (key in scope.entry_keys or (scope.read_only == :as_sent and field.readonly == true))

    if kept?, do: Map.put(acc, key, value), else: acc
  end

  @spec field_value(Aurora.Uix.Field.t(), term(), map()) :: {:ok, term()} | :error
  defp field_value(%{type: type}, value, _scope)
       when type in @nested_types and value in ["", nil],
       do: {:ok, value}

  defp field_value(%{type: :embeds_many} = field, value, scope) when is_map(value) do
    entry_scope = entry_scope(field, scope)

    {:ok,
     for {index, entry} <- value, is_map(entry), into: %{} do
       {index, filter(entry, entry_scope)}
     end}
  end

  defp field_value(%{type: :embeds_many} = field, value, scope) when is_list(value) do
    entry_scope = entry_scope(field, scope)
    {:ok, for(entry <- value, is_map(entry), do: filter(entry, entry_scope))}
  end

  defp field_value(%{type: type} = field, value, scope)
       when type in [:embeds_one, :one_to_one_association] and is_map(value) do
    {:ok, filter(value, record_scope(field, scope))}
  end

  defp field_value(%{type: type}, _value, _scope) when type in @nested_types, do: :error

  defp field_value(_field, value, _scope) do
    if scalar?(value), do: {:ok, value}, else: :error
  end

  # A value an input renders: text, a number, a boolean or nil, or a list of them for a select of
  # several values.
  @spec scalar?(term()) :: boolean()
  defp scalar?(values) when is_list(values), do: Enum.all?(values, &single_value?/1)
  defp scalar?(value), do: single_value?(value)

  @spec single_value?(term()) :: boolean()
  defp single_value?(value),
    do: is_binary(value) or is_number(value) or is_boolean(value) or is_nil(value)

  # An `embeds_one` or one-to-one form edits the record its parent holds. Inside an `embeds_many`
  # entry that record is not known, so it is treated as an entry is.
  @spec record_scope(Aurora.Uix.Field.t(), map()) :: map()
  defp record_scope(field, %{in_entry: true} = scope), do: entry_scope(field, scope)

  defp record_scope(%{key: key} = field, scope) do
    field
    |> nested_scope(scope)
    |> Map.put(:record, nested_record(scope, key))
  end

  # An entry keeps its primary key: the backend matches it with the entry it updates. Without one,
  # the backend rebuilds the entry from what the form sends.
  @spec entry_scope(Aurora.Uix.Field.t(), map()) :: map()
  defp entry_scope(field, scope) do
    nested = field |> nested_scope(scope) |> Map.put(:in_entry, true)

    case primary_key(nested.resource_name, scope.auix) do
      [] -> %{nested | read_only: :as_sent}
      keys -> %{nested | entry_keys: Enum.map(keys, &Atom.to_string/1)}
    end
  end

  @spec nested_scope(Aurora.Uix.Field.t(), map()) :: map()
  defp nested_scope(%{data: %{resource: resource}} = field, scope)
       when is_atom(resource) and not is_nil(resource) do
    %{
      scope
      | layout: BasicHelpers.get_layout(scope.auix, resource, :form),
        resource_name: resource,
        record: nil,
        rejected: nested_rejected(field, scope),
        entry_keys: [],
        read_only: :drop
    }
  end

  defp nested_scope(_field, scope),
    do: %{scope | layout: nil, resource_name: nil, record: nil, entry_keys: [], read_only: :drop}

  # A one-to-one form hides the key that ties the child to its parent; an embed inherits the
  # fields the handler hides.
  @spec nested_rejected(Aurora.Uix.Field.t(), map()) :: [atom()]
  defp nested_rejected(%{type: :one_to_one_association, data: data}, %{mode: :save}),
    do: data |> Map.get(:related_key) |> List.wrap()

  defp nested_rejected(_field, scope), do: scope.rejected

  # The record a nested form edits gives its primary key and the values of its `readonly` inputs,
  # which a browser submits; a backend may refuse a value the browser never sends. A new nested
  # record has neither.
  @spec put_record_values(map(), map(), map()) :: map()
  defp put_record_values(params, placed, %{mode: :save, record: %{} = record} = scope) do
    keys = primary_key(scope.resource_name, scope.auix)

    if Enum.all?(keys, &(not is_nil(Map.get(record, &1)))) do
      read_only_keys =
        for {_key, {:read_only, %{key: key, type: type} = field}} <- placed,
            Map.get(field, :readonly) == true,
            Map.get(field, :disabled) != true and Map.get(field, :omitted) != true,
            type not in @input_types and type not in @read_only_types,
            not displayed_read_only?(field, scope),
            do: key

      keys
      |> Kernel.++(read_only_keys)
      |> Enum.reduce(Map.drop(params, Enum.map(keys, &Atom.to_string/1)), fn key, acc ->
        Map.put(acc, Atom.to_string(key), Map.get(record, key))
      end)
    else
      params
    end
  end

  defp put_record_values(params, _placed, _scope), do: params

  @spec nested_record(map(), atom()) :: map() | nil
  defp nested_record(%{auix: auix, record: nil} = scope, key) do
    parent = if scope.resource_name == Map.get(auix, :resource_name), do: auix[:entity]
    nested_value(parent, key)
  end

  defp nested_record(%{record: record}, key), do: nested_value(record, key)

  @spec nested_value(map() | nil, atom()) :: map() | nil
  defp nested_value(%{} = parent, key) do
    case Map.get(parent, key) do
      %{} = record -> if loaded?(record), do: record
      _none -> nil
    end
  end

  defp nested_value(_parent, _key), do: nil

  # A relation the parent did not load is a struct without the related record's fields.
  @spec loaded?(map()) :: boolean()
  defp loaded?(%{__struct__: struct}),
    do: struct |> Module.split() |> List.last() != "NotLoaded"

  defp loaded?(_record), do: true

  @spec primary_key(atom() | nil, map()) :: [atom()]
  defp primary_key(nil, _auix), do: []

  defp primary_key(resource, auix) do
    case BasicHelpers.get_resource(auix, resource, [:parsed_opts, :primary_key]) do
      keys when is_list(keys) -> Enum.filter(keys, &is_atom/1)
      key when is_atom(key) and not is_nil(key) -> [key]
      _none -> []
    end
  end

  # Each placed field is offered for editing or shown read-only.
  @spec placed_fields(map()) :: %{binary() => {:offered | :read_only, Aurora.Uix.Field.t()}}
  defp placed_fields(%{layout: layout} = scope) do
    configurations = Map.get(scope.auix, :configurations, %{})

    for %{name: key} = node <- layout_fields(layout),
        is_atom(key),
        key not in scope.rejected,
        field = BasicHelpers.get_field(node, configurations, scope.resource_name),
        reduce: %{} do
      acc ->
        string_key = Atom.to_string(key)

        if offered?(field, scope),
          do: Map.put(acc, string_key, {:offered, field}),
          else: Map.put_new(acc, string_key, {:read_only, field})
    end
  end

  @spec layout_fields(term()) :: [map()]
  defp layout_fields(%{tag: :field} = node), do: [node]

  defp layout_fields(%{inner_elements: inner_elements}) when is_list(inner_elements),
    do: Enum.flat_map(inner_elements, &layout_fields/1)

  defp layout_fields(nodes) when is_list(nodes), do: Enum.flat_map(nodes, &layout_fields/1)
  defp layout_fields(_node), do: []

  @spec offered?(Aurora.Uix.Field.t(), map()) :: boolean()
  defp offered?(_field, %{mode: :validate}), do: true

  defp offered?(field, scope) do
    Map.get(field, :readonly) != true and Map.get(field, :disabled) != true and
      Map.get(field, :omitted) != true and not BasicHelpers.upload_field?(field) and
      not displayed_read_only?(field, scope)
  end

  # The default renderer shows a value it has no input for, such as a list of scalars, read-only,
  # and renders one-to-many and many-to-one fields without inputs of the parent form. A renderer the
  # field or the resource picks may render inputs for them.
  @spec displayed_read_only?(Aurora.Uix.Field.t(), map()) :: boolean()
  defp displayed_read_only?(%{type: type} = field, scope) when type in @read_only_types,
    do: not custom_rendered?(field, scope)

  defp displayed_read_only?(%{html_type: :unimplemented, type: type} = field, scope)
       when type not in @input_types,
       do: not custom_rendered?(field, scope)

  defp displayed_read_only?(_field, _scope), do: false

  @spec custom_rendered?(Aurora.Uix.Field.t(), map()) :: boolean()
  defp custom_rendered?(field, scope) do
    tables =
      BasicHelpers.html_type_renderers(
        %{
          configurations: Map.get(scope.auix, :configurations, %{}),
          resource_name: scope.resource_name
        },
        :form
      )

    not Renderers.default?(field, :form, tables)
  end

  @spec rejected_keys(map()) :: [atom()]
  defp rejected_keys(auix) do
    auix
    |> Map.get(:fields_to_reject)
    |> List.wrap()
    |> Enum.filter(&is_atom/1)
  end
end
