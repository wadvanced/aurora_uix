defmodule Aurora.Uix.Templates.Basic.Renderers.OneToMany do
  @moduledoc """
  Renders one-to-many association fields in Phoenix LiveView templates for Aurora UIX.

  ## Key Features

  - Displays and manages collections of associated records
  - Lists the related records in a table, honouring the field's `order_by` and `where` options
  - Supports actions for each record (show, edit, delete)
  - Links to create new associated records
  - Enables filtering and relationship management
  - Integrates with Aurora UIX context and helpers
  """

  use Aurora.Uix.CoreComponentsImporter
  use Aurora.Uix.GettextResolver
  import Aurora.Uix.Templates.Basic.Components
  import Aurora.Uix.Integration.Crud

  alias Aurora.Uix.Templates.Basic.Actions.OneToMany, as: OneToManyActions
  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers
  alias Phoenix.HTML.Safe

  @doc """
  Renders a one-to-many association field.

  ## Parameters
  - `assigns` (map()) - LiveView assigns containing:
    * `:field` (map()) - Field configuration with association details.
    * `:auix` (map()) - Aurora UIX context and configuration.

  ## Returns
  Phoenix.LiveView.Rendered.t() - Rendered one-to-many association component.
  """
  @spec render(map()) :: Phoenix.LiveView.Rendered.t()
  def render(%{field: %{type: :one_to_many_association, data: %{resource: nil}}} = assigns) do
    ~H"""
    """
  end

  def render(
        %{
          field: %{type: :one_to_many_association, data: data} = field,
          auix: %{layout_tree: layout_tree, uri_path: uri_path} = auix
        } = assigns
      ) do
    parsed_opts = get_in(auix.configurations, [auix.resource_name, :parsed_opts])

    related_fields =
      field
      |> get_association_fields(auix.configurations)
      |> Enum.reject(&(&1.key == auix.resource_name))

    related_parsed_opts =
      auix.configurations
      |> get_in([data.resource, :parsed_opts])
      |> set_related_uri_path(parsed_opts, uri_path)
      |> set_related_new_link()

    related_resource_config =
      get_in(auix.configurations, [data.resource, :resource_config])

    related_class =
      "auix-one-to-many-container"

    assigns =
      assigns
      |> put_in([:auix, :association], %{})
      |> put_in([:auix, :association, :related_parsed_opts], related_parsed_opts)
      |> put_in([:auix, :association, :related_resource_config], related_resource_config)
      |> put_in([:auix, :association, :related_class], related_class)
      |> put_in([:auix, :association, :related_fields], related_fields)
      |> put_in([:auix, :association, :related_key], field.data.related_key)
      |> put_in([:auix, :association, :owner_key], field.data.owner_key)
      |> put_in([:auix, :association, :parsed_opts], parsed_opts)
      |> put_in([:auix, :association, :field_key], field.key)
      |> put_in([:auix, :layout_tree, :opts], Map.get(layout_tree, :opts, []))
      |> OneToManyActions.set_actions()
      |> apply_options()

    ~H"""
    <div class="auix-one-to-many-field" name={"auix-one_to_many-#{@auix.association.parsed_opts.module}"}>
      <div class="auix-one-to-many-header">
        <.label for={"auix-one_to_many-#{@auix.association.parsed_opts.module}__#{@field.key}-#{@auix.layout_type}"}>{"#{@auix.association.related_parsed_opts.title} Items"}
            <div name="auix-one_to_many-header-actions" class="auix-one-to-many-header-actions">
              <%= for %{function_component: action} <- @auix.one_to_many_header_actions do %>
                {action.(%{auix: @auix, field: @field})}
              <% end %>
            </div>
        </.label>
      </div>
      <div id={"auix-one_to_many-#{@auix.association.parsed_opts.module}__#{@field.key}-#{@auix.layout_type}"} class={@auix.association.related_class}>
        <.auix_items
          id={"#{@auix.association.parsed_opts.module}__#{@field.key}-#{@auix.layout_type}"}
          first_column_not_checkbox?={true}    
          auix={%{filters: %{}, source_key: @auix.source_key,
            layout_options: %{pagination_disabled?: false, infinite_scroll_items_load: nil}}}
          streams={get_in(@auix, [:entity, Access.key!(@field.key)])}
        >
          <:col :let={entity} :for={related_field <- @auix.association.related_fields} label={dt(related_field.label)} field={related_field}>
            {display_value(entity, related_field.key)}
          </:col>
          <:action :let={entity} :for={%{function_component: action} <- @auix.one_to_many_row_actions}>
              {action.(%{auix: Map.put(@auix, :row_info, {BasicHelpers.primary_key_value(entity, @auix.primary_key), entity})})}
          </:action>
        </.auix_items>
      </div>
      <div class="auix-one-to-many-footer">
        <div class="auix-one-to-many-footer-actions" name="auix-one_to_many-footer_actions">
          <%= for %{function_component: action} <- @auix.one_to_many_footer_actions do %>
            {action.(%{auix: @auix, field: @field})}
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  # Gets field configurations for associations from the resource configurations
  # Maps field paths to their display configurations
  @spec get_association_fields(map(), map()) :: list(map())
  defp get_association_fields(field, configurations) do
    configurations
    |> get_in([field.data.resource, :layout_trees, :index, :inner_elements])
    |> Enum.filter(&(&1.tag == :field))
    |> Enum.map(fn path_field ->
      path_field
      |> BasicHelpers.get_field(configurations, field.data.resource)
      |> then(&%{label: &1.label, key: &1.key, type: &1.type})
    end)
  end

  @spec apply_options(map()) :: map()
  defp apply_options(%{auix: %{layout_tree: %{opts: opts}}} = assigns) do
    opts
    |> Enum.reduce(assigns, &apply_option(&2, &1))
    |> maybe_apply_where()
  end

  @spec apply_option(map(), tuple()) :: map()
  defp apply_option(
         %{auix: %{association: association}} = assigns,
         {option_key, _option_value} = option
       )
       when option_key in [:order_by, :where] do
    association
    |> Map.get(:query_opts, [])
    |> then(&put_in(assigns, [:auix, :association, :query_opts], [option | &1]))
  end

  defp apply_option(assigns, _opt), do: assigns

  @doc """
  Builds the `where` of the rows of a one-to-many list: the parent's owner key values on the
  child's related keys, followed by `custom_where`.

  ## Parameters
  - `parent` (struct() | nil) - The parent record.
  - `owner_key` (atom() | list()) - The parent's fields the children refer to.
  - `related_key` (atom() | list()) - The child's fields that hold the parent's values.
  - `custom_where` (term() | nil) - The `where` of the layout field.

  ## Returns
  list() - The conditions, or `[]` when the parent has no value for its owner key.
  """
  @spec rows_where(struct() | nil, atom() | list(), atom() | list(), term() | nil) :: list()
  def rows_where(nil, _owner_key, _related_key, _custom_where), do: []

  def rows_where(parent, owner_key, related_key, custom_where) do
    owner_values = owner_key |> List.wrap() |> Enum.map(&Map.get(parent, &1))

    key_where =
      if Enum.any?(owner_values, &is_nil/1),
        do: [],
        else: merge_keys(owner_values, related_key)

    if key_where == [], do: [], else: merge_custom_where(key_where, custom_where)
  end

  @spec maybe_apply_where(map()) :: map()
  defp maybe_apply_where(
         %{auix: %{association: association, entity: entity}, field: field} = assigns
       ) do
    {field_where, query_opts} = association |> Map.get(:query_opts, []) |> Keyword.pop(:where)
    custom_where = child_where(assigns.auix, field, field_where)

    # A field without options keeps the rows its record was loaded with, unless the child
    # resource's own views list with a `where`.
    where =
      if custom_where == [] and not is_map_key(association, :query_opts),
        do: [],
        else: rows_where(entity, association.owner_key, association.related_key, custom_where)

    case where do
      [] ->
        assigns

      where ->
        list_function = association.related_parsed_opts.list_function
        socket_opts = BasicHelpers.backend_socket_opts(assigns, list_function)

        list_function
        |> apply_list_function([{:where, where} | query_opts] ++ socket_opts)
        |> BasicHelpers.list_entries()
        |> then(&put_in(assigns, [:auix, :entity, Access.key!(field.key)], &1))
    end
  end

  defp maybe_apply_where(assigns), do: assigns

  @doc """
  Adds the `where` the child resource's own views list with to the `where` of the field, so the
  list shows no child those views would refuse to open.

  ## Parameters
  - `auix` (map()) - The parent `auix`, with `configurations`.
  - `field` (map()) - The one-to-many field.
  - `field_where` (term() | nil) - The `where` of the layout field.

  ## Returns
  list() - The conditions.
  """
  @spec child_where(map(), map(), term() | nil) :: list()
  def child_where(auix, %{data: %{resource: resource}}, field_where) do
    auix
    |> Map.get(:configurations, %{})
    |> BasicHelpers.resource_where(resource)
    |> merge_custom_where(field_where)
  end

  def child_where(_auix, _field, field_where), do: merge_custom_where([], field_where)

  @spec merge_custom_where(list(), term() | nil) :: list()
  defp merge_custom_where(related_where, nil), do: related_where
  defp merge_custom_where(related_where, []), do: related_where

  defp merge_custom_where(related_where, custom_where) when is_list(custom_where) do
    custom_where
    |> Enum.reduce(related_where, &[&1 | &2])
    |> Enum.reverse()
  end

  defp merge_custom_where(related_where, custom_where) do
    Enum.reverse([custom_where | related_where])
  end

  @spec merge_keys(list(), list() | atom(), list()) :: list()
  defp merge_keys(owner_keys, related_keys, result \\ [])
  defp merge_keys([], _, result), do: result
  defp merge_keys(_, [], result), do: result

  defp merge_keys([owner_key | _owner_keys], related_key, _result) when is_atom(related_key),
    do: [{related_key, owner_key}]

  defp merge_keys([owner_key | owner_keys], [related_key | related_keys], result) do
    merge_keys(owner_keys, related_keys, [{related_key, owner_key} | result])
  end

  @spec set_related_uri_path(map(), map(), binary()) :: map()
  defp set_related_uri_path(
         %{source: related_source} = related_parsed_opts,
         %{source: source} = _parsed_optsi,
         uri_path
       ) do
    uri_path
    |> String.replace(source, related_source)
    |> then(&Map.put(related_parsed_opts, :uri_path, &1))
  end

  @spec set_related_new_link(map()) :: map()
  defp set_related_new_link(%{uri_path: uri_path} = related_parsed_opts) do
    Map.put(related_parsed_opts, :index_new_link, "/#{uri_path}/new")
  end

  @spec display_value(term() | nil, binary() | nil) :: String.t()
  defp display_value(nil, _key), do: ""
  defp display_value(_entity, nil), do: ""

  defp display_value(entity, key) do
    value = Map.get(entity, key)

    case Safe.impl_for(value) do
      nil -> inspect(value)
      _ -> value
    end
  end
end
