defmodule Aurora.Uix.Templates.Basic.Helpers do
  @moduledoc """
  Provides utility functions for LiveView components in Aurora UIX.

  This module includes functions for managing navigation stacks, assigning values to sockets,
  handling entity relationships, and managing section/tab assignments within the Aurora UIX
  framework.

  ## Key Features

  - Navigation stack management with forward/backward routing
  - Socket assigns manipulation through the `:auix` map
  - Entity creation and relationship handling
  - Field configuration retrieval and processing
  - Layout options assignment and retrieval
  - Action management within assigns maps (add, insert, replace, remove)
  - Path and URL manipulations with routing stack encoding
  - Sort direction icon names for the index sort controls

  ## Key Constraints

  - All socket assignments must go through the `:auix` key
  - Routing stack must be properly encoded/decoded for navigation
  - Action groups are limited to predefined groups from `Action.action_groups()`
  - Field configurations must exist in resource configurations
  """

  use Phoenix.Component
  use Phoenix.LiveComponent
  use Aurora.Uix.GettextResolver

  import Aurora.Uix.Integration.Crud
  alias Aurora.Uix.Action
  alias Aurora.Uix.Field
  alias Aurora.Uix.Field.Upload
  alias Aurora.Uix.Integration.Connector
  alias Aurora.Uix.Layout.Node
  alias Aurora.Uix.Layout.Options, as: LayoutOptions
  alias Aurora.Uix.Navigation
  alias Aurora.Uix.Stack
  alias Aurora.Uix.Templates.Basic.ModulesGenerator

  alias Phoenix.LiveView.Socket

  require Logger

  @action_groups Action.action_groups()

  # The float parser raises, instead of answering an error, on an integer part of 309 digits or
  # more and on an integer beyond the float range; no column holds such a number.
  @long_number ~r/\d{301}/
  @float_integers Integer.pow(10, 308)

  # Fields whose renderer renders the layout of another resource inside the view.
  @nested_layout_types [
    :embeds_one,
    :embeds_many,
    :one_to_one_association,
    :many_to_one_association
  ]

  @doc """
  Resolves backend-specific per-call options from a LiveView socket for a connector.

  Thin wrapper over `Aurora.Uix.Integration.Crud.apply_socket_opts/2` that lets
  handlers stay backend-agnostic. The Ash backend uses this to pull an actor from
  `socket.assigns` when `crud_spec.actor_assign` is set; the Ctx backend always
  returns `[]`.

  Accepts a `nil` connector (returns `[]`) so handlers can call it unconditionally
  for sites where the connector may be absent.

  ## Parameters

  - `socket_or_assigns` (Phoenix.LiveView.Socket.t() | map()) - A LiveView socket or a
    bare assigns map (will be wrapped as `%{assigns: assigns}` internally).
  - `connector` (Connector.t() | nil) - The CRUD connector to extract opts for.

  ## Returns

  keyword() - Options to merge into the next CRUD call, e.g. `[actor: %User{}]`.
  Always a keyword, safe to merge via `++`.

  ## Examples

      iex> backend_socket_opts(socket, auix.get_function)
      [actor: %User{id: 1}]

      iex> backend_socket_opts(socket, nil)
      []

  ## Usage in custom handlers

  Merge the result into your own opts so policy-protected CRUD calls receive
  the configured actor:

      socket_opts = backend_socket_opts(socket, socket.assigns.auix.list_function)
      results = apply_list_function(
        socket.assigns.auix.list_function,
        socket_opts ++ [filter: [title: query]]
      )

  See the [Ash Authorization guide](ash_authorization.html#authorization-and-policies)
  for the end-to-end flow.
  """
  @spec backend_socket_opts(Socket.t() | map(), Connector.t() | nil) :: keyword()
  def backend_socket_opts(_socket_or_assigns, nil), do: []

  def backend_socket_opts(%{assigns: _} = socket, %Connector{} = connector),
    do: apply_socket_opts(connector, socket)

  def backend_socket_opts(assigns, %Connector{} = connector) when is_map(assigns),
    do: apply_socket_opts(connector, %{assigns: assigns})

  @doc """
  Returns a keyword list suitable for spreading as component props with the configured actor
  assign, or an empty list if no actor is configured.

  Reads the actor key from the auix connector configuration and the actor value from `assigns`.
  Safe to use in HEEx with `{actor_assign_prop(@auix, assigns)}` — returns `[]` when the
  backend is Ctx or no actor key is configured.

  ## Parameters

  - `auix` (map()) - The Aurora UIX context map, used to determine the configured actor key.
  - `assigns` (map()) - The map to read the actor value from (use `assigns` in the IndexRenderer,
    or `@auix` in the EmbedsManyRenderer where the actor is stored in auix).

  ## Returns

  keyword() - `[{key, value}]` when configured, `[]` otherwise.

  ## Examples

      iex> actor_assign_prop(%{create_function: %Connector{crud_spec: %AshCrudSpec{actor_assign: :current_user}}},
      ...>   %{current_user: %User{}})
      [current_user: %User{}]

      iex> actor_assign_prop(%{create_function: %Connector{crud_spec: %CtxCrudSpec{}}}, %{current_user: %User{}})
      []
  """
  @spec actor_assign_prop(map(), map()) :: keyword()
  def actor_assign_prop(auix, assigns) do
    case actor_assign_key(auix) do
      nil -> []
      key -> [{key, assigns[key]}]
    end
  end

  @doc """
  Stores the configured actor value inside `socket.assigns.auix` so it travels through the
  rendering chain to descendant live components (e.g. `EmbedsManyComponent`).

  Reads the actor key from the auix connector configuration, then reads the actor value from
  `socket.assigns`, and stores it in `socket.assigns.auix` under the same key. No-op when no
  actor key is configured.

  Must be called AFTER `assign_parsed_opts/2` (so that connectors are available on the auix
  map) and AFTER the initial `assign(assigns)` (so that the actor value is in socket.assigns).

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with actor value stored in auix (unchanged if not configured).
  """
  @spec assign_actor_to_auix(Socket.t()) :: Socket.t()
  def assign_actor_to_auix(%{assigns: %{auix: auix}} = socket) do
    case actor_assign_key(auix) do
      nil -> socket
      key -> assign_auix(socket, key, Map.get(socket.assigns, key))
    end
  end

  def assign_actor_to_auix(socket), do: socket

  @doc """
  Assigns the configured actor from `auix` into the socket so that `backend_socket_opts/2`
  can resolve it for descendant CRUD calls.

  Used in live component `update/2` callbacks (e.g. `EmbedsManyComponent`) where the actor
  value was stored in auix by the parent `FormComponent` via `assign_actor_to_auix/1`.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `auix` (map()) - The Aurora UIX context containing the stored actor value.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with actor assigned, or unchanged if not configured.
  """
  @spec maybe_assign_actor(Socket.t(), map()) :: Socket.t()
  def maybe_assign_actor(socket, auix) do
    case actor_assign_key(auix) do
      nil -> socket
      key -> assign(socket, key, Map.get(auix, key))
    end
  end

  @doc """
  Tells whether `value` is text a view takes for `field`.

  A date written with a signed year or the year 0000 can be refused by the database with an error
  instead of failing a validation, and the number parser raises on some numbers
  (`number_value?/2`), so no view takes them. A filter also refuses a year that is not four
  digits, which its query does not cast; a form passes it on, for the backend to answer with its
  own message.

  ## Parameters

  - `field` (map()) - The field.
  - `value` (term()) - The value the client sends for it.
  - `layout_type` (atom()) - `:form` for a form; anything else for a filter.

  ## Returns

  boolean() - `false` for a date or a number the view does not take; `true` for anything else.
  """
  @spec input_text?(map(), term(), atom()) :: boolean()
  def input_text?(field, value, layout_type \\ :index)

  def input_text?(%{html_type: html_type}, value, layout_type)
      when html_type in [:date, :"datetime-local"] and is_binary(value) do
    year_format = if layout_type == :form, do: ~r/\A\d+\z/, else: ~r/\A\d{4}\z/

    case Regex.run(~r/\A\s*([+-]?\d+)-/, value) do
      [_match, year] -> year =~ year_format and year != "0000"
      nil -> true
    end
  end

  def input_text?(field, value, _layout_type), do: number_value?(field, value)

  @doc """
  Tells whether the number parser reads `value` for `field` without raising.

  A float is parsed whatever input its field renders, and so is each value of a list of floats.
  Only a run of more than three hundred digits is refused, so a long text a renderer of the host's
  own writes in its own format is not.

  ## Parameters

  - `field` (map()) - The field.
  - `value` (term()) - The value the client sends for it.

  ## Returns

  boolean() - `false` for a number the parser raises on; `true` for anything else.
  """
  @spec number_value?(map(), term()) :: boolean()
  def number_value?(%{type: :float} = field, values) when is_list(values),
    do: Enum.all?(values, &number_value?(field, &1))

  def number_value?(%{type: :float} = field, values) when is_non_struct_map(values),
    do: values |> Map.values() |> Enum.all?(&number_value?(field, &1))

  def number_value?(%{type: :float}, value) when is_integer(value),
    do: abs(value) < @float_integers

  def number_value?(%{type: :float}, value) when is_binary(value), do: not (value =~ @long_number)

  def number_value?(%{html_type: :number}, value) when is_binary(value),
    do: not (value =~ @long_number)

  def number_value?(_field, _value), do: true

  @doc """
  Escapes a record id to use it as one segment of a path.

  ## Parameters

  - `id` (term()) - The record id.

  ## Returns

  binary() - The id, with the characters that would end the segment escaped.
  """
  @spec path_segment(term()) :: binary()
  def path_segment(id), do: URI.encode("#{id}", &URI.char_unreserved?/1)

  @doc """
  Escapes a value to use it in the query of a path.

  ## Parameters

  - `value` (term()) - The value.

  ## Returns

  binary() - The value, escaped as a query value.
  """
  @spec query_value(term()) :: binary()
  def query_value(value), do: URI.encode_www_form("#{value}")

  @doc """
  Assigns a new entity to the socket based on related parameters.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `params` (map()) - Map containing optional `related_key` and `parent_id` for relationships.
  - `default` (struct()) - Default entity struct for new record.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with entity assigned to `:auix.entity`.
  """
  @spec assign_new_entity(Socket.t(), map(), struct()) :: Socket.t()
  def assign_new_entity(
        socket,
        %{
          "related_key" => related_key,
          "parent_id" => parent_id
        },
        default
      ) do
    socket.assigns[:auix]
    |> one_to_many_parent_key(related_key)
    |> maybe_set_related_to_new_entity(socket, parent_id, default)
  end

  def assign_new_entity(socket, _params, default) do
    assign_auix(socket, :entity, default)
  end

  @doc """
  Assigns the index of the current entity in the primary keys list.

  Determines the index position of the current entity by matching its primary key values
  against the list of primary keys stored in the socket assigns. Returns -1 if no entity
  is assigned or if no matching primary key is found.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket containing entity and
    primary key data.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with `:item_index` assigned in auix map.

  ## Examples

      iex> socket = %Socket{assigns: %{auix: %{entity: nil}}}
      iex> assign_item_index(socket)
      %Socket{assigns: %{auix: %{item_index: -1}}}

      iex> entity = %User{id: 1}
      iex> socket = %Socket{assigns: %{auix: %{
      ...>   entity: entity,
      ...>   primary_key: [:id],
      ...>   primary_keys: [{0, [id: 1]}, {1, [id: 2]}]
      ...> }}}
      iex> assign_item_index(socket)
      %Socket{assigns: %{auix: %{item_index: 0}}}

  """
  @spec assign_item_index(Socket.t()) :: Socket.t()
  def assign_item_index(%{assigns: %{auix: %{entity: nil}}} = socket),
    do: assign_auix(socket, :item_index, -1)

  def assign_item_index(
        %{
          assigns: %{
            auix: %{entity: entity, primary_key: primary_key, primary_keys: primary_keys}
          }
        } = socket
      ) do
    entity_key =
      entity
      |> Map.from_struct()
      |> Enum.filter(&(elem(&1, 0) in primary_key))

    item_index =
      primary_keys
      |> Enum.filter(fn {_index, primary_key} ->
        Enum.all?(entity_key, &(&1 in primary_key))
      end)
      |> Enum.map(&elem(&1, 0))
      |> List.first(-1)

    assign_auix(socket, :item_index, item_index)
  end

  @doc """
  Assigns parsed options to the auix assigns map in the socket.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `parsed_opts` (map()) - Options to merge with existing auix assigns.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.
  """
  @spec assign_parsed_opts(Socket.t(), map()) :: Socket.t()
  def assign_parsed_opts(socket, parsed_opts) do
    socket.assigns
    |> Map.get(:auix, %{})
    |> then(&Map.merge(parsed_opts, &1))
    |> then(&assign(socket, :auix, &1))
  end

  @doc """
  Loads the record of a form or show component from its inputs and assigns it to `auix`.

  Reads `action`, `entity`, `entity_id` and `notify` from `assigns`. The record is the given
  `entity`; else the record of `entity_id`; else, for a form, a new record. The record is reloaded
  only when the inputs change.

  ## Parameters
  - `socket` (Socket.t()) - The component socket, with its compiled options in `auix`.
  - `assigns` (map()) - The assigns of the component's `update/2`.
  - `layout_type` (:form | :show) - The layout type of the component.

  ## Returns
  `Socket.t()` - The socket with `:action` assigned and, in `auix`, `entity`, `_inputs`,
  `notify`, `routing_stack`, `pagination` and `item_index`. Raises `ArgumentError` for a show
  component given neither `entity` nor `entity_id`, and for a record that does not exist.
  """
  @spec assign_component_inputs(Socket.t(), map(), :form | :show) :: Socket.t()
  def assign_component_inputs(socket, assigns, layout_type) do
    entity = Map.get(assigns, :entity)
    entity_id = Map.get(assigns, :entity_id)
    notify = Map.get(assigns, :notify, self())
    action = component_action(Map.get(assigns, :action), layout_type, entity, entity_id)
    inputs = {action, entity, entity_id}

    if socket.assigns.auix[:_inputs] == inputs do
      assign_auix(socket, :notify, notify)
    else
      record = load_component_record(socket, layout_type, entity, entity_id)

      auix =
        socket.assigns.auix
        |> Map.drop([
          :form,
          :_form_dirty?,
          :_discard_confirm_open?,
          :_pending_navigation,
          :_sections
        ])
        |> Map.merge(%{
          entity: record,
          _inputs: inputs,
          notify: notify,
          routing_stack: Stack.new(),
          pagination: nil,
          item_index: -1
        })

      socket
      |> assign(:action, action)
      |> assign(:auix, auix)
    end
  end

  @doc """
  Reports an intent of a component to its parent.

  The message is `{Aurora.Uix, component_id, intent}`. It is sent to `auix.notify`: a pid
  receives it as a message, a `{module, id}` component receives it through `send_update/3` as
  `auix_intent`. A component without `auix.notify` reports to the LiveView process.

  ## Parameters
  - `socket` (Socket.t()) - The component socket.
  - `intent` (tuple()) - The intent, e.g. `{:saved, entity}` or `{:closed}`.

  ## Returns
  `Socket.t()` - The socket, unchanged.
  """
  @spec report_intent(Socket.t(), tuple()) :: Socket.t()
  def report_intent(socket, intent) do
    message = {Aurora.Uix, socket.assigns.id, intent}

    case Map.get(socket.assigns.auix, :notify, self()) do
      pid when is_pid(pid) -> send(pid, message)
      {module, id} -> send_update(module, id: id, auix_intent: message)
    end

    socket
  end

  @doc """
  Reports the intent `{:open, action, id}` from the params of the event `"auix_open"`.

  ## Parameters
  - `socket` (Socket.t()) - The component socket.
  - `params` (map()) - `%{"action" => "show" | "edit" | "new"}` and an optional `"id"`.

  ## Returns
  `Socket.t()` - The socket, unchanged. Raises `FunctionClauseError` for another action.
  """
  @spec report_open(Socket.t(), map()) :: Socket.t()
  def report_open(socket, %{"action" => "new"}), do: report_intent(socket, {:open, :new, nil})

  def report_open(socket, %{"action" => action, "id" => id}) when action in ["show", "edit"],
    do: report_intent(socket, {:open, open_action(action), id})

  def report_open(socket, _params), do: socket

  @doc """
  Returns the binding of the input `resource` a component merges into `auix` before its compiled
  options.

  The binding is resolved once, on the first update of the instance, in the LiveView that renders
  the component (`socket.view`). That LiveView must pair the resource with the component.

  ## Parameters
  - `socket` (Socket.t()) - The component socket.
  - `assigns` (map()) - The assigns of the component's `update/2`, with an optional `resource`.
  - `component` (module()) - The generated component.
  - `layout_type` (:index | :form | :show) - The layout type of the component.

  ## Returns
  `map()` - On the first update, the binding with `_resource` (only `%{_resource: nil}` without
  `resource`); on a later update, `%{}`. Raises `ArgumentError` when the LiveView declares no
  `auix_create_ui`, does not know the resource or does not pair it with the component, and when
  an instance is given another resource after its first update.
  """
  @spec resource_binding(Socket.t(), map(), module(), :index | :form | :show) :: map()
  def resource_binding(socket, assigns, component, layout_type) do
    given = Map.get(assigns, :resource)

    case socket.assigns |> Map.get(:auix, %{}) |> Map.fetch(:_resource) do
      :error ->
        given
        |> bind_resource(socket.view, component, layout_type)
        |> Map.put(:_resource, given)

      {:ok, bound} when is_nil(given) or given == bound ->
        %{}

      {:ok, bound} ->
        raise ArgumentError,
              "component #{inspect(assigns.id)} already serves #{inspect(bound)}; " <>
                "give #{inspect(given)} a component with its own id"
    end
  end

  @doc """
  Returns the options a component runs with to serve a resource of the module whose
  `auix_configurations/0` returned `configurations`.

  The generated LiveView passes them to a component it takes with `use:`, so the component
  renders and saves the LiveView's resource.

  ## Parameters
  - `configurations` (map()) - The `auix_configurations/0` of the declaring module.
  - `resource_name` (atom()) - The resource the component serves.
  - `layout_type` (:index | :form | :show) - The layout type of the component.

  ## Returns
  `map()` - The resource's parsed options with `modules`, `artifacts`, `used`, `generate`,
  `configurations`, `resource_name`, `layout_type` and `layout_tree`. Raises `KeyError` for a
  resource the configurations lack.
  """
  @spec component_binding(map(), atom(), :index | :form | :show) :: map()
  def component_binding(configurations, resource_name, layout_type) do
    configuration = Map.fetch!(configurations, resource_name)

    configuration.parsed_opts
    |> Map.merge(Map.take(configuration, [:modules, :artifacts, :used, :generate]))
    |> Map.merge(%{
      configurations: configurations,
      resource_name: resource_name,
      layout_type: layout_type,
      layout_tree: Map.fetch!(configuration.layout_trees, layout_type)
    })
    |> binding_opts(layout_type)
  end

  @doc """
  Adds the event target of a component instance to the options of a `JS.push/2`.

  ## Parameters
  - `auix` (map()) - The `auix` assigns; `_myself` is the target of a component instance, `nil`
    or absent in a LiveView.
  - `opts` (keyword()) - The options of `JS.push/2`.

  ## Returns
  `keyword()` - `opts` with `:target` when `auix` carries a target, else `opts` unchanged.
  """
  @spec target_opts(map(), keyword()) :: keyword()
  def target_opts(%{_myself: nil}, opts), do: opts
  def target_opts(%{_myself: target}, opts), do: Keyword.put(opts, :target, target)
  def target_opts(_auix, opts), do: opts

  @doc """
  Appends one step to the path from the record to a nested form or entity, kept in
  `auix.embed_path`.

  ## Parameters
  - `auix` (map()) - The `auix` assigns.
  - `field` (map()) - The field that nests the form or entity; `data.resource` names its resource.
  - `index` (non_neg_integer() | nil) - The entry position for an `embeds_many` entry, `nil` for a
    single nested record (an embed, a one-to-one child).

  ## Returns
  `map()` - `auix` with the step `%{key: key, index: index, resource: resource}` appended to
  `:embed_path`. The first step also records the form of the record in `:root_form`, so a caller
  puts the step before it replaces `:form` with the nested form.
  """
  @spec put_embed_step(map(), map(), non_neg_integer() | nil) :: map()
  def put_embed_step(auix, field, index) do
    step = %{key: field.key, index: index, resource: field.data.resource}

    auix
    |> Map.put_new(:root_form, Map.get(auix, :form))
    |> Map.update(:embed_path, [step], &Enum.concat(&1, [step]))
  end

  @doc """
  Returns the DOM id suffix of the embed path in `auix`, which makes the ids of a nested
  `embeds_many` unique per path.

  ## Parameters
  - `auix` (map()) - The `auix` assigns; `:embed_path` is absent or empty at the top level.

  ## Returns
  `binary()` - `"--<key>"` per single step and `"--<key>-<index>"` per entry step, or `""` for an
  empty path. The double dash keeps the suffix distinct from an `html_id`.
  """
  @spec embed_dom_suffix(map()) :: binary()
  def embed_dom_suffix(auix) do
    auix
    |> Map.get(:embed_path, [])
    |> Enum.map_join(fn
      %{key: key, index: nil} -> "--#{key}"
      %{key: key, index: index} -> "--#{key}-#{index}"
    end)
  end

  @doc """
  Returns a DOM id unique to a component instance, or to the module in a LiveView.

  ## Parameters
  - `auix` (map()) - The `auix` assigns; `_instance` is the id of a component instance.
  - `base` (binary()) - The base of the id.

  ## Returns
  `binary()` - `"<base>-<instance>"` in a component instance, `"<base>-<module>"` otherwise.
  """
  @spec instance_dom_id(map(), binary()) :: binary()
  def instance_dom_id(%{_instance: nil, module: module}, base), do: "#{base}-#{module}"
  def instance_dom_id(%{_instance: instance}, base), do: "#{base}-#{instance}"
  def instance_dom_id(%{module: module}, base), do: "#{base}-#{module}"

  @doc """
  Assigns a value to the auix assigns map in the socket.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `key` (atom()) - Key for storing in auix map.
  - `value` (term()) - Value to store.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.
  """
  @spec assign_auix(Socket.t() | map(), atom(), term()) :: Socket.t() | map()
  def assign_auix(%Socket{} = socket, key, value) do
    socket.assigns
    |> Map.get(:auix, %{})
    |> Map.put(key, value)
    |> then(&assign(socket, :auix, &1))
  end

  def assign_auix(assigns, key, value) do
    put_in(assigns, [:auix, key], value)
  end

  @doc """
  Assigns a value to the auix assigns map in the socket only if it does not exist.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `key` (atom()) - Key for storing in auix map.
  - `value` (term()) - Value to store.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.
  """
  @spec assign_auix_new(Socket.t(), atom, any) :: Socket.t()
  def assign_auix_new(socket, key, value) do
    socket.assigns
    |> Map.get(:auix, %{})
    |> Map.put_new(key, value)
    |> then(&assign(socket, :auix, &1))
  end

  @doc """
  Assigns section configuration to auix assigns map.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `sections_id` (binary()) - Identifier for the sections group.
  - `tab_id` (binary()) - Identifier for the active tab.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.
  """
  @spec assign_auix_sections(Socket.t(), binary(), binary()) :: Socket.t()
  def assign_auix_sections(%{assigns: assigns} = socket, sections_id, tab_id) do
    # The ids come from the client: only a tab of the layout is stored.
    if layout_tab?(assigns.auix || %{}, sections_id, tab_id) do
      assigns.auix
      |> Map.get(:_sections)
      |> Map.put(sections_id, tab_id)
      |> then(&assign_auix(socket, :_sections, &1))
    else
      socket
    end
  end

  @doc """
  Extracts and assigns the current path out of the current url, to the auix map.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `url` (binary() | URI.t() | nil) - Actual url.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.
  """
  @spec assign_auix_current_path(Socket.t(), binary() | URI.t() | nil) :: Socket.t()
  def assign_auix_current_path(socket, url),
    do: update_navigation(socket, &Navigation.put_current_path(&1, url))

  @doc """
  Sets the global uri path, relies on auix_current_path.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.
  """
  @spec assign_auix_uri_path(Socket.t()) :: Socket.t()
  def assign_auix_uri_path(socket) do
    update_navigation(socket, &Navigation.resolve_uri_path(&1, socket.assigns[:live_action]))
  end

  @doc """
  Sets the index new link value. Relies on the existence of auix.uri_path key.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.
  """
  @spec assign_auix_index_new_link(Socket.t()) :: Socket.t()
  def assign_auix_index_new_link(%{assigns: %{auix: auix}} = socket) do
    index_new_link =
      if auix[:index_new_link], do: auix.index_new_link, else: "/#{auix[:uri_path]}/new"

    assign_auix(socket, :index_new_link, index_new_link)
  end

  @doc """
  Assigns the routing stack to the socket: the one decoded from the `"routing_stack"` param, else one
  holding the default route, else an empty one. It is stored in the navigation of `auix`, and read as
  `auix.routing_stack`.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `params` (map()) - Parameters, may contain `"routing_stack"` as a key.
  - `default_route` (map() | nil) - Optional default route to use if no stack is present.

  ## Returns

  Phoenix.LiveView.Socket.t() - The socket with updated routing stack.
  """
  @spec assign_auix_routing_stack(Socket.t(), map(), map() | nil) :: Socket.t()
  def assign_auix_routing_stack(socket, params, default_route \\ nil)

  def assign_auix_routing_stack(
        socket,
        %{"routing_stack" => encoded_routing_stack},
        _default_route
      ) do
    encoded_routing_stack
    |> Navigation.decode_stack()
    |> then(fn stack -> update_navigation(socket, &Navigation.put_stack(&1, stack)) end)
  end

  def assign_auix_routing_stack(socket, _params, nil),
    do: update_navigation(socket, &Navigation.put_stack(&1, Stack.new()))

  def assign_auix_routing_stack(socket, _params, default_route) do
    default_route
    |> Stack.new()
    |> then(fn stack -> update_navigation(socket, &Navigation.put_stack(&1, stack)) end)
  end

  @doc """
  Starts the navigation of a component from its auix uri_path and the routing stack it received.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `stack` (Aurora.Uix.Stack.t() | nil) - The routing stack received; `nil` starts an empty
    one.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.
  """
  @spec assign_auix_navigation(Socket.t(), Stack.t() | nil) :: Socket.t()
  def assign_auix_navigation(socket, stack) do
    put_navigation(
      socket,
      Navigation.new(uri_path: socket.assigns.auix[:uri_path], stack: stack || Stack.new())
    )
  end

  @doc """
  Assigns a layout option to the socket's assigns using the LayoutOptions module.

  Retrieves the option value using `LayoutOptions.get/2` and stores it, or `nil` when it answers
  `:not_found`, in the `:layout_options` key within the `auix` map.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `option` (atom()) - The option key to retrieve and assign.

  ## Returns

  Phoenix.LiveView.Socket.t() - The socket with the option assigned in `auix.layout_options`.

  """
  @spec assign_auix_option(Socket.t() | map(), atom()) :: Socket.t() | map()
  def assign_auix_option(%Socket{assigns: assigns} = socket, option)
      when is_atom(option) do
    option_value =
      case LayoutOptions.get(assigns, option) do
        {:not_found, _option} ->
          nil

        {:ok, value} ->
          value
      end

    socket
    |> assign_auix_new(:layout_options, %{})
    |> put_in([Access.key!(:assigns), :auix, :layout_options, option], option_value)
  end

  def assign_auix_option(%{auix: auix} = assigns, option) when is_atom(option) do
    option_value =
      case LayoutOptions.get(assigns, option) do
        {:not_found, _option} ->
          nil

        {:ok, value} ->
          value
      end

    auix
    |> Map.put_new(:layout_options, %{})
    |> then(&Map.put(assigns, :auix, &1))
    |> put_in([:auix, :layout_options, option], option_value)
  end

  @doc """
  Sets a layout option to the auix entry in the socket's assigns.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `option` (atom()) - The option key to retrieve and assign.
  - `option_value` (term() | nil) - The value to put on the option.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.

  """
  @spec assign_auix_option(Socket.t(), atom(), term() | nil) :: Socket.t()
  def assign_auix_option(socket, option, option_value)
      when is_atom(option) do
    socket
    |> assign_auix_new(:layout_options, %{})
    |> put_in([Access.key!(:assigns), :auix, :layout_options, option], option_value)
  end

  @doc """
  Returns the icon name for a sort direction.

  Shared by the sortable column headers and the card view's direction switch.

  ## Parameters
  - `direction` (:asc | :desc | nil) - The sort direction; `nil` for an unsorted column.

  ## Returns
  binary() - A `hero-*` icon name.
  """
  @spec sort_icon(:asc | :desc | nil) :: binary()
  def sort_icon(:asc), do: "hero-chevron-up"
  def sort_icon(:desc), do: "hero-chevron-down"
  def sort_icon(nil), do: "hero-chevron-up-down"

  @doc """
  Sets a temporary to the auix entry in the socket's assigns.

  There is no guarantee that the elements here will remain in the socket.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `key` (atom()) - The key to assign.
  - `value` (term()) - The value to put on the temp space.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated auix assigns.

  """
  @spec assign_auix_temp(Phoenix.LiveView.Socket.t(), atom(), any()) :: any()
  def assign_auix_temp(socket, key, value) when is_atom(key) do
    socket
    |> assign_auix_new(:temp, %{})
    |> put_in([Access.key!(:assigns), :auix, :temp, key], value)
  end

  @doc """
  Adds an action to the specified actions group in the map.

  ## Parameters

  - `assigns_or_socket` (Phoenix.LiveView.Socket.t() | map()) - The map containing the `:auix` key.
  - `actions_group` (atom()) - The group to which the action will be added.
  - `action` (Action.t()) - The action to add.

  ## Returns

  Phoenix.LiveView.Socket.t() | map() - The updated map with the action added to the group.

  """
  @spec add_auix_action(Socket.t() | map(), atom(), Action.t()) :: Socket.t() | map()
  def add_auix_action(%Socket{assigns: %{auix: auix}} = socket, actions_group, action)
      when actions_group in @action_groups do
    auix
    |> Map.get(actions_group, [])
    |> Enum.reverse()
    |> then(&[action | &1])
    |> Enum.reverse()
    |> then(&assign_auix(socket, actions_group, &1))
  end

  def add_auix_action(%{auix: auix} = assigns, actions_group, action)
      when actions_group in @action_groups do
    auix
    |> Map.get(actions_group, [])
    |> Enum.reverse()
    |> then(&[action | &1])
    |> Enum.reverse()
    |> then(&put_in(assigns, [:auix, actions_group], &1))
  end

  @doc """
  Inserts an action at the beginning of the specified actions group in the assigns map.

  ## Parameters

  - `assigns_or_socket` (Phoenix.LiveView.Socket.t() | map()) - The assigns map containing the
    `:auix` key.
  - `actions_group` (atom()) - The group to which the action will be added.
  - `action` (Action.t()) - The action to insert.

  ## Returns

  Phoenix.LiveView.Socket.t() | map() - The updated map with the action inserted at the
  beginning of the group.
  """
  @spec insert_auix_action(Socket.t() | map(), atom(), Action.t()) :: Socket.t() | map()
  def insert_auix_action(%Socket{assigns: %{auix: auix}} = socket, actions_group, action)
      when actions_group in @action_groups do
    auix
    |> Map.get(actions_group, [])
    |> then(&[action | &1])
    |> then(&assign_auix(socket, actions_group, &1))
  end

  def insert_auix_action(%{auix: auix} = assigns, actions_group, action)
      when actions_group in @action_groups do
    auix
    |> Map.get(actions_group, [])
    |> then(&[action | &1])
    |> then(&put_in(assigns, [:auix, actions_group], &1))
  end

  @doc """
  Replaces an action by name in the specified actions group in the map.

  ## Parameters

  - `assigns_or_socket` (Phoenix.LiveView.Socket.t() | map()) - The map containing the `:auix` key.
  - `actions_group` (atom()) - The group in which the action will be replaced.
  - `action` (Action.t()) - The action to replace, must include a `:name` key.

  ## Returns

  Phoenix.LiveView.Socket.t() | map() - The updated map with the action replaced.
  """
  @spec replace_auix_action(Socket.t() | map(), atom(), Action.t()) :: map()
  def replace_auix_action(
        %Socket{assigns: %{auix: auix}} = socket,
        actions_group,
        %{name: action_name} = action
      )
      when actions_group in @action_groups do
    auix
    |> Map.get(actions_group, [])
    |> Enum.map(fn
      %{name: ^action_name} -> action
      current_action -> current_action
    end)
    |> then(&assign_auix(socket, actions_group, &1))
  end

  def replace_auix_action(%{auix: auix} = assigns, actions_group, %{name: action_name} = action)
      when actions_group in @action_groups do
    auix
    |> Map.get(actions_group, [])
    |> Enum.map(fn
      %{name: ^action_name} -> action
      current_action -> current_action
    end)
    |> then(&put_in(assigns, [:auix, actions_group], &1))
  end

  @doc """
  Removes an action by name from the specified actions group in the assigns map.

  ## Parameters

  - `assigns_or_socket` (Phoenix.LiveView.Socket.t() | map()) - The assigns map containing the
    `:auix` key.
  - `actions_group` (atom()) - The group from which the action will be removed.
  - `action_name` (atom()) - The name of the action to remove.

  ## Returns

  Phoenix.LiveView.Socket.t() | map() - The updated assigns map with the action removed from
  the group.
  """
  @spec remove_auix_action(map(), atom(), atom()) :: map()
  def remove_auix_action(%Socket{assigns: %{auix: auix}} = socket, actions_group, action_name)
      when actions_group in @action_groups do
    auix
    |> Map.get(actions_group, [])
    |> Enum.reject(&(&1.name == action_name))
    |> then(&assign_auix(socket, actions_group, &1))
  end

  def remove_auix_action(%{auix: auix} = assigns, actions_group, action_name)
      when actions_group in @action_groups do
    auix
    |> Map.get(actions_group, [])
    |> Enum.reject(&(&1.name == action_name))
    |> then(&put_in(assigns, [:auix, actions_group], &1))
  end

  @doc """
  Handles forward navigation by updating the routing stack and navigating to the new path.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `navigation` (keyword()) - Navigation options with `:navigate` or `:patch` key.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated routing stack.
  """
  @spec auix_route_forward(Socket.t(), keyword()) :: Socket.t()
  def auix_route_forward(socket, navigation),
    do: navigate_with(socket, &Navigation.forward(&1, navigation))

  @doc """
  Handles backward navigation by popping the last route from the stack.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated routing stack.
  """
  @spec auix_route_back(Socket.t()) :: Socket.t()
  def auix_route_back(socket), do: navigate_with(socket, &Navigation.back/1)

  @doc """
  Navigates back as if the socket were at the given path.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `current_path` (binary()) - The path to navigate back from.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated routing stack.
  """
  @spec auix_route_back_from(Socket.t(), binary()) :: Socket.t()
  def auix_route_back_from(socket, current_path) do
    navigate_with(socket, fn nav ->
      nav
      |> Navigation.put_current_path(current_path)
      |> Navigation.back()
    end)
  end

  @doc """
  Patches to a path the LiveView serves in its live session, or navigates to it otherwise.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `path` (binary()) - The path to go to.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with the patch or the navigation pushed.
  """
  @spec patch_or_navigate(Socket.t(), binary()) :: Socket.t()
  def patch_or_navigate(socket, path), do: push_route(socket, %{type: :patch, path: path})

  @doc """
  Navigates back to the edit path of a record.

  ## Parameters

  - `socket` (Phoenix.LiveView.Socket.t()) - The LiveView socket.
  - `id` (term()) - The record id.

  ## Returns

  Phoenix.LiveView.Socket.t() - Socket with updated routing stack.
  """
  @spec auix_route_back_to_edit(Socket.t(), term()) :: Socket.t()
  def auix_route_back_to_edit(socket, id),
    do: navigate_with(socket, &Navigation.back_to_edit(&1, id))

  @doc """
  Retrieves a field of a resource from the resource configurations.

  ## Parameters

  - `field_key` (atom()) - The field key.
  - `configurations` (map()) - Global configurations for all resources.
  - `resource_name` (atom()) - The name of the resource the field belongs to.

  ## Returns

  Field.t() - The resource field, or a new field when the resource has none with that key.
  """
  @spec get_field(atom(), map(), atom()) :: Field.t()
  def get_field(field_key, configurations, resource_name) do
    configurations
    |> Map.get(resource_name, %{})
    |> Map.get(:resource_config, %{})
    |> Map.get(:fields, %{})
    |> Map.get(field_key)
    |> Kernel.||(Field.new(%{key: field_key, resource: resource_name}))
  end

  @doc """
  Retrieves the configuration for a specific resource from the assigns or auix map.

  ## Parameters

  - `assigns_or_auix` (map()) - The assigns map or auix map containing configurations.
  - `resource_name` (atom()) - The name of the resource to retrieve configuration for.

  ## Returns

  map() - The configuration map for the specified resource, or an empty map if not found.
  """
  @spec get_configuration(map(), atom()) :: map()
  def get_configuration(%{auix: %{configurations: configurations}} = _assigns, resource_name),
    do: Map.get(configurations, resource_name, %{})

  def get_configuration(%{configurations: configurations} = _auix, resource_name),
    do: Map.get(configurations, resource_name, %{})

  @doc """
  Returns the `renderers:` tables, highest precedence first, that apply to the current resource in
  `layout_type`. A resource absent from the configurations yields `[]`.
  """
  @spec html_type_renderers(map(), Aurora.Uix.Renderer.layout_type()) :: [map()]
  def html_type_renderers(
        %{configurations: configurations, resource_name: resource_name},
        layout_type
      ) do
    configurations
    |> Map.get(resource_name, %{})
    |> Map.get(:html_type_renderers, %{})
    |> Map.get(layout_type, [])
  end

  @doc """
  Retrieves a specific resource configuration key from the assigns or auix map.

  ## Parameters

  - `assigns_or_auix` (map()) - The assigns map or auix map containing configurations.
  - `resource_name` (atom()) - The name of the resource to retrieve configuration for.
  - `key` (atom() | list()) - The specific key to retrieve from the resource configuration.

  ## Returns

  term() - The value for the specified key in the resource configuration, or an empty map if
  not found.
  """
  @spec get_resource(map(), atom(), atom() | list()) :: term()
  def get_resource(assigns_or_auix, resource_name, key) when is_atom(key) do
    get_resource(assigns_or_auix, resource_name, [key])
  end

  def get_resource(assigns_or_auix, resource_name, keys) do
    assigns_or_auix
    |> get_configuration(resource_name)
    |> get_in(keys)
    |> Kernel.||(%{})
  end

  @doc """
  Retrieves the layout tree for a specific resource and layout type.

  ## Parameters

  - `assigns_or_auix` (map()) - The assigns map or auix map containing configurations.
  - `resource_name` (atom()) - The name of the resource to retrieve layout for.
  - `layout_type` (atom()) - The type of layout to retrieve (e.g., `:form`, `:index`).

  ## Returns

  map() - The layout tree map for the specified resource and layout type, or an empty map if
  not found.

  """
  @spec get_layout(map(), atom(), atom()) :: map()
  def get_layout(assigns_or_auix, resource_name, layout_type) do
    assigns_or_auix
    |> get_resource(resource_name, :layout_trees)
    |> Map.get(layout_type, %{})
  end

  @doc """
  Puts in read options the `where` of a resource's list: the `where` of its index layout, or else
  the `where` of its resource metadata, as the index reads its rows.

  ## Parameters

  - `opts` (keyword()) - The read options.
  - `auix` (map()) - A map with `:configurations` and `:resource_name`.

  ## Returns

  keyword() - The options, with `:where` set when the list has one.
  """
  @spec put_resource_where(keyword(), map()) :: keyword()
  def put_resource_where(opts, %{configurations: configurations, resource_name: resource_name}) do
    configuration = Map.get(configurations, resource_name, %{})
    resource_where = configuration |> Map.get(:resource_config, %{}) |> Map.get(:where)
    index_where = configuration |> Map.get(:layout_trees, %{}) |> Map.get(:index) |> node_where()

    case where_list(index_where || resource_where) do
      [] -> opts
      where -> Keyword.put(opts, :where, where)
    end
  end

  def put_resource_where(opts, _auix), do: opts

  @doc """
  Returns the `where` the views of a resource list with: its index layout's, or else the
  resource's.

  ## Parameters

  - `configurations` (map()) - The configurations of the views module.
  - `resource_name` (atom()) - The resource.

  ## Returns

  list() - The conditions, or `[]` when the resource has no `where`.
  """
  @spec resource_where(map(), atom()) :: list()
  def resource_where(configurations, resource_name) do
    []
    |> put_resource_where(%{configurations: configurations, resource_name: resource_name})
    |> Keyword.get(:where, [])
  end

  @doc """
  Extracts association fields from preload configuration grouped by association type.

  ## Parameters

  - `parsed_opts` (map()) - Configuration map containing preload and resource settings.

  ## Returns

  map() - Map with association field types (`:one_to_many_association`, `:many_to_one_association`,
  `:one_to_one_association`, `:many_to_many_association`) as keys and lists of field names as
  values.
  """
  @spec extract_association_preload(map()) :: map()
  def extract_association_preload(parsed_opts) do
    parsed_opts
    |> Map.get(:preload)
    |> List.flatten()
    |> Enum.map(&preload_entry_name/1)
    |> Enum.uniq()
    |> Enum.map(&get_field(&1, parsed_opts.configurations, parsed_opts.resource_name))
    |> Enum.filter(
      &(&1.type in [
          :many_to_one_association,
          :one_to_many_association,
          :one_to_one_association,
          :many_to_many_association
        ])
    )
    |> Enum.map(&{&1.type, &1.key})
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
  end

  # Extracts the field name from a preload entry, which may be a bare atom
  # (e.g. a generated field) or an `{name, related}` association tuple.
  @spec preload_entry_name(atom() | tuple()) :: atom()
  defp preload_entry_name(name) when is_atom(name), do: name
  defp preload_entry_name({name, _related}), do: name

  @doc """
  Returns the children of the render tree of a resource layout.

  ## Parameters

  - `configurations` (map()) - Global configurations for all resources.
  - `resource_name` (atom()) - The resource.
  - `layout_type` (atom()) - The layout type (`:index`, `:form` or `:show`).

  ## Returns

  list(Aurora.Uix.Layout.Node.t()) - The children, or `[]` when the resource or layout is absent.
  """
  @spec layout_children(map(), atom(), atom()) :: list()
  def layout_children(configurations, resource_name, layout_type) do
    case get_in(configurations, [resource_name, :layout_trees, layout_type]) do
      %{children: children} -> children
      _no_layout -> []
    end
  end

  @doc """
  A helper that transforms changeset errors into a list of messages.

  ## Parameters

  - `changeset` (Ecto.Changeset.t()) - The changeset containing errors.

  ## Returns

  list() - List of formatted error messages.
  """
  @spec format_changeset_errors(Ecto.Changeset.t()) :: list()
  def format_changeset_errors(changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(fn {message, opts} ->
      Regex.replace(~r"%{(\w+)}", message, &error_option(&1, &2, opts))
    end)
    |> flatten_error_messages([])
  end

  # A message may echo what the user typed: a `%{word}` in it that names no option stays as it
  # is, and no atom is looked up for it.
  @spec error_option(binary(), binary(), keyword()) :: binary()
  defp error_option(placeholder, key, opts) do
    case Enum.find(opts, fn {option, _value} -> Atom.to_string(option) == key end) do
      {_option, value} when is_binary(value) or is_number(value) or is_atom(value) ->
        to_string(value)

      {_option, %_{} = value} ->
        if String.Chars.impl_for(value), do: to_string(value), else: inspect(value)

      {_option, value} ->
        inspect(value)

      nil ->
        placeholder
    end
  end

  @doc """
  A helper that transforms Ash errors into a list of messages.

  ## Parameters
  - `error` (Exception.t()) - The Ash error struct.

  ## Returns
  list() - List of formatted error messages.
  """
  @spec format_ash_error(Exception.t()) :: list()
  def format_ash_error(%{errors: errors}) when is_list(errors) do
    Enum.flat_map(errors, &format_ash_error/1)
  end

  def format_ash_error(%{field: field, message: message}) when is_nil(field) do
    [message]
  end

  def format_ash_error(%{field: field, message: message}) do
    ["#{field}: #{message}"]
  end

  def format_ash_error(%{message: message}) when is_binary(message) do
    [message]
  end

  def format_ash_error(error) do
    [Exception.message(error)]
  end

  @doc """
  Gets the value of an entity's primary key.

  ## Parameters

  - `entity` (term() | nil) - The entity that will be primary key value.
  - `primary_key` (atom() | list()) - The field (or fields) to be gather from the entity.

  ## Returns

  term() | list() | nil - Return a single value if the primary key is an `atom()` or a single
  element list. Otherwise returns a list of values, each corresponding to each of the primary key
  list of fields.
  """
  @spec primary_key_value(term() | nil, atom() | list()) :: term() | list() | nil
  def primary_key_value(entity, _primary_key) when is_nil(entity), do: nil

  def primary_key_value(entity, primary_key) when is_atom(primary_key) do
    Map.get(entity, primary_key)
  end

  def primary_key_value(entity, [primary_key]) do
    Map.get(entity, primary_key)
  end

  def primary_key_value(entity, primary_keys) do
    Enum.map(primary_keys, &Map.get(entity, &1))
  end

  @doc """
  Gets select field options and multiple selection flag.

  Processes field configuration to generate options for select inputs. Handles
  different data sources including related resources and hardcoded options.

  ## Parameters

  - `assigns` (map()) - Assigns map containing field and configuration data.

  ## Returns

  map() - Map with `:options` (list of `{label, value}` tuples) and `:multiple` (boolean()).
  """
  @spec get_select_options(map()) :: map()
  def get_select_options(%{
        field: %{
          html_type: :select,
          data: %{resource: resource_name, related_key: related_key}
        }
      })
      when is_nil(resource_name) or is_nil(related_key),
      do: %{options: [], multiple: false}

  # Select options for Many to many. Must precede the many-to-one clause below, which also matches
  # `%{html_type: :select, data: %{resource: _}}` and hardcodes `multiple: false`.
  # No nil option: it is meaningless in a multi-select and would collide with the renderer's
  # empty-list sentinel.
  def get_select_options(
        %{field: %{type: :many_to_many_association, html_type: :select}} = assigns
      ) do
    assigns
    |> resource_select_options()
    |> then(&%{options: &1, multiple: true})
  end

  # Select options for Many to one
  def get_select_options(
        %{field: %{html_type: :select, data: %{resource: _resource_name}}} = assigns
      ) do
    assigns
    |> resource_select_options()
    |> maybe_add_nil_option()
    |> then(&%{options: &1, multiple: false})
  end

  # Hardcoded select options
  def get_select_options(%{field: %{html_type: :select, data: %{select: select}}}) do
    case Map.get(select, :opts) do
      nil ->
        %{options: [], multiple: false}

      opts ->
        options = for {label, value} <- opts, do: {label, value}
        %{options: options, multiple: Map.get(select, :multiple) || false}
    end
  end

  # Not defined
  def get_select_options(_assigns), do: %{options: [], multiple: false}

  @doc """
  Lists every candidate value of a multi-value select field, as strings.

  Serves both widgets that render one: a many-to-many membership, whose candidates are the related
  records' primary keys, and a plain multi-value select, whose candidates are its declared options.

  Resolves the field from the resource configurations and reuses `get_select_options/1`, so the
  candidate set is exactly the one the renderer shows — including any `query_opts` and, on Ash, any
  policy filtering applied to the related resource's list action.

  Pass the full `socket.assigns`: the configured actor is read from it, and a hand-built map would
  silently drop it and resolve a different candidate set than the render did.

  ## Parameters

  - `assigns` (map()) - The socket assigns, containing `:auix` with `configurations` and
    `resource_name`.
  - `field_key` (binary()) - The field name.

  ## Returns

  list(binary()) - Every candidate value of the field.
  """
  @spec select_candidate_ids(map(), binary()) :: list(binary())
  def select_candidate_ids(%{auix: auix} = assigns, field_key) do
    case toggle_all_field(auix, field_key) do
      nil ->
        []

      field ->
        assigns
        |> Map.put(:field, field)
        |> get_select_options()
        |> Map.get(:options, [])
        |> Enum.map(fn {_label, value} -> to_string(value) end)
    end
  end

  @doc """
  Tells whether `field_key`, a name the client sends, is a field of the form whose values a
  toggle-all selects: a many-to-many or a select of several values that the form layout places.

  ## Parameters
  - `auix` (map()) - The form's `auix` assigns.
  - `field_key` (binary()) - The field name.

  ## Returns
  boolean() - `true` when the form has that field.
  """
  @spec toggle_all_field?(map(), term()) :: boolean()
  def toggle_all_field?(auix, field_key) when is_binary(field_key),
    do: toggle_all_field(auix, field_key) != nil

  def toggle_all_field?(_auix, _field_key), do: false

  # The field name comes from the client: only a many-to-many or multiple select of the form's
  # layout has candidates, and the name is compared as text, so no atom is built from it.
  @spec toggle_all_field(map(), binary()) :: Field.t() | nil
  defp toggle_all_field(auix, field_key) do
    in_layout? =
      auix
      |> Map.get(:layout_tree)
      |> List.wrap()
      |> Node.fields()
      |> Enum.any?(&(is_atom(&1.key) and Atom.to_string(&1.key) == field_key))

    auix.configurations
    |> Map.get(auix.resource_name, %{})
    |> Map.get(:resource_config, %{})
    |> Map.get(:fields, %{})
    |> Map.values()
    |> Enum.find(
      &(in_layout? and is_atom(&1.key) and Atom.to_string(&1.key) == field_key and toggle_all?(&1))
    )
  end

  @spec toggle_all?(Field.t()) :: boolean()
  defp toggle_all?(%{type: :many_to_many_association}), do: true
  defp toggle_all?(%{html_type: :select, data: %{select: %{multiple: true}}}), do: true
  defp toggle_all?(_field), do: false

  # Lists the related resource and maps each record to a `{label, primary_key}` option. Shared by
  # the many-to-one and many-to-many clauses, which differ only in the `:multiple` flag and whether
  # a nil option is prepended.
  @spec resource_select_options(map()) :: list()
  defp resource_select_options(
         %{
           field: %{data: %{resource: resource_name}},
           auix: %{configurations: configurations}
         } = assigns
       ) do
    list_function = get_in(configurations, [resource_name, :parsed_opts, :list_function])
    socket_opts = backend_socket_opts(assigns, list_function)

    related_where =
      if Map.get(assigns, :labels?), do: [], else: resource_where(configurations, resource_name)

    assigns.field.query_opts
    |> Keyword.merge(socket_opts)
    |> Keyword.update(:where, related_where, &(where_list(&1) ++ related_where))
    |> then(&apply_list_function(list_function, &1))
    |> list_entries()
    |> with_current_records(related_where, assigns, socket_opts)
    |> Enum.map(&get_many_to_one_select_option(assigns, &1))
  end

  # The options are the records the related resource's own `where` lists. The records the field
  # already holds stay among them, so a form never loses the value it opened with.
  @spec with_current_records(list(), list(), map(), keyword()) :: list()
  defp with_current_records(listed, [], _assigns, _socket_opts), do: listed

  defp with_current_records(listed, _related_where, %{field: field} = assigns, socket_opts) do
    related_key = field.data.related_key
    listed_keys = MapSet.new(listed, &Map.get(&1, related_key))

    assigns
    |> current_records(socket_opts)
    |> Enum.reject(&MapSet.member?(listed_keys, Map.get(&1, related_key)))
    |> then(&(listed ++ &1))
  end

  @spec current_records(map(), keyword()) :: list()
  defp current_records(%{field: %{key: key} = field, auix: auix}, socket_opts) do
    case auix |> Map.get(:entity) |> held_value(key) do
      records when is_list(records) ->
        Enum.filter(records, &is_struct/1)

      nil ->
        []

      id ->
        auix.configurations
        |> get_in([field.data.resource, :parsed_opts, :get_function])
        |> apply_get_function(id, socket_opts)
        |> List.wrap()
    end
  end

  @spec held_value(term(), atom()) :: term()
  defp held_value(%{} = entity, key) do
    case Map.get(entity, key) do
      %_{} -> nil
      value -> value
    end
  end

  defp held_value(_entity, _key), do: nil

  @doc """
  Returns the records of a list-function result.

  `apply_list_function/2` returns a plain list for the Ctx/Ecto backend but a paginated struct for
  Ash; both are normalised to a list of entries.

  ## Parameters
  - `results` (map() | list()) - A `%{entries: list()}` pagination struct or a plain list.

  ## Returns
  list() - The entries.
  """
  @spec list_entries(map() | list()) :: list()
  def list_entries(%{entries: entries}), do: entries
  def list_entries(results) when is_list(results), do: results

  @doc """
  Converts data to a named Phoenix.HTML.Form.

  Creates a form struct from the given data and assigns it a specific name and id.
  Useful for nested forms or when you need explicit form naming.

  ## Parameters
  - `data` (map()) - The form data source.
  - `form_name` (atom() | binary()) - The name to assign to the form.
  - `opts` (keyword()) - Options passed to `Phoenix.Component.to_form/2`. Defaults to `[]`.

  ## Returns
  Phoenix.HTML.Form.t() - A form struct with the specified name and id.
  """
  @spec to_named_form(map(), atom() | binary(), keyword()) :: struct()
  def to_named_form(data, form_name, opts \\ []) do
    data
    |> to_form(opts)
    |> maybe_update_source(form_name)
    |> struct(%{name: form_name, id: form_name})
  end

  @doc """
  Returns `true` iff the field carries an `upload` configuration (i.e., it is an upload field).

  ## Parameters
  - `field` (`Aurora.Uix.Field.t()`) - The field struct to inspect.

  ## Returns
  `boolean()` - `true` when `field.upload` is an `Aurora.Uix.Field.Upload`, `false` otherwise.
  """
  @spec upload_field?(Aurora.Uix.Field.t()) :: boolean()
  def upload_field?(%{upload: %Upload{}}), do: true
  def upload_field?(_field), do: false

  @doc """
  Returns the list of upload field structs for the current resource in an `auix` map.

  Traverses `auix.configurations[auix.resource_name].resource_config.fields` and returns
  only those fields that carry an `upload` configuration.

  ## Parameters
  - `auix` (map()) - The Aurora UIX context map containing `configurations` and `resource_name`.

  ## Returns
  `list(Aurora.Uix.Field.t())` - Upload fields, or `[]` when none are configured.
  """
  @spec upload_fields(map()) :: list(Aurora.Uix.Field.t())
  def upload_fields(%{configurations: configurations, resource_name: resource_name}) do
    configurations
    |> Map.get(resource_name, %{})
    |> Map.get(:resource_config, %{})
    |> Map.get(:fields, %{})
    |> Map.values()
    |> Enum.filter(&upload_field?/1)
  end

  def upload_fields(_auix), do: []

  @doc """
  Returns `true` when the field is an `embeds_many` field.

  ## Parameters
  - `field` (`Aurora.Uix.Field.t()`) - The field struct to inspect.

  ## Returns
  `boolean()` - `true` when `field.type` is `:embeds_many`, `false` otherwise.
  """
  @spec embeds_many_field?(Aurora.Uix.Field.t()) :: boolean()
  def embeds_many_field?(%{type: :embeds_many}), do: true
  def embeds_many_field?(_field), do: false

  @doc """
  Returns the list of `embeds_many` field structs for the current resource in an `auix` map.

  Traverses `auix.configurations[auix.resource_name].resource_config.fields` and returns
  only those fields whose type is `:embeds_many`.

  ## Parameters
  - `auix` (map()) - The Aurora UIX context map containing `configurations` and `resource_name`.

  ## Returns
  `list(Aurora.Uix.Field.t())` - Embeds_many fields, or `[]` when none are configured.
  """
  @spec embeds_many_fields(map()) :: list(Aurora.Uix.Field.t())
  def embeds_many_fields(%{configurations: configurations, resource_name: resource_name}) do
    configurations
    |> Map.get(resource_name, %{})
    |> Map.get(:resource_config, %{})
    |> Map.get(:fields, %{})
    |> Map.values()
    |> Enum.filter(&embeds_many_field?/1)
  end

  def embeds_many_fields(_auix), do: []

  @doc """
  Precomputes the initial expanded state for every `embeds_many` field and stores it in
  `auix.embeds_expanded` as a `%{field_key => boolean}` map.

  Must be called in `auix_update/2` (form and show impls) where the rich assigns (form,
  entity, actor) are available. The renderer reads the precomputed boolean so no
  user-provided gate runs inside the pure render path.

  A field's `expanded` key may be a boolean or a function of arity 1 that
  receives the current assigns and returns a boolean. When absent, the default is `false`
  (collapsed). An `expanded` set on the field in the layout (`edit_layout`, `show_layout`)
  takes precedence over the one set on the resource field.

  ## Parameters
  - `socket` (`Phoenix.LiveView.Socket.t()`) - The current LiveView socket.

  ## Returns
  `Phoenix.LiveView.Socket.t()` - Socket with `auix.embeds_expanded` assigned.
  """
  @spec assign_embeds_expanded(Socket.t()) :: Socket.t()
  def assign_embeds_expanded(%Socket{assigns: assigns} = socket) do
    expanded_map =
      socket.assigns.auix
      |> embeds_many_fields()
      |> Enum.concat(layout_embeds_many_fields(socket.assigns.auix))
      |> Map.new(fn %{key: key, expanded: expanded} ->
        {key, field_expanded?(assigns, expanded)}
      end)

    assign_auix(socket, :embeds_expanded, expanded_map)
  end

  def assign_embeds_expanded(socket), do: socket

  @doc """
  Precomputes the download-button visibility for every upload field and stores it in
  `auix.upload_downloadable` as a `%{field_key => boolean}` map.

  Must be called in `auix_update/2` after the entity is assigned. The renderer reads
  the precomputed boolean so no user-provided code runs inside the pure function component.

  A field's button shows when it has a `:download` producer and its `:downloadable?` is `true`, or
  is a callback returning `true`. Without `:download` the button is hidden and `:downloadable?` is
  not read, so its callback is not invoked; without `:downloadable?` it is hidden too.

  ## Parameters
  - `socket` (`Phoenix.LiveView.Socket.t()`) - The current LiveView socket.

  ## Returns
  `Phoenix.LiveView.Socket.t()` - Socket with `auix.upload_downloadable` assigned.
  """
  @spec assign_upload_downloadable(Socket.t()) :: Socket.t()
  def assign_upload_downloadable(%Socket{assigns: %{auix: auix}} = socket) do
    entity = auix[:entity] || %{}

    downloadable_map =
      auix
      |> upload_fields()
      |> Map.new(fn %{key: key, upload: upload} ->
        {key, field_downloadable?(socket, upload, Map.get(entity, key), key)}
      end)

    assign_auix(socket, :upload_downloadable, downloadable_map)
  end

  def assign_upload_downloadable(socket), do: socket

  @doc """
  Precomputes the stored-file description of every upload field and stores it in
  `auix.upload_file_info` as a `%{field_key => map() | nil}` map.

  Must be called in `auix_update/2` after the entity is assigned, so the renderer reads the
  description without running user-provided code. The `:file_info` callback is only invoked
  when the field holds a value; a field without the callback, or without a value, maps to `nil`.
  Anything other than a map returned by the callback is read as `nil`.

  ## Parameters
  - `socket` (`Phoenix.LiveView.Socket.t()`) - The current LiveView socket.

  ## Returns
  `Phoenix.LiveView.Socket.t()` - Socket with `auix.upload_file_info` assigned.
  """
  @spec assign_upload_file_info(Socket.t()) :: Socket.t()
  def assign_upload_file_info(%Socket{assigns: %{auix: auix}} = socket) do
    entity = auix[:entity] || %{}

    file_info_map =
      auix
      |> upload_fields()
      |> Map.new(fn %{key: key, upload: upload} ->
        {key, field_file_info(socket, upload, Map.get(entity, key), key)}
      end)

    assign_auix(socket, :upload_file_info, file_info_map)
  end

  def assign_upload_file_info(socket), do: socket

  @doc """
  Handles the `auix_download_upload` event by dispatching to the field's `:download` callback.

  Looks up the upload field by key, reads the stored value from the entity, and invokes
  the `:download` producer with the same arity-dispatch pattern as `:consume`. On success,
  pushes the `auix_download` event to the client. On `:no_download`, returns the socket
  unchanged. On `{:error, reason}`, puts an error flash.

  ## Parameters
  - `socket` (`Phoenix.LiveView.Socket.t()`) - The current LiveView socket.
  - `field_str` (`binary()`) - The stringified field key from the event params.

  ## Returns
  `Phoenix.LiveView.Socket.t()` - Updated socket.
  """
  @spec download_upload(Socket.t(), binary()) :: Socket.t()
  def download_upload(%Socket{assigns: %{auix: auix}} = socket, field_str) do
    # The field name comes from the client: it is compared as text with the upload fields, so no
    # atom is built from it.
    # Only a field the layout renders, that the handler does not hide with `:fields_to_reject`, and
    # whose `downloadable?` allows it, is served: the button is not the only way to send the event.
    with %{} = field <- auix |> upload_fields() |> Enum.find(&(to_string(&1.key) == field_str)),
         true <- layout_field?(auix, field.key),
         false <- field.key in List.wrap(auix[:fields_to_reject]),
         true <- Map.get(auix[:upload_downloadable] || %{}, field.key) == true do
      value = Map.get(auix[:entity] || %{}, field.key)
      do_download_upload(socket, field.upload.download, value, field.key)
    else
      _refused -> socket
    end
  end

  def download_upload(socket, _field_str), do: socket

  ## PRIVATE

  @spec component_action(atom() | nil, :form | :show, term(), term()) :: atom()
  defp component_action(nil, :show, _entity, _entity_id), do: :show
  defp component_action(nil, :form, nil, nil), do: :new
  defp component_action(nil, :form, _entity, _entity_id), do: :edit
  defp component_action(action, _layout_type, _entity, _entity_id), do: action

  @spec load_component_record(Socket.t(), :form | :show, struct() | nil, term()) :: struct()
  defp load_component_record(socket, :show, nil, nil), do: raise_missing_record(socket)

  defp load_component_record(_socket, _layout_type, entity, _entity_id) when entity != nil,
    do: entity

  # The id may come from the client through `{:open, action, id}`, so the record is read within the
  # `where` the index lists with, as the generated LiveView reads it.
  defp load_component_record(%{assigns: %{auix: auix}} = socket, _layout_type, nil, entity_id)
       when entity_id != nil do
    opts =
      socket
      |> backend_socket_opts(auix.get_function)
      |> Keyword.put(:preload, auix.preload)
      |> put_resource_where(auix)

    auix.get_function
    |> apply_get_function(entity_id, opts)
    |> ensure_component_record(socket)
  end

  defp load_component_record(%{assigns: %{auix: auix}} = socket, :form, nil, nil) do
    opts =
      socket
      |> backend_socket_opts(auix.new_function)
      |> Keyword.put(:preload, auix.preload)

    auix.new_function
    |> apply_new_function(%{}, opts)
    |> ensure_component_record(socket)
  end

  # Whether the layout the socket renders places the field and renders it: an omitted field keeps
  # its node but renders nothing.
  @spec layout_field?(map(), atom()) :: boolean()
  defp layout_field?(%{layout_tree: nil}, _key), do: false

  defp layout_field?(%{layout_tree: layout_tree}, key) do
    layout_tree
    |> Node.fields()
    |> Enum.any?(&(&1.key == key and &1.path == [] and not omitted_field?(&1.field)))
  end

  defp layout_field?(_auix, _key), do: false

  @spec omitted_field?(map() | nil) :: boolean()
  defp omitted_field?(%{omitted: true}), do: true
  defp omitted_field?(_field), do: false

  # Whether a sections container of the layout holds the tab, or of a layout the form or show view
  # renders inside it: an embed, a one-to-one form or a many-to-one group target the view's own
  # component with their tabs.
  @spec layout_tab?(map(), term(), term()) :: boolean()
  defp layout_tab?(auix, sections_id, tab_id) do
    auix
    |> rendered_layouts()
    |> Enum.any?(&sections_tab?(&1, sections_id, tab_id))
  end

  @spec rendered_layouts(map()) :: [term()]
  defp rendered_layouts(%{layout_tree: nil}), do: []

  defp rendered_layouts(%{layout_tree: layout_tree} = auix) do
    seen = auix |> Map.get(:resource_name) |> List.wrap() |> MapSet.new()
    collect_layouts([layout_tree], seen, auix, [])
  end

  defp rendered_layouts(_auix), do: []

  @spec collect_layouts([term()], MapSet.t(), map(), [term()]) :: [term()]
  defp collect_layouts([], _seen, _auix, layouts), do: layouts

  defp collect_layouts([layout | rest], seen, auix, layouts) do
    nested =
      for %Node.Field{path: [], field: %{type: type, data: %{resource: resource}}} <-
            node_fields(layout),
          type in @nested_layout_types,
          is_atom(resource) and not is_nil(resource),
          not MapSet.member?(seen, resource),
          uniq: true,
          do: resource

    nested_layouts = Enum.map(nested, &get_layout(auix, &1, Map.get(auix, :layout_type)))

    collect_layouts(
      rest ++ nested_layouts,
      Enum.into(nested, seen),
      auix,
      [layout | layouts]
    )
  end

  @spec node_fields(term()) :: [Node.Field.t()]
  defp node_fields(%{children: children} = layout) when is_list(children), do: Node.fields(layout)
  defp node_fields(_layout), do: []

  @spec sections_tab?(term(), term(), term()) :: boolean()
  defp sections_tab?(%Node.Sections{id: id, tabs: tabs, children: children}, sections_id, tab_id) do
    Enum.any?(
      tabs,
      &(Map.get(&1, :sections_id, id) == sections_id and Map.get(&1, :id) == tab_id)
    ) or
      Enum.any?(children, &sections_tab?(&1, sections_id, tab_id))
  end

  defp sections_tab?(%{children: children}, sections_id, tab_id) when is_list(children),
    do: Enum.any?(children, &sections_tab?(&1, sections_id, tab_id))

  defp sections_tab?(_node, _sections_id, _tab_id), do: false

  @spec node_where(struct() | nil) :: term()
  defp node_where(%{where: where}), do: where
  defp node_where(_node), do: nil

  @spec where_list(term()) :: list()
  defp where_list(nil), do: []
  defp where_list(conditions) when is_list(conditions), do: conditions
  defp where_list(conditions) when is_non_struct_map(conditions), do: Map.to_list(conditions)
  defp where_list(condition), do: [condition]

  @spec ensure_component_record(struct() | nil, Socket.t()) :: struct()
  defp ensure_component_record(nil, socket), do: raise_missing_record(socket)
  defp ensure_component_record(record, _socket), do: record

  @spec raise_missing_record(Socket.t()) :: no_return()
  defp raise_missing_record(socket) do
    raise ArgumentError,
          "component #{inspect(socket.assigns.id)} needs a record: " <>
            "give it entity or an entity_id that exists"
  end

  @spec open_action(binary()) :: :show | :edit
  defp open_action("show"), do: :show
  defp open_action("edit"), do: :edit

  @spec bind_resource(atom() | nil, module(), module(), :index | :form | :show) :: map()
  defp bind_resource(nil, _view, _component, _layout_type), do: %{}

  defp bind_resource(resource, view, component, layout_type) do
    if not function_exported?(view, :auix_configurations, 0) do
      raise ArgumentError,
            "#{inspect(view)} declares no auix_create_ui; it renders #{inspect(component)} " <>
              "with resource: #{inspect(resource)}, which is resolved there"
    end

    configurations = view.auix_configurations()
    kind = component_kind(layout_type)

    case Map.fetch(configurations, resource) do
      {:ok, %{artifacts: %{^kind => ^component}}} ->
        component_binding(configurations, resource, layout_type)

      {:ok, _configuration} ->
        raise ArgumentError,
              "#{inspect(view)} does not pair #{inspect(resource)} with #{inspect(component)}; " <>
                "declare it in its auix_create_ui with use:"

      :error ->
        raise ArgumentError, "unknown resource #{inspect(resource)} in #{inspect(view)}"
    end
  end

  @spec component_kind(:index | :form | :show) :: atom()
  defp component_kind(:index), do: :index_component
  defp component_kind(:form), do: :form_component
  defp component_kind(:show), do: :show_component

  # The options each generator compiles into its module.
  @spec binding_opts(map(), :index | :form | :show) :: map()
  defp binding_opts(opts, :index), do: ModulesGenerator.remove_omitted_fields(opts)
  defp binding_opts(opts, _layout_type), do: ModulesGenerator.component_opts(opts)

  @spec invoke_upload_callback(function(), Socket.t(), term(), atom()) :: term()
  defp invoke_upload_callback(fun, socket, value, key) do
    case Function.info(fun)[:arity] do
      1 -> fun.(value)
      2 -> fun.(socket, value)
      3 -> fun.(socket, value, key)
      _ -> :no_download
    end
  end

  # Resolved layout fields carry the layout overrides merged over the resource field.
  @spec layout_embeds_many_fields(map()) :: list(Field.t())
  defp layout_embeds_many_fields(%{layout_tree: layout_tree}) do
    layout_tree
    |> Node.fields()
    |> Enum.map(& &1.field)
    |> Enum.filter(&embeds_many_field?/1)
  end

  defp layout_embeds_many_fields(_auix), do: []

  @spec field_expanded?(map(), boolean() | function()) :: boolean()
  defp field_expanded?(assigns, gate) when is_function(gate, 1), do: gate.(assigns) == true
  defp field_expanded?(_assigns, gate) when is_boolean(gate), do: gate
  defp field_expanded?(_assigns, _gate), do: false

  @spec field_downloadable?(Socket.t(), Upload.t(), term(), atom()) :: boolean()
  defp field_downloadable?(_socket, %Upload{download: download}, _value, _key)
       when not is_function(download),
       do: false

  defp field_downloadable?(socket, upload, value, key) do
    case upload.downloadable? do
      gate when is_function(gate) ->
        invoke_upload_callback(gate, socket, value, key) == true

      state when is_boolean(state) ->
        state

      _ ->
        false
    end
  end

  @spec field_file_info(Socket.t(), Upload.t(), term(), atom()) :: map() | nil
  defp field_file_info(_socket, %Upload{file_info: file_info}, _value, _key)
       when not is_function(file_info),
       do: nil

  defp field_file_info(_socket, _upload, nil, _key), do: nil

  defp field_file_info(socket, upload, value, key) do
    case invoke_upload_callback(upload.file_info, socket, value, key) do
      info when is_map(info) -> info
      _other -> nil
    end
  end

  @spec do_download_upload(Socket.t(), function() | nil, term(), atom()) :: Socket.t()
  defp do_download_upload(socket, download_fn, _value, _key)
       when not is_function(download_fn),
       do: socket

  defp do_download_upload(socket, _download_fn, nil, _key), do: socket

  defp do_download_upload(socket, download_fn, value, key) do
    case invoke_upload_callback(download_fn, socket, value, key) do
      {:ok, result} ->
        push_download_event(socket, result)

      :no_download ->
        socket

      {:error, reason} ->
        Phoenix.LiveView.put_flash(socket, :error, reason)
    end
  end

  @spec push_download_event(Socket.t(), map()) :: Socket.t()

  defp push_download_event(socket, %{name: name, content: content} = result) do
    base = %{name: name, data: Base.encode64(content)}

    payload =
      case result[:content_type] do
        nil -> base
        ct -> Map.put(base, :content_type, ct)
      end

    Phoenix.LiveView.push_event(socket, "auix_download", payload)
  end

  defp push_download_event(socket, content) when is_binary(content) do
    payload = %{name: dt("undefined"), data: Base.encode64(content)}

    Phoenix.LiveView.push_event(socket, "auix_download", payload)
  end

  # Reads the configured actor assign key from the first available connector in auix.
  # Returns nil for Ctx connectors (no actor_assign field) and when no connector is present.
  @spec actor_assign_key(map()) :: atom() | nil
  defp actor_assign_key(auix) do
    Enum.find_value(
      [:create_function, :update_function, :change_function, :get_function, :list_function],
      fn fn_key ->
        case Map.get(auix, fn_key) do
          %Connector{crud_spec: crud_spec} -> Map.get(crud_spec, :actor_assign)
          _ -> nil
        end
      end
    )
  end

  @spec maybe_set_related_to_new_entity(
          {atom(), [{atom(), atom() | nil}]} | nil,
          Socket.t(),
          term(),
          struct
        ) :: Socket.t()
  # A link that names a parent key no one-to-many field of a resource registered in this module
  # keeps on this one opens the record without a parent: the log says why.
  defp maybe_set_related_to_new_entity(nil, socket, _parent_id, default) do
    if socket.assigns[:live_action] == :new or socket.assigns[:action] == :new do
      Logger.warning(fn ->
        "Aurora.Uix: `related_key` and `parent_id` were ignored for a new " <>
          "#{inspect(socket.assigns[:auix][:resource_name])}: no resource registered in this " <>
          "module holds a one-to-many field that keeps that key on it. Register the parent " <>
          "resource, with its one-to-many field, in the module that serves this route."
      end)
    end

    assign_auix(socket, :entity, default)
  end

  defp maybe_set_related_to_new_entity(_parent_key, socket, parent_id, default)
       when not is_binary(parent_id),
       do: assign_auix(socket, :entity, default)

  # A new child takes the parent's key only when the parent's own read, within its `where`, finds
  # that parent: the id comes from the URL. A record read from the backend keeps its values: the key
  # is only marked read-only when it already holds that parent.
  defp maybe_set_related_to_new_entity({related_key, parents}, socket, parent_id, default) do
    cond do
      socket.assigns[:live_action] == :new or socket.assigns[:action] == :new ->
        if parent_reachable?(socket, parents, parent_id) do
          default
          |> struct(%{related_key => parent_id})
          |> then(&assign_auix(socket, :entity, &1))
          |> assign_auix(:one_to_many_related_key, related_key)
        else
          assign_auix(socket, :entity, default)
        end

      to_string(Map.get(default, related_key)) == parent_id ->
        socket
        |> assign_auix(:entity, default)
        |> assign_auix(:one_to_many_related_key, related_key)

      true ->
        assign_auix(socket, :entity, default)
    end
  end

  # The links send the value of the key the association keeps on the parent. Where that key is the
  # parent's primary key, the parent's get function reads it; otherwise its list function does,
  # by that key. Both read within the parent's `where`.
  @spec parent_reachable?(Socket.t(), [{atom(), atom() | nil}], binary()) :: boolean()
  defp parent_reachable?(%{assigns: %{auix: auix}} = socket, parents, parent_id) do
    Enum.any?(parents, fn {parent, owner_key} ->
      scope = %{configurations: auix.configurations, resource_name: parent}
      parsed_opts = auix.configurations |> Map.get(parent, %{}) |> Map.get(:parsed_opts, %{})

      case {owner_key in [nil | parent_key(parsed_opts)], parsed_opts} do
        {true, %{get_function: %Connector{} = get_function}} ->
          opts = socket |> backend_socket_opts(get_function) |> put_resource_where(scope)
          apply_get_function(get_function, parent_id, opts) != nil

        {false, %{list_function: %Connector{} = list_function}} ->
          opts = socket |> backend_socket_opts(list_function) |> put_resource_where(scope)
          where = [{owner_key, parent_id} | opts |> Keyword.get(:where) |> where_list()]

          list_function
          |> apply_list_function(Keyword.put(opts, :where, where))
          |> list_entries() != []

        _no_read ->
          false
      end
    end)
  end

  # The key of a resource, when it is a single field.
  @spec parent_key(map()) :: [atom()]
  defp parent_key(parsed_opts) do
    case parsed_opts |> Map.get(:primary_key) |> List.wrap() do
      [key] -> [key]
      _none_or_composite -> []
    end
  end

  # `related_key` comes from the URL. It is accepted only as the key a one-to-many field of a
  # resource keeps on this one: the key its new and edit links send. The resources holding that
  # field are the possible parents.
  @spec one_to_many_parent_key(map() | nil, term()) :: {atom(), [{atom(), atom() | nil}]} | nil
  defp one_to_many_parent_key(%{configurations: configurations, resource_name: name}, related_key)
       when is_binary(related_key) do
    matches =
      for {parent, configuration} <- configurations,
          %{type: :one_to_many_association, data: %{resource: ^name, related_key: key} = data} <-
            configuration
            |> Map.get(:resource_config, %{})
            |> Map.get(:fields, %{})
            |> Map.values(),
          is_atom(key) and Atom.to_string(key) == related_key,
          do: {key, {parent, Map.get(data, :owner_key)}}

    case matches do
      [] -> nil
      [{key, _parent} | _rest] -> {key, matches |> Enum.map(&elem(&1, 1)) |> Enum.uniq()}
    end
  end

  defp one_to_many_parent_key(_auix, _related_key), do: nil

  @spec navigation(Socket.t()) :: Navigation.t()
  defp navigation(socket) do
    case socket.assigns.auix[:navigation] do
      %Navigation{} = nav -> nav
      nil -> Navigation.new()
    end
  end

  # The single writer of `auix.navigation` and of the legacy keys that mirror it.
  @spec put_navigation(Socket.t(), Navigation.t()) :: Socket.t()
  defp put_navigation(socket, %Navigation{} = nav) do
    socket
    |> assign_auix(:navigation, nav)
    |> assign_auix(:routing_stack, nav.stack)
    |> maybe_assign_auix(:uri_path, nav.uri_path)
    |> maybe_assign_auix(:uri_path_id, nav.uri_path_id)
    |> maybe_assign_auix(:_current_path, nav.current_path)
    |> maybe_assign_auix(:_last_route_path, nav.last_route_path)
  end

  @spec maybe_assign_auix(Socket.t(), atom(), term()) :: Socket.t()
  defp maybe_assign_auix(socket, _key, nil), do: socket
  defp maybe_assign_auix(socket, key, value), do: assign_auix(socket, key, value)

  @spec update_navigation(Socket.t(), (Navigation.t() -> Navigation.t())) :: Socket.t()
  defp update_navigation(socket, fun) do
    socket
    |> navigation()
    |> fun.()
    |> then(&put_navigation(socket, &1))
  end

  @spec navigate_with(Socket.t(), (Navigation.t() -> {Navigation.t(), Navigation.route()})) ::
          Socket.t()
  defp navigate_with(socket, fun) do
    {nav, route} =
      socket
      |> navigation()
      |> fun.()

    socket
    |> put_navigation(nav)
    |> push_route(route)
  end

  # Every route the views follow passes here. LiveView raises for a path it does not take as
  # local, which a stored record id or a crafted URL can produce: the view goes to its index
  # instead, and stays where it is when that path is no better.
  @spec push_route(Socket.t(), Navigation.route()) :: Socket.t()
  defp push_route(socket, %{path: path} = route) do
    index_path = socket |> navigation() |> Navigation.path(:index)

    cond do
      Navigation.local_path?(path) -> push_local_route(socket, route)
      Navigation.local_path?(index_path) -> push_local_route(socket, %{route | path: index_path})
      true -> socket
    end
  end

  @spec push_local_route(Socket.t(), Navigation.route()) :: Socket.t()
  defp push_local_route(socket, %{type: :navigate, path: path}),
    do: push_navigate(socket, to: path)

  defp push_local_route(socket, %{type: :patch, path: path}) do
    if patchable?(socket, path),
      do: push_patch(socket, to: path),
      else: push_navigate(socket, to: path)
  end

  # LiveView patches only to a path its own root view serves in the same live session, and raises
  # for any other. A path that reaches another view, or no route, navigates instead: LiveView
  # turns that into a redirect.
  @spec patchable?(Socket.t(), binary()) :: boolean()
  defp patchable?(%Socket{router: router, view: view} = socket, path)
       when is_atom(router) and not is_nil(router) do
    %URI{path: route_path} = URI.parse(path)

    segments =
      for segment <- String.split(route_path || "", "/"), segment != "", do: URI.decode(segment)

    case Phoenix.Router.route_info(
           router,
           "GET",
           strip_script_name(socket, segments),
           host(socket)
         ) do
      %{phoenix_live_view: {^view, _action, _opts, live_session}} ->
        same_live_session?(socket, live_session)

      _route ->
        false
    end
  end

  defp patchable?(_socket, _path), do: false

  # An endpoint served under a URL path prefix (`url: [path: "/app"]`) shows that prefix in the
  # path the view sees, while the router matches without it: LiveView strips it the same way.
  @spec strip_script_name(Socket.t(), [binary()]) :: [binary()]
  defp strip_script_name(%Socket{endpoint: endpoint}, segments)
       when is_atom(endpoint) and not is_nil(endpoint) do
    script_name = endpoint.script_name()

    case Enum.split(segments, length(script_name)) do
      {^script_name, rest} -> rest
      _no_prefix -> segments
    end
  end

  defp strip_script_name(_socket, segments), do: segments

  @spec host(Socket.t()) :: binary() | nil
  defp host(%Socket{host_uri: %URI{host: host}}), do: host
  defp host(_socket), do: nil

  @spec same_live_session?(Socket.t(), map()) :: boolean()
  defp same_live_session?(%Socket{private: private}, %{name: name}),
    do: Map.get(private, :live_session_name, name) == name

  defp same_live_session?(_socket, _live_session), do: true

  # Read from table
  @spec get_many_to_one_select_option(map(), term()) :: tuple()
  defp get_many_to_one_select_option(
         %{field: %{option_label: option_label, data: %{related_key: related_key}}},
         entity
       )
       when is_atom(option_label) and not is_nil(option_label) do
    {Map.get(entity, option_label), Map.get(entity, related_key)}
  end

  defp get_many_to_one_select_option(
         %{field: %{option_label: option_label, data: %{related_key: related_key}}},
         entity
       )
       when is_function(option_label, 1) do
    {option_label.(entity), Map.get(entity, related_key)}
  end

  defp get_many_to_one_select_option(
         %{field: %{option_label: option_label, data: %{related_key: related_key}}} = assigns,
         entity
       )
       when is_function(option_label, 2) do
    {option_label.(assigns, entity), Map.get(entity, related_key)}
  end

  defp get_many_to_one_select_option(%{field: %{data: %{related_key: related_key}}}, entity) do
    {entity |> Map.get(related_key) |> to_string(), Map.get(entity, related_key)}
  end

  @spec maybe_add_nil_option(keyword()) :: keyword()
  defp maybe_add_nil_option(options) do
    if Enum.any?(options, fn {key, _value} -> is_nil(key) end) do
      options
    else
      [{nil, nil} | options]
    end
  end

  @spec flatten_error_messages(map() | list() | binary(), [atom() | binary()]) :: [binary()]
  defp flatten_error_messages(errors, path) when is_map(errors) do
    Enum.flat_map(errors, fn {field, detail} ->
      flatten_error_messages(detail, [field | path])
    end)
  end

  defp flatten_error_messages(errors, path) when is_list(errors) do
    Enum.flat_map(errors, &flatten_error_messages(&1, path))
  end

  defp flatten_error_messages(message, path) when is_binary(message) do
    ["#{path |> Enum.reverse() |> Enum.join(".")}: #{message}"]
  end

  @spec maybe_update_source(map(), atom() | binary()) :: map()
  defp maybe_update_source(%{source: %{name: _name, id: _id} = source} = data, form_name)
       when is_struct(source) do
    source
    |> struct(%{name: form_name, id: form_name})
    |> update_source_in_data(data)
  end

  defp maybe_update_source(%{source: %{name: _name, id: _id} = source} = data, form_name)
       when is_non_struct_map(source) do
    source
    |> Map.merge(%{name: form_name, id: form_name})
    |> update_source_in_data(data)
  end

  defp maybe_update_source(data, _form_name), do: data

  @spec update_source_in_data(map(), map()) :: map()
  defp update_source_in_data(source, data) when is_struct(data) do
    struct(data, %{source: source})
  end

  defp update_source_in_data(source, data) when is_non_struct_map(data) do
    Map.put(data, :source, source)
  end
end
