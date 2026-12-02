defmodule Aurora.Uix.Integration.Ash.FieldsParser do
  @moduledoc """
  Helper functions for converting Ash Framework types to Ecto types.

  Facilitates type mapping between Ash resources and Ecto schemas, enabling proper field
  type resolution for layout and form generation.

  ## Key Features

  - Comprehensive mapping of Ash types to Ecto-compatible types
  - Support for both parameterized Ash types and their EctoType variants
  - Fallback handling for unknown or custom types
  - Direct passthrough for native Ecto types
  - HTML5 input type mapping for form generation
  - Field metadata extraction for select/enum types
  - Automatic discovery and type-mapping of Ash **calculations** (from their declared return type) and **aggregates** (all nine kinds, via `Ash.Resource.Info.aggregate_type/2`); both are disabled in generated forms
  - Tells whether a schema is embedded-only (an embedded Ash resource)

  ## Key Constraints

  - Only handles parameterized Ash types in tuple format `{:parameterized, {type, opts}}`
  - Unknown parameterized types default to `:string`
  - Requires Ash Framework type structure
  - Calculations whose type cannot be predictably mapped are logged as errors; configure those fields explicitly via `auix_resource_metadata` to override the parsed type
  - Aggregates whose type cannot be resolved are logged as errors and degrade to `:string`
  - A `:list` aggregate carries its item's type and renders read-only (`html_type: :unimplemented`)
  """

  alias Ash.Resource.Info, as: AshResourceInfo
  alias Ash.Type.NewType, as: AshNewType

  alias Aurora.Uix.Field
  alias Aurora.Uix.Helpers.Common, as: CommonHelpers
  alias Aurora.Uix.Integration.FieldsParser, as: CommonFieldsParser
  alias Aurora.Uix.Resource

  require Logger

  @atom_types [Ash.Type.Atom, Ash.Type.Atom.EctoType]
  @multiple_atom_types [{:array, Ash.Type.Atom}, {:array, Ash.Type.Atom.EctoType}]
  @selectable_atom_types @atom_types ++ @multiple_atom_types

  @doc """
  Parses all attributes from an Ash resource into Field structs.

  Extracts field metadata from the resource and converts each attribute into a structured
  Field configuration with type information and display attributes.

  ## Parameters

  - `resource_schema` (module() | nil) - The Ash resource module to parse fields from.
  - `resource_name` (atom()) - The identifier for the resource.

  ## Returns

  list(Field.t()) - List of configured field structs, or empty list if schema is nil.
  """
  @spec parse_fields(module() | nil, atom()) :: list(Field.t())
  def parse_fields(nil, _resource_name), do: []

  def parse_fields(resource_schema, resource_name) do
    Code.ensure_compiled(resource_schema)

    elements =
      AshResourceInfo.attributes(resource_schema) ++
        AshResourceInfo.calculations(resource_schema) ++
        AshResourceInfo.aggregates(resource_schema)

    all_elements = Map.new(elements, &{&1.name, &1})

    elements
    |> Enum.map(& &1.name)
    |> Enum.uniq()
    |> Enum.map(&parse_field(resource_schema, resource_name, &1, all_elements))
    |> List.flatten()
  end

  @doc """
  Parses a single field from an Ash resource into a Field struct.

  Generates a field configuration including display attributes, HTML input types,
  validation constraints, and association metadata.

  ## Parameters

  - `resource_schema` (module()) - The schema module for the resource.
  - `resource_name` (atom()) - The name of the resource this field belongs to.
  - `schema_field_key` (atom() | {atom(), term()}) - The field identifier or tuple with type.
  - `attributes` (map()) - Map of attributes with their specifications.

  ## Returns

  Field.t() - A fully configured field struct.
  """
  @spec parse_field(module(), atom(), atom() | {atom(), term()}, map()) :: Field.t()
  def parse_field(
        resource_schema,
        resource_name,
        schema_field_key,
        attributes \\ %{}
      ) do
    {field_key, type} =
      case schema_field_key do
        {field_key, type} ->
          {field_key, type}

        field_key ->
          {field_key, get_in(attributes, [field_key, Access.key!(:type)]) || :undefined}
      end

    association_or_embed = AshResourceInfo.relationship(resource_schema, field_key)

    embedded? = embedded_resource?(type)

    attribute =
      attributes
      |> Map.get(field_key, Field.new(%{type: type}))
      |> map_from_struct()
      |> Map.merge(%{
        resource_schema: resource_schema,
        embedded?: embedded?,
        association_or_embed: association_or_embed
      })

    resource_schema_string =
      resource_schema |> to_string() |> String.replace_leading("Elixir\.", "")

    attrs =
      %{
        resource_schema: resource_schema_string,
        resource: resource_name,
        key: field_key,
        select: select_options(attribute)
      }
      |> set(&field_type/2, :type, attribute)
      |> set(&field_html_type/2, :html_type, attribute)
      |> set(&field_label/2, :label, attribute)
      |> set(&field_placeholder/2, :placeholder, attribute)
      |> set(&field_length/2, :length, attribute)
      |> set(&field_precision/2, :precision, attribute)
      |> set(&field_scale/2, :scale, attribute)
      |> set(&field_disabled/2, :disabled, attribute)
      |> set(&field_omitted/2, :omitted, attribute)
      |> set(&field_hidden/2, :hidden, attribute)
      |> set(&field_filterable/2, :filterable?, attribute)
      |> set(&field_sortable/2, :sortable?, attribute)
      |> set(&field_data/2, :data, attribute)

    attrs
    |> Map.drop([:resource_schema, :select])
    |> Field.new()
  end

  @doc """
  Parses all relationships from an Ash resource.

  Iterates through resource relationships and converts each into a Field struct with
  proper relationship metadata and type information.

  ## Parameters

  - `resource_schema` (module()) - The schema module containing relationships.
  - `resource_name` (atom()) - The name of the resource.
  - `resources` (list(Resource.t())) - List of available resources for reference lookup.
  - `fields` (list(Field.t())) - Existing fields list to prepend associations to.

  ## Returns

  list(Field.t()) - Updated list with relationship fields added.
  """
  @spec parse_associations(module(), atom(), list(Resource.t()), list(Field.t())) ::
          list(Field.t())
  def parse_associations(resource_schema, resource_name, resources, fields) do
    associations = AshResourceInfo.relationships(resource_schema)

    Enum.reduce(
      associations,
      Enum.reverse(fields),
      &parse_association(resource_schema, resource_name, resources, &1, &2)
    )
  end

  @doc """
  Processes embedded resources from an Ash resource schema.

  Recursively discovers and configures embedded resources from the parent resource,
  creating new resource configurations for each embedded field found.

  ## Parameters

  - `parent_resource` ({atom(), module(), atom()}) - Tuple containing parent resource name,
  schema module, and type.
  - `result` (list(Resource.t())) - Accumulator list of resource configurations.

  ## Returns

  list(Resource.t()) - Updated list with embedded resource configurations added.

  ## Examples

      iex> embedded_resource({:users, MyApp.User, :ash}, [])
      [%Resource{name: :users__profile, ...}]
  """
  @spec embedded_resource({atom(), module(), atom()}, list(Resource.t())) :: list(Resource.t())
  def embedded_resource({_parent_name, schema_module, _type} = parent_resource, result) do
    schema_module
    |> AshResourceInfo.attributes()
    |> Enum.filter(&embedded_resource?/1)
    |> Enum.reduce(result, &embedded_resource_config(parent_resource, &1, &2))
  end

  @doc """
  Tells whether a schema is embedded-only: an Ash resource with the embedded data layer.

  ## Parameters

  - `schema` (module()) - The schema module of a resource.

  ## Returns

  boolean() - `true` for an embedded Ash resource; `false` for any other resource and for a
  module that is not an Ash resource.
  """
  @spec embedded_schema?(module()) :: boolean()
  def embedded_schema?(schema),
    do: AshResourceInfo.resource?(schema) and AshResourceInfo.embedded?(schema)

  ## PRIVATE

  # Converts a resource relationship into a Field struct.
  @spec parse_association(module(), atom(), list(Resource.t()), struct(), list(Field.t())) ::
          list(Field.t())
  defp parse_association(
         schema,
         resource_name,
         resources,
         association,
         fields
       ) do
    association_field =
      Field.new(
        key: association.name,
        type: field_type(nil, association),
        html_type: field_html_type(nil, association),
        length: 0,
        filterable?: false,
        sortable?: false,
        data:
          Map.put(
            field_data(%{resource_schema: schema}, association),
            :resource,
            field_resource(association, resources)
          ),
        resource: resource_name
      )

    [association_field | fields]
  end

  @spec map_from_struct(map()) :: map()
  defp map_from_struct(struct) when is_struct(struct) do
    struct
    |> Map.from_struct()
    |> Map.put(:__struct__, struct.__struct__)
    |> generated_types()
  end

  defp map_from_struct(map), do: map

  @spec generated_types(map()) :: map()
  defp generated_types(%{__struct__: struct_type} = map)
       when struct_type in [Ash.Resource.Aggregate, Ash.Resource.Calculation] do
    Map.put(map, :generated_type, struct_type)
  end

  defp generated_types(map), do: map

  # Converts an Ash type to its corresponding Ecto type.
  @spec field_type(map() | nil, map()) :: atom()
  # Every enum flavour stores strings; cardinality travels in `data.select.multiple`.
  defp field_type(%{select: {_opts, _multiple?}}, _attribute), do: :string

  defp field_type(_attrs, %{type: type})
       when type in [
              Ash.Type.Atom,
              Ash.Type.Atom.EctoType,
              Ash.Type.String,
              Ash.Type.String.EctoType,
              Ash.Type.CiString,
              Ash.Type.CiString.EctoType,
              Ash.Type.DurationName,
              Ash.Type.DurationName.EctoType
            ],
       do: :string

  defp field_type(_attrs, %{type: type})
       when type in [Ash.Type.UUID, Ash.Type.UUID.EctoType, Ash.Type.UUIDv7],
       do: :binary_id

  defp field_type(_attrs, %{type: type})
       when type in [
              Ash.Type.Integer,
              Ash.Type.Integer.EctoType
            ],
       do: :integer

  defp field_type(_attrs, %{type: type})
       when type in [Ash.Type.Float, Ash.Type.Float.EctoType],
       do: :float

  defp field_type(_attrs, %{type: type})
       when type in [Ash.Type.Decimal, Ash.Type.Decimal.EctoType],
       do: :decimal

  defp field_type(_attrs, %{type: type})
       when type in [Ash.Type.Boolean, Ash.Type.Boolean.EctoType, :boolean],
       do: :boolean

  defp field_type(_attrs, %{type: type})
       when type in [Ash.Type.Date, Ash.Type.Date.EctoType],
       do: :date

  defp field_type(_attrs, %{type: type})
       when type in [Ash.Type.TimeUsec, Ash.Type.TimeUsec.EctoType],
       do: :time_usec

  defp field_type(_attrs, %{type: type})
       when type in [Ash.Type.Time, Ash.Type.Time.EctoType],
       do: :time

  defp field_type(_attrs, %{type: type})
       when type in [
              Ash.Type.DateTime,
              Ash.Type.DateTime.EctoType,
              Ash.Type.UtcDatetime,
              Ash.Type.UtcDatetime.EctoType
            ],
       do: :utc_datetime

  defp field_type(_attrs, %{type: type})
       when type in [
              Ash.Type.UtcDatetimeUsec,
              Ash.Type.UtcDatetimeUsec.EctoType
            ],
       do: :utc_datetime_usec

  defp field_type(_attrs, %{type: type})
       when type in [
              Ash.Type.NaiveDatetime,
              Ash.Type.NaiveDatetime.EctoType
            ],
       do: :naive_datetime

  defp field_type(_attrs, %{type: type})
       when type in [Ash.Type.Binary, Ash.Type.Binary.EctoType],
       do: :binary

  defp field_type(_attrs, %{type: type})
       when type in [
              Ash.Type.UrlEncodedBinary,
              Ash.Type.UrlEncodedBinary.EctoType
            ],
       do: :binary

  defp field_type(_attrs, %{type: type})
       when type in [
              Ash.Type.Map,
              Ash.Type.Map.EctoType,
              Ash.Type.Keyword,
              Ash.Type.Keyword.EctoType,
              Ash.Type.Term,
              Ash.Type.Term.EctoType,
              Ash.Type.Tuple,
              Ash.Type.Tuple.EctoType,
              Ash.Type.Struct,
              Ash.Type.Struct.EctoType,
              Ash.Type.Union,
              Ash.Type.Union.EctoType
            ],
       do: :map

  defp field_type(_attrs, %{type: Ash.Type.Duration}), do: :duration

  # Fallback for other parameterized types
  defp field_type(_attrs, %{type: {:array, _type}, embedded?: true}), do: :embeds_many

  defp field_type(_attrs, %{embedded?: true}), do: :embeds_one

  # A scalar array carries its item's type; the `{:array, _}` tuple must not leak downstream.
  defp field_type(attrs, %{type: {:array, item_type}} = attribute),
    do: field_type(attrs, %{attribute | type: item_type})

  defp field_type(nil, %Ash.Resource.Relationships.BelongsTo{}), do: :many_to_one_association
  defp field_type(nil, %Ash.Resource.Relationships.HasMany{}), do: :one_to_many_association
  defp field_type(nil, %Ash.Resource.Relationships.HasOne{}), do: :one_to_one_association

  defp field_type(nil, %Ash.Resource.Relationships.ManyToMany{}),
    do: :many_to_many_association

  # Aggregate types come from Ash. Must precede the `%{type: type}` catch-all.
  defp field_type(attrs, %{__struct__: Ash.Resource.Aggregate} = aggregate) do
    case aggregate_type(aggregate) do
      nil ->
        Logger.error(
          "Aggregate ':#{aggregate.name}' of '#{inspect(aggregate.resource_schema)}' has no type Ash can resolve, defaulting to ':string'"
        )

        :string

      type ->
        field_type(attrs, %{type: resolve_generated_type(type)})
    end
  end

  # Direct type passthrough
  defp field_type(_attrs, %{type: type} = element) do
    Logger.error(
      "This element could not be parsed by #{__MODULE__}: #{inspect(element, pretty: true)}"
    )

    type
  end

  # Maps an Ash type to an HTML input type for form rendering.
  @spec field_html_type(map() | nil, map()) :: atom()
  defp field_html_type(%{select: {_opts, _multiple?}}, _attribute), do: :select

  # An atom without enum markers has no option list to render, so it degrades to a text input.
  # `field_data/2` marks it, and `auix_create_ui` warns when a form can write it.
  defp field_html_type(_attrs, %{type: resource_type})
       when resource_type in @selectable_atom_types,
       do: :text

  defp field_html_type(_attrs, %{embedded?: true}), do: :unimplemented

  # A scalar array has no single-value input that could round-trip it, so it renders read-only.
  defp field_html_type(_attrs, %{type: {:array, _item_type}}), do: :unimplemented

  # A `:list` aggregate is list-valued, so it renders read-only like any scalar array. The clause
  # above cannot match it: the aggregate itself carries `type: nil`.
  defp field_html_type(_attrs, %{__struct__: Ash.Resource.Aggregate, kind: :list}),
    do: :unimplemented

  defp field_html_type(nil, %Ash.Resource.Relationships.BelongsTo{}), do: :unimplemented
  defp field_html_type(nil, %Ash.Resource.Relationships.HasMany{}), do: :unimplemented
  defp field_html_type(nil, %Ash.Resource.Relationships.HasOne{}), do: :unimplemented

  # A many_to_many renders as a multi-select of the related records.
  defp field_html_type(nil, %Ash.Resource.Relationships.ManyToMany{}), do: :select

  defp field_html_type(%{type: ecto_type}, %{association_or_embed: association_or_embed}),
    do: CommonFieldsParser.field_html_type(ecto_type, association_or_embed)

  # Formats a display label from a field name, capitalizes and replaces underscores.
  @spec field_label(map(), map()) :: binary()
  defp field_label(%{key: name, resource: resource_name}, %{embedded?: true}) do
    resource_name
    |> field_embedded_resource(name)
    |> CommonHelpers.capitalize()
  end

  defp field_label(%{key: name, resource: resource_name}, %{
         association_or_embed: association_or_embed
       }),
       do: CommonFieldsParser.field_label(name, resource_name, association_or_embed)

  # Determines default placeholder text for a field based on its type.
  @spec field_placeholder(map(), map()) :: binary()
  defp field_placeholder(%{html_type: :select}, _attribute), do: ""

  defp field_placeholder(%{key: name, type: ecto_type}, _attribute),
    do: CommonFieldsParser.field_placeholder(name, ecto_type)

  # Determines the display length for an Ash field based on its type.
  @spec field_length(map() | nil, map()) :: integer()
  defp field_length(%{select: {opts, _multiple?}}, _attribute) do
    opts
    |> Enum.map(fn {_label, value} -> value |> to_string() |> String.length() end)
    |> Enum.max()
  end

  defp field_length(%{type: :binary_id}, _attribute), do: 36

  defp field_length(nil, %Ash.Resource.Relationships.BelongsTo{}), do: 0
  defp field_length(nil, %Ash.Resource.Relationships.HasMany{}), do: 0
  defp field_length(nil, %Ash.Resource.Relationships.HasOne{}), do: 0
  defp field_length(nil, %Ash.Resource.Relationships.ManyToMany{}), do: 0

  defp field_length(%{type: ecto_type}, _attribute),
    do: CommonFieldsParser.field_length(ecto_type)

  # Gets the numeric precision for Ash number fields.
  @spec field_precision(map(), map()) :: integer()
  defp field_precision(%{type: ecto_type}, _attribute),
    do: CommonFieldsParser.field_precision(ecto_type)

  # Gets the numeric scale for Ash decimal/float fields.
  @spec field_scale(map(), map()) :: integer()
  defp field_scale(%{type: ecto_type}, _attribute), do: CommonFieldsParser.field_scale(ecto_type)

  # Checks if a field should be disabled by default
  @spec field_disabled(map(), map()) :: boolean()
  defp field_disabled(_attrs, %{generated_type: _generated_type}), do: true
  defp field_disabled(%{key: key}, _attribute), do: CommonFieldsParser.field_disabled(key)

  # Checks if a field should be omitted from forms
  @spec field_omitted(map(), map()) :: boolean()
  defp field_omitted(%{key: key}, _attribute), do: CommonFieldsParser.field_omitted(key)

  # Determines if a field should be hidden from display
  @spec field_hidden(map(), map()) :: boolean()
  defp field_hidden(%{key: key}, _attribute), do: CommonFieldsParser.field_hidden(key)

  # Determines if a field should be filterable in queries.
  # Multi-value selects and scalar arrays are excluded: the filter strip renders a single-value
  # input, which is a query-time error against an array column.
  @spec field_filterable(map(), map()) :: boolean()
  defp field_filterable(%{select: {_opts, true}}, _attribute), do: false

  defp field_filterable(_attrs, %{type: {:array, _item_type}, embedded?: false}), do: false

  defp field_filterable(%{type: ecto_type}, _attribute),
    do: CommonFieldsParser.field_filterable(ecto_type)

  # Determines if the index column header may sort by the field. An embedded resource is checked
  # first: `Ash.Resource.Info.sortable?/3` treats a single embedded type as sortable.
  @spec field_sortable(map(), map()) :: boolean()
  defp field_sortable(_attrs, %{embedded?: true}), do: false

  defp field_sortable(%{key: key}, %{resource_schema: resource_schema}),
    do: AshResourceInfo.sortable?(resource_schema, key)

  # Extracts metadata for Ash field types
  @spec field_data(map(), map()) :: map()
  defp field_data(_attrs, %{generated_type: _generated_type}), do: %{generated: true}

  defp field_data(%{select: {opts, multiple?}}, _attribute),
    do: %{select: %{opts: opts, multiple: multiple?}}

  # A calculation or an aggregate never gets here: the generated clause above takes it.
  defp field_data(_attrs, %{type: resource_type}) when resource_type in @selectable_atom_types,
    do: %{unconstrained_atom: true}

  defp field_data(attrs, %{type: {:array, related_schema}, embedded?: true} = attribute),
    do: field_data(attrs, Map.put(attribute, :type, related_schema))

  defp field_data(_attrs, %Ash.Resource.Relationships.BelongsTo{
         destination_attribute: related_key,
         destination: related_schema,
         source_attribute: owner_key
       }) do
    %{
      owner_key: owner_key,
      related: related_schema,
      related_key: related_key
    }
  end

  defp field_data(_attrs, %Ash.Resource.Relationships.HasMany{
         destination_attribute: related_key,
         destination: related_schema,
         source_attribute: owner_key
       }) do
    %{
      owner_key: owner_key,
      related: related_schema,
      related_key: related_key
    }
  end

  defp field_data(_attrs, %Ash.Resource.Relationships.HasOne{
         destination_attribute: related_key,
         destination: related_schema,
         source_attribute: owner_key
       }) do
    %{
      owner_key: owner_key,
      related: related_schema,
      related_key: related_key
    }
  end

  # The linkage lives on the join resource, so the join attributes are carried separately.
  defp field_data(_attrs, %Ash.Resource.Relationships.ManyToMany{
         destination_attribute: related_key,
         destination: related_schema,
         source_attribute: owner_key,
         through: join_through,
         source_attribute_on_join_resource: join_owner_key,
         destination_attribute_on_join_resource: join_related_key
       }) do
    %{
      owner_key: owner_key,
      related: related_schema,
      related_key: related_key,
      join_through: join_through,
      join_keys: %{
        owner: {join_owner_key, owner_key},
        related: {join_related_key, related_key}
      }
    }
  end

  defp field_data(%{resource: parent_resource_name}, %{
         type: related_schema,
         name: related_field,
         resource_schema: parent_schema,
         embedded?: true
       }) do
    %{
      owner: parent_schema,
      resource: field_embedded_resource(parent_resource_name, related_field),
      related: related_schema
    }
  end

  defp field_data(
         %{
           key: field_key,
           resource: resource_name,
           type: ecto_type
         },
         %{
           resource_schema: resource_schema,
           association_or_embed: association_or_embed
         }
       ),
       do:
         CommonFieldsParser.field_data(
           resource_schema,
           field_key,
           association_or_embed,
           resource_name,
           ecto_type
         )

  # Describes an attribute as a select -- `{options, multiple?}` -- or nil when it is not one.
  # Order matters: a module enum carries empty constraints, so its behaviour is checked first, and a
  # NewType's own `one_of` wins over the subtype it wraps.
  @spec select_options(map()) :: {list(), boolean()} | nil
  defp select_options(%{type: {:array, item_type}, constraints: constraints} = attribute)
       when is_list(constraints) do
    item_attribute =
      Map.merge(attribute, %{type: item_type, constraints: Keyword.get(constraints, :items, [])})

    case select_options(item_attribute) do
      {opts, _multiple?} -> {opts, true}
      nil -> nil
    end
  end

  defp select_options(%{type: type, constraints: constraints} = attribute)
       when is_list(constraints) do
    cond do
      enum_module?(type) ->
        {AshPhoenix.AshEnum.options_for_select(type), false}

      Keyword.has_key?(constraints, :one_of) ->
        {Enum.map(constraints[:one_of], &{CommonHelpers.capitalize(&1), &1}), false}

      AshNewType.new_type?(type) ->
        select_options(%{attribute | type: AshNewType.subtype_of(type)})

      true ->
        nil
    end
  end

  defp select_options(_attribute), do: nil

  # Resolves an aggregate's type through Ash, falling back to the type declared on the entity --
  # a `:custom` aggregate carries its own and makes `aggregate_type/2` fail. Returns nil when
  # neither source knows, which is the caller's cue to degrade.
  @spec aggregate_type(map()) :: term()
  defp aggregate_type(%{name: name, type: declared_type, resource_schema: resource_schema}) do
    case AshResourceInfo.aggregate_type(resource_schema, name) do
      {:ok, type} -> type || declared_type
      _error -> declared_type
    end
  end

  # Normalizes a generated field's type into one the `field_type/2` clauses match: Ash short names
  # (`:avg` yields `:float`) to modules, and enums/NewTypes to their stored scalar.
  @spec resolve_generated_type(term()) :: term()
  defp resolve_generated_type({:array, item_type}),
    do: {:array, resolve_generated_type(item_type)}

  defp resolve_generated_type(type) do
    type = Ash.Type.get_type(type)

    cond do
      enum_module?(type) -> Ash.Type.String
      AshNewType.new_type?(type) -> resolve_generated_type(AshNewType.subtype_of(type))
      true -> type
    end
  end

  # `use Ash.Type.Enum` keeps its values on the module, so it is recognised by its behaviour.
  @spec enum_module?(term()) :: boolean()
  defp enum_module?(type) when is_atom(type) and not is_nil(type),
    do: Code.ensure_loaded?(type) and function_exported?(type, :values, 0)

  defp enum_module?(_type), do: false

  # Generates a unique resource identifier for embedded fields
  @spec field_embedded_resource(atom(), map() | atom()) :: atom()
  # Resource name is built from compile-time metadata, not request input.
  # sobelow_skip ["DOS.StringToAtom"]
  defp field_embedded_resource(parent_resource_name, field) do
    String.to_atom("#{parent_resource_name}__#{field}")
  end

  # Finds matching resource for a relationship by comparing schema modules.
  @spec field_resource(map(), list(Resource.t())) :: atom() | nil
  defp field_resource(association, resources) do
    resources
    |> Enum.find({nil, nil}, fn {_resource_name, resource} ->
      resource.schema == association.destination
    end)
    |> elem(0)
  end

  ## PRIVATE

  # Creates a resource configuration for an embedded field.
  @spec embedded_resource_config({atom(), module(), atom()}, map(), list(Resource.t())) ::
          list(Resource.t())
  defp embedded_resource_config(
         {parent_resource_name, _schema_module, type},
         %{type: resource_type, name: field},
         result
       ) do
    resource_name = field_embedded_resource(parent_resource_name, field)

    embed_schema =
      case resource_type do
        {:array, child_schema} -> child_schema
        child_schema when is_atom(child_schema) -> child_schema
      end

    [
      %Resource{name: resource_name, type: type, schema: embed_schema}
      | result
    ]
  end

  # Checks if a type represents an embedded Ash resource.
  @spec embedded_resource?(term()) :: boolean()
  defp embedded_resource?({:array, {:parameterized, {child_resource, _opts}}}),
    do: embedded_resource?(child_resource)

  defp embedded_resource?({:parameterized, {child_resource, _opts}}),
    do: embedded_resource?(child_resource)

  defp embedded_resource?(%{type: {:array, child_resource}}),
    do: embedded_resource?(child_resource)

  defp embedded_resource?(%{type: child_resource}),
    do: embedded_resource?(child_resource)

  defp embedded_resource?(child_resource) do
    child_resource_no_ecto = remove_ecto_type(child_resource)

    AshResourceInfo.resource?(child_resource_no_ecto) and
      AshResourceInfo.embedded?(child_resource_no_ecto)
  end

  # Removes ".EctoType" suffix from Ash module names.
  @spec remove_ecto_type(atom() | {atom(), module()}) :: atom()
  defp remove_ecto_type({:array, resource_schema}), do: remove_ecto_type(resource_schema)

  # Rebuilds an Ash schema module name from compile-time introspection.
  # sobelow_skip ["DOS.ModuleConcat"]
  defp remove_ecto_type(resource_schema) do
    # An Ash short name such as `:string` loads as an Erlang module but has no Elixir path to split.
    with {:module, _} <- Code.ensure_loaded(resource_schema),
         "Elixir." <> _ <- to_string(resource_schema) do
      resource_schema
      |> Module.split()
      |> Enum.reverse()
      |> maybe_remove_ecto_type()
      |> Enum.reverse()
      |> Module.concat()
    else
      _not_an_elixir_module -> resource_schema
    end
  end

  # Helper to conditionally remove "EctoType" from module path list.
  @spec maybe_remove_ecto_type(list(binary())) :: list(binary())
  defp maybe_remove_ecto_type(["EctoType" | rest]), do: rest
  defp maybe_remove_ecto_type(list), do: list

  # Applies a function to attrs and attribute, storing result in attrs at attr_key.
  @spec set(map(), function(), atom(), map()) :: map()
  defp set(attrs, function, attr_key, attribute) do
    attrs
    |> function.(attribute)
    |> then(&Map.put(attrs, attr_key, &1))
  end
end
