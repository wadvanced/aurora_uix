defmodule Aurora.Uix.Templates.Basic.Handlers.FormParams do
  @moduledoc """
  Filters the params a form submits against the layouts that render it.

  ## Key Features
  - `for_save/2` keeps only what the form offers for editing: the keys of the fields the form
    layout places that are neither `readonly`, `disabled` nor `omitted`, that the handler does not
    hide with `:fields_to_reject`, and that are not uploads, associations shown read-only or values
    the default renderer shows read-only (`html_type: :unimplemented`). Keys starting with `_` are
    kept. A key that names no field the layout places, such as a control of the host's own, is
    dropped and named in a log warning.
  - The filter goes into embeds and one-to-one forms, by the form layout of the embedded or related
    resource:
    - an `embeds_one` or one-to-one form takes its primary key, and the values of its `readonly`
      fields, from the record it edits, so the backend updates that record. These are the values
      a browser submits for it; a disabled, omitted or display-only field is not submitted, and
      is not added. A form that offers nothing for editing is not written to a parent without
      the nested record, and a value that is not a map is dropped;
    - an `embeds_many` entry keeps the primary key the form renders for it. Without a primary key
      the backend rebuilds each entry from the form, so the entry keeps the read-only values it
      submits. The `""` the field submits once its last entry is removed is an empty list.
  - `for_validate/2` keeps what the form renders again: the placed fields, without a value whose
    shape no input of its field renders, such as a map for a text field, and without the fields
    the form only shows. An `embeds_one` or one-to-one form takes its primary key from the record
    there too.
  - A field a renderer of the host's own renders keeps the value as that renderer sends it when
    the renderer is declared for the form (`edit_renderer`, or the form layout's own table). A
    renderer the layouts share (`renderer`, another table or the application config) does so for
    a field of one input; a nested form, an association and a list the default renderer only shows
    keep the default rules under it. A renderer of the library's catalog takes a single value.
  - Inside a nested form, a key that starts with `_` is kept when it is text, the form type is
    left to the backend, and the entries of a list come under their position.

  ## Key Constraints
  - The params come from the client: their keys are compared as text and no atom is built.
  - `for_validate/2` keeps a key that names no field of the resource, which a custom renderer may
    write, and a plain field the layout does not place; it drops an association or an embed the
    layout does not place.
  - A list is kept only for a field whose input submits several values.
  """

  alias Aurora.Uix.Renderers
  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers

  require Logger

  @nested_types [:embeds_one, :embeds_many, :one_to_one_association]
  @read_only_types [:one_to_many_association, :many_to_one_association]
  # Types with a renderer of their own, whatever their `html_type`.
  @input_types [:embeds_one, :embeds_many, :one_to_one_association, :many_to_many_association]
  # The keys named in the warning come from the client: their number and size are bounded.
  @logged_keys 10
  # Keys the form libraries of the backends submit for their own use.
  @form_library_keys ~w(_index _persistent_id _touched _union_type _ignore)
  # Fields that hold other records: a form that does not place one did not load it.
  @relation_types [
    :embeds_one,
    :embeds_many,
    :one_to_one_association,
    :one_to_many_association,
    :many_to_one_association,
    :many_to_many_association
  ]
  @logged_key_bytes 60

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
    scope = %{
      mode: :save,
      auix: auix,
      layout: Map.get(auix, :layout_tree),
      resource_name: Map.get(auix, :resource_name),
      record: nil,
      rejected: rejected_keys(auix),
      entry_keys: [],
      read_only: :drop,
      in_entry: false,
      nested?: false,
      field_names: nil
    }

    placed = placed_fields(scope)
    warn_unplaced(params, placed, scope)
    warn_shared_renderer(params, placed, scope)
    filter(params, placed, scope)
  end

  @doc """
  Keeps the submitted values the form renders again while it validates.

  A value no input of its field renders is dropped, and so are a field the form only shows and an
  association or an embed the layout does not place. A plain field the layout does not place and
  a key that names no field of the resource are kept.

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
      in_entry: false,
      nested?: false,
      field_names: nil
    })
  end

  ## PRIVATE

  @spec filter(map(), map()) :: map()
  defp filter(params, scope), do: filter(params, placed_fields(scope), scope)

  @spec filter(map(), map(), map()) :: map()
  defp filter(params, placed, scope) do
    scope = %{scope | field_names: field_names(scope)}

    params
    |> Enum.reduce(%{}, fn {key, value}, acc ->
      keep(acc, key, value, Map.get(placed, key), scope)
    end)
    |> put_record_values(placed, scope)
  end

  @spec keep(map(), term(), term(), {atom(), Aurora.Uix.Field.t()} | nil, map()) :: map()
  # The form library reads these keys of its own as text, at any level.
  defp keep(acc, key, value, nil, _scope) when key in @form_library_keys do
    if is_binary(value), do: Map.put(acc, key, value), else: acc
  end

  # Inside a nested form the keys that start with `_` belong to the form library, which reads
  # them as text. The form type is left to the backend: it follows from the record the nested
  # form edits.
  defp keep(acc, "_" <> _rest = key, value, nil, %{nested?: true}) do
    if is_binary(value) and key != "_form_type", do: Map.put(acc, key, value), else: acc
  end

  # While the form validates, a key the layout does not place is kept: a renderer of the host's
  # own may write it. An association or an embed the layout does not place is not: the form did
  # not load it, and a changeset may not expect it there. The form library submits the primary
  # key of a nested record whether or not the layout places it, as a single value.
  defp keep(acc, key, value, nil, %{mode: :validate} = scope) do
    cond do
      key in key_names(scope) -> if scalar?(value), do: Map.put(acc, key, value), else: acc
      MapSet.member?(scope.field_names, key) -> acc
      unplaced_text?(scope, key, value) -> Map.put(acc, key, value)
      true -> acc
    end
  end

  defp keep(acc, "_" <> _rest = key, value, nil, _scope), do: Map.put(acc, key, value)

  defp keep(acc, key, value, nil, %{entry_keys: entry_keys}) do
    if key in entry_keys and scalar?(value), do: Map.put(acc, key, value), else: acc
  end

  # A renderer of the host's own writes the value in its own shape.
  defp keep(acc, key, value, {:offered, field}, scope) do
    with false <- as_sent?(field, scope),
         {:ok, kept_value} <- field_value(field, value, scope) do
      Map.put(acc, key, kept_value)
    else
      true ->
        if BasicHelpers.number_value?(field, value), do: Map.put(acc, key, value), else: acc

      :error ->
        acc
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
  # The hidden input an `embeds_many` field renders once its last entry is removed submits `""`.
  defp field_value(%{type: :embeds_many}, "", _scope), do: {:ok, []}

  defp field_value(%{type: :embeds_many} = field, value, scope) when is_map(value) do
    entry_scope = entry_scope(field, scope)

    entries =
      for {index, entry} <- value, is_map(entry), entry_index?(index), into: %{} do
        {index, filter(entry, entry_scope)}
      end

    # A map that leaves no entry is not an emptied list: saving it would remove every entry.
    if entries == %{} and value != %{},
      do: warn_entries(field, scope),
      else: {:ok, entries}
  end

  defp field_value(%{type: :embeds_many} = field, value, scope) when is_list(value) do
    entry_scope = entry_scope(field, scope)
    entries = for entry <- value, is_map(entry), do: filter(entry, entry_scope)

    if entries == [] and value != [], do: warn_entries(field, scope), else: {:ok, entries}
  end

  defp field_value(%{type: type} = field, value, scope)
       when type in [:embeds_one, :one_to_one_association] and is_map(value) do
    nested_scope = record_scope(field, scope)
    kept = filter(value, nested_scope)

    if nothing_to_write?(kept, nested_scope), do: :error, else: {:ok, kept}
  end

  defp field_value(%{type: type}, _value, _scope) when type in @nested_types, do: :error

  defp field_value(field, values, _scope) when is_list(values) do
    if several_values?(field) and Enum.all?(values, &field_text?(field, &1)),
      do: {:ok, values},
      else: :error
  end

  defp field_value(field, value, _scope) do
    if field_text?(field, value), do: {:ok, value}, else: :error
  end

  @spec field_text?(Aurora.Uix.Field.t(), term()) :: boolean()
  defp field_text?(field, value),
    do: single_value?(value) and BasicHelpers.input_text?(field, value, :form)

  # The entries of a list of nested forms are submitted under their position.
  @spec entry_index?(term()) :: boolean()
  defp entry_index?(index) when is_binary(index), do: index =~ ~r/\A\d{1,9}\z/
  defp entry_index?(_index), do: false

  # The fields an input submits a list for: a select of several values, a many-to-many, and a list
  # the default renderer only shows.
  @spec several_values?(Aurora.Uix.Field.t()) :: boolean()
  defp several_values?(%{type: :many_to_many_association}), do: true
  defp several_values?(%{html_type: :unimplemented}), do: true
  defp several_values?(%{html_type: :select, data: %{select: %{multiple: true}}}), do: true
  defp several_values?(_field), do: false

  # Entries a renderer of the host's own submits under names of its own are not the entries the
  # default rules read. The field is left as it is, and the log tells how to declare the renderer.
  @spec warn_entries(Aurora.Uix.Field.t(), map()) :: :error
  defp warn_entries(%{key: key}, %{mode: :save} = scope) do
    Logger.warning(fn ->
      "Aurora.Uix: the save of #{inspect(scope.resource_name)} left #{inspect(key)} as it is: " <>
        "none of its entries comes under its position (`0`, `1`, ...). Declare `edit_renderer:` " <>
        "for a renderer that writes the entries in a shape of its own."
    end)

    :error
  end

  defp warn_entries(_field, _scope), do: :error

  # A nested form that offers nothing for editing submits only read-only values. Where the parent
  # holds no nested record, writing what is left of them would create a blank one.
  @spec nothing_to_write?(map(), map()) :: boolean()
  defp nothing_to_write?(kept, %{mode: :save, record: nil, in_entry: false}) do
    kept
    |> Map.keys()
    |> Enum.all?(&(is_binary(&1) and String.starts_with?(&1, "_")))
  end

  defp nothing_to_write?(_kept, _scope), do: false

  # A value an input renders: text, a number, a boolean or nil, or a list of them where an entry
  # keeps what it submits.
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
        read_only: :drop,
        nested?: true
    }
  end

  defp nested_scope(_field, scope),
    do: %{
      scope
      | layout: nil,
        resource_name: nil,
        record: nil,
        entry_keys: [],
        read_only: :drop,
        nested?: true
    }

  # A one-to-one form hides the key that ties the child to its parent; an embed inherits the
  # fields the handler hides.
  @spec nested_rejected(Aurora.Uix.Field.t(), map()) :: [atom()]
  defp nested_rejected(%{type: :one_to_one_association, data: data}, %{mode: :save}),
    do: data |> Map.get(:related_key) |> List.wrap()

  defp nested_rejected(_field, scope), do: scope.rejected

  # The record a nested form edits gives its primary key and, on a save, the values of its
  # `readonly` inputs, which a browser submits; a backend may refuse a value the browser never
  # sends. A new nested record has neither.
  @spec put_record_values(map(), map(), map()) :: map()
  defp put_record_values(params, placed, %{record: %{} = record} = scope) do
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
        resolved = BasicHelpers.get_field(node, configurations, scope.resource_name),
        field = declared_for_form(resolved, Map.get(node, :config)),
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

  # While the form validates, every placed field keeps its value to render it again, except the
  # ones the form only shows: their value is the record's.
  # A `renderer:` the form layout sets on the field is declared for the form, as `edit_renderer:`
  # is: no other layout shares it.
  @spec declared_for_form(Aurora.Uix.Field.t(), term()) :: Aurora.Uix.Field.t()
  defp declared_for_form(%{edit_renderer: nil} = field, layout_options) do
    case layout_renderer(layout_options) do
      nil -> field
      renderer -> %{field | edit_renderer: renderer}
    end
  end

  defp declared_for_form(field, _layout_options), do: field

  @spec layout_renderer(term()) :: term()
  defp layout_renderer(%{renderer: renderer}), do: renderer
  defp layout_renderer(options) when is_list(options), do: options[:renderer]
  defp layout_renderer(_options), do: nil

  @spec offered?(Aurora.Uix.Field.t(), map()) :: boolean()
  defp offered?(field, %{mode: :validate} = scope), do: not displayed_read_only?(field, scope)

  defp offered?(field, scope) do
    Map.get(field, :readonly) != true and Map.get(field, :disabled) != true and
      Map.get(field, :omitted) != true and not BasicHelpers.upload_field?(field) and
      not displayed_read_only?(field, scope)
  end

  # The default renderer shows a value it has no input for, such as a list of scalars, read-only,
  # and renders one-to-many and many-to-one fields without inputs of the parent form. Only a
  # renderer of the host's own declared for the form renders inputs for them: one the other
  # layouts share may leave the form to the default renderer.
  @spec displayed_read_only?(Aurora.Uix.Field.t(), map()) :: boolean()
  defp displayed_read_only?(field, scope),
    do: shown_only_by_default?(field) and form_source(field, scope) != :form

  @spec shown_only_by_default?(Aurora.Uix.Field.t()) :: boolean()
  defp shown_only_by_default?(%{type: type}) when type in @read_only_types, do: true

  defp shown_only_by_default?(%{html_type: :unimplemented, type: type})
       when type not in @input_types,
       do: true

  # A many-to-many whose related resource the views module does not register renders nothing.
  defp shown_only_by_default?(%{type: :many_to_many_association, data: %{resource: nil}}),
    do: true

  defp shown_only_by_default?(_field), do: false

  # A value is saved as the client sends it only where a renderer of the host's own writes the
  # field's inputs in the form. A renderer the other layouts share does so for a field of one
  # input; a nested form, an association and a list the default renderer only shows keep the
  # default rules unless the renderer is declared for the form.
  @spec as_sent?(Aurora.Uix.Field.t(), map()) :: boolean()
  defp as_sent?(%{type: type} = field, scope) do
    case form_source(field, scope) do
      :form -> true
      :shared -> type not in @nested_types and not shown_only_by_default?(field)
      :default -> false
    end
  end

  @spec form_source(Aurora.Uix.Field.t(), map()) :: :form | :shared | :default
  defp form_source(field, scope) do
    tables =
      BasicHelpers.html_type_renderers(
        %{
          configurations: Map.get(scope.auix, :configurations, %{}),
          resource_name: scope.resource_name
        },
        :form
      )

    Renderers.form_source(field, tables)
  end

  # A control of the host's own, such as a named submit button, is dropped with no error: the log
  # names it. A read-only field is not reported, since a browser submits it on every save.
  @spec warn_unplaced(map(), map(), map()) :: :ok
  defp warn_unplaced(params, placed, scope) do
    rejected = Enum.map(scope.rejected, &Atom.to_string/1)

    dropped =
      for {key, _value} <- params,
          is_binary(key),
          not String.starts_with?(key, "_"),
          not is_map_key(placed, key),
          key not in rejected,
          do: binary_part(key, 0, min(byte_size(key), @logged_key_bytes))

    if dropped != [] do
      Logger.warning(fn ->
        "Aurora.Uix: the save of #{inspect(scope.resource_name)} dropped the submitted keys " <>
          "#{dropped |> Enum.sort() |> Enum.take(@logged_keys) |> inspect()}: the form layout " <>
          "offers no field with those names. A control of your own reaches the save when its " <>
          "name starts with `_`, such as `#{Map.get(scope.auix, :module, "form")}[_send_now]`."
      end)
    end

    :ok
  end

  # A renderer the layouts share does not make the form write a field the default renderer only
  # shows. Where the host's renderer does write it, the log tells how to declare that.
  @spec warn_shared_renderer(map(), map(), map()) :: :ok
  defp warn_shared_renderer(params, placed, scope) do
    dropped =
      for {key, {:read_only, field}} <- placed,
          is_map_key(params, key),
          shown_only_by_default?(field),
          form_source(field, scope) == :shared,
          do: key

    if dropped != [] do
      Logger.warning(fn ->
        "Aurora.Uix: the save of #{inspect(scope.resource_name)} dropped #{inspect(Enum.sort(dropped))}: " <>
          "the default renderer only shows these fields, and their renderer is shared with the " <>
          "other layouts. Declare `edit_renderer:` for a renderer that writes a field's inputs " <>
          "in the form."
      end)
    end

    :ok
  end

  # The names, as the client sends them, of the associations and embeds of the resource.
  @spec field_names(map()) :: MapSet.t(binary())
  defp field_names(%{resource_name: nil}), do: MapSet.new()

  defp field_names(scope) do
    case BasicHelpers.get_resource(scope.auix, scope.resource_name, [:resource_config, :fields]) do
      %{} = fields ->
        for {key, %{type: type}} <- fields,
            is_atom(key),
            type in @relation_types,
            into: MapSet.new(),
            do: Atom.to_string(key)

      _none ->
        MapSet.new()
    end
  end

  # A plain field the layout does not place reaches the backend's cast with the value it is sent.
  @spec unplaced_text?(map(), term(), term()) :: boolean()
  defp unplaced_text?(%{resource_name: nil}, _key, _value), do: true

  defp unplaced_text?(scope, key, value) do
    case BasicHelpers.get_resource(scope.auix, scope.resource_name, [:resource_config, :fields]) do
      %{} = fields ->
        Enum.all?(fields, fn {name, field} ->
          not is_atom(name) or Atom.to_string(name) != key or
            BasicHelpers.number_value?(field, value)
        end)

      _none ->
        true
    end
  end

  @spec key_names(map()) :: [binary()]
  defp key_names(scope),
    do: scope.resource_name |> primary_key(scope.auix) |> Enum.map(&Atom.to_string/1)

  @spec rejected_keys(map()) :: [atom()]
  defp rejected_keys(auix) do
    auix
    |> Map.get(:fields_to_reject)
    |> List.wrap()
    |> Enum.filter(&is_atom/1)
  end
end
