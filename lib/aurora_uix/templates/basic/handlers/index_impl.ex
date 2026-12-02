defmodule Aurora.Uix.Templates.Basic.Handlers.IndexImpl do
  @moduledoc """
  Behaviour and macro for implementing index page handlers in Aurora UIX LiveView templates.

  Provides a set of callbacks and a `__using__/1` macro to standardize the handling of mount,
  parameter changes, events, info messages, and action application for index pages.

  ## Key Features

  - Defines required callbacks for index page lifecycle and event handling
  - Supplies a macro to inject default implementations and imports for LiveView modules
  - Integrates with Aurora UIX context and module generators for dynamic entity management
  - Supports streaming, patching, and navigation for index resources
  - Handles pagination, filtering, column-header sorting, and item selection for large datasets
  - Provides async operations for bulk actions (select all, delete all)
  - Subscribes to its schema's `Aurora.Uix.Events` topic when connected, publishes its own deletes, and answers the `refresh` and `reset_selection` commands

  ## Key Constraints

  - Expects the `:auix` assign to be present in the LiveView socket
  - Designed for use with Phoenix LiveView and Aurora UIX context modules
  - Assumes certain structure in the `auix` assign (e.g., `modules.context`, `source_key`, etc.)
  - Requires resource modules to implement CRUD operations via Aurora.Uix.Integration.Crud
  - Built-in publishers use `broadcast_from`, so the view that made a change refreshes locally and never receives its own event
  - The list itself is run by Aurora.Uix.Templates.Basic.Handlers.IndexList.
  """
  use Aurora.Uix.GettextResolver

  import Aurora.Uix.Integration.Crud
  import Aurora.Uix.Templates.Basic.Helpers
  import Phoenix.LiveView

  alias Aurora.Ctx.Pagination
  alias Aurora.Uix.Event
  alias Aurora.Uix.Events
  alias Aurora.Uix.Integration.Connector
  alias Aurora.Uix.Layout.Node
  alias Aurora.Uix.Navigation
  alias Aurora.Uix.Templates.Basic.Actions.Index, as: IndexActions
  alias Aurora.Uix.Templates.Basic.Handlers.FormImpl
  alias Aurora.Uix.Templates.Basic.Handlers.IndexImpl
  alias Aurora.Uix.Templates.Basic.Handlers.IndexList
  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers
  alias Aurora.Uix.Templates.Basic.Renderer
  alias Aurora.Uix.Templates.Basic.Renderers.OneToMany

  alias Phoenix.LiveView
  alias Phoenix.LiveView.Socket

  @doc """
  Initializes the LiveView socket for the index page.

  ## Parameters
  - `params` (map()) - URL/query parameters.
  - `session` (map()) - Session data.
  - `socket` (Socket.t()) - LiveView socket with `:auix` assigns.

  ## Returns
  `{:ok, Socket.t()}` - The initialized socket with streamed entities from context.
  """
  @callback auix_mount(params :: map(), session :: map(), socket :: Socket.t()) ::
              {:ok, Socket.t()}

  @doc """
  Handles URL parameter changes: stores the current path and builds the routing stack.
  `auix_apply_action/2` runs after it.

  ## Parameters
  - `params` (map()) - URL/query parameters.
  - `url` (binary()) - Current URL.
  - `socket` (Socket.t()) - LiveView socket with `:auix` assigns.

  ## Returns
  `{:noreply, Socket.t()}` - Updated socket with the current path and routing stack.
  """
  @callback auix_handle_params(params :: map(), url :: binary(), socket :: Socket.t()) ::
              {:noreply, Socket.t()}

  @doc """
  Internally handles all LiveView events for the index page.

  ## Parameters
  - `event` (binary()) - Event name.
  - `params` (map()) - Event parameters.
  - `socket` (Socket.t()) - LiveView socket.

  ## Returns
  `{:noreply, Socket.t()}` - Updated socket after event handling.
  """
  @callback auix_handle_event(
              event :: binary(),
              params :: map(),
              socket :: Socket.t()
            ) ::
              {:noreply, Socket.t()}

  @doc """
  Handles info messages for the index LiveView.

  ## Parameters
  - `message` (term()) - Info message.
  - `socket` (Socket.t()) - LiveView socket.

  ## Returns
  `{:noreply, Socket.t()}` - Updated socket after handling message.
  """
  @callback auix_handle_info(message :: term(), socket :: Socket.t()) ::
              {:noreply, Socket.t()}

  @doc """
  Handles async task results for the index LiveView.

  ## Parameters
  - `task` (atom()) - Task name.
  - `result` (term()) - Async task result.
  - `socket` (Socket.t()) - LiveView socket.

  ## Returns
  `{:noreply, Socket.t()}` - Updated socket after handling async result.
  """
  @callback auix_handle_async(task :: atom(), result :: term(), socket :: Socket.t()) ::
              {:noreply, Socket.t()}

  @doc """
  Applies the given action to the socket.

  ## Parameters
  - `socket` (Socket.t()) - LiveView socket.
  - `params` (map()) - Action parameters.

  ## Returns
  Socket.t() - Updated socket with action-specific assigns.
  """
  @callback auix_apply_action(
              socket :: Socket.t(),
              params :: map()
            ) ::
              Socket.t()

  @doc """
  Deprecated name of `c:auix_apply_action/2`, removed in 0.3.

  The default `auix_apply_action/2` calls it, so an existing override keeps working. Override
  `c:auix_apply_action/2` instead.
  """
  @doc deprecated: "Override auix_apply_action/2 instead"
  @callback apply_action(
              socket :: Socket.t(),
              params :: map()
            ) ::
              Socket.t()

  @list_events IndexList.events()

  defmacro __using__(_opts) do
    quote do
      @behaviour IndexImpl
      @behaviour Phoenix.LiveView

      import Aurora.Uix.Templates.Basic.Helpers
      import Phoenix.LiveView

      alias Aurora.Uix.Templates.Basic.Handlers.IndexImpl
      alias Aurora.Uix.Templates.Basic.ModulesGenerator
      alias Aurora.Uix.Templates.Basic.Renderer

      @doc false
      @impl LiveView
      @spec mount(map(), map(), Socket.t()) :: {:ok, Socket.t()}
      def mount(params, session, socket), do: auix_mount(params, session, socket)

      @doc false
      @impl LiveView
      @spec handle_params(map(), binary(), Socket.t()) :: {:noreply, Socket.t()}
      def handle_params(params, url, socket) do
        {:noreply,
         params
         |> auix_handle_params(url, socket)
         |> elem(1)
         |> then(&auix_apply_action(&1, params))}
      end

      @doc false
      @impl LiveView
      @spec handle_event(binary(), term(), Socket.t()) :: {:noreply, Socket.t()}
      def handle_event(event, params, socket), do: auix_handle_event(event, params, socket)

      @doc false
      @impl LiveView
      @spec handle_info(term(), Socket.t()) :: {:noreply, Socket.t()}
      def handle_info(input, socket), do: auix_handle_info(input, socket)

      @doc false
      @impl LiveView
      @spec handle_async(atom(), term(), Socket.t()) :: {:noreply, Socket.t()}
      def handle_async(task, result, socket), do: auix_handle_async(task, result, socket)

      @doc false
      @impl IndexImpl
      defdelegate auix_mount(params, session, socket), to: IndexImpl

      @doc false
      @impl IndexImpl
      defdelegate auix_handle_params(params, url, socket), to: IndexImpl

      @doc false
      @impl IndexImpl
      defdelegate auix_handle_event(event, params, socket), to: IndexImpl

      @doc false
      @impl IndexImpl
      defdelegate auix_handle_info(message, socket), to: IndexImpl

      @doc false
      @impl IndexImpl
      defdelegate auix_handle_async(task, result, socket), to: IndexImpl

      @doc false
      @impl IndexImpl
      def auix_apply_action(socket, params), do: apply_action(socket, params)

      @doc false
      @impl IndexImpl
      defdelegate apply_action(socket, params), to: IndexImpl, as: :auix_apply_action

      defoverridable Phoenix.LiveView
      defoverridable auix_mount: 3
      defoverridable auix_handle_params: 3
      defoverridable auix_handle_event: 3
      defoverridable auix_handle_info: 2
      defoverridable auix_handle_async: 3
      defoverridable auix_apply_action: 2
      defoverridable apply_action: 2
    end
  end

  @doc """
  Initializes the LiveView socket for the index page by streaming entities.

  ## Parameters
  - `params` (map()) - URL/query parameters.
  - `session` (map()) - Session data.
  - `socket` (Socket.t()) - LiveView socket with `:auix` assigns.

  ## Returns
  `{:ok, Socket.t()}` - The initialized socket with streamed entities from context.
  """
  @spec auix_mount(map(), map(), Socket.t()) :: {:ok, Socket.t()}
  def auix_mount(params, _session, %{assigns: %{auix: auix}} = socket) do
    form_component = auix.artifacts.form_component
    show_component = auix.artifacts.show_component

    index_form_id = "auix-index-form-#{auix.module}-#{auix.layout_type}"

    {
      :ok,
      socket
      |> subscribe_to_changes()
      |> assign_auix(:form_component, form_component)
      |> assign_auix(:show_component, show_component)
      |> assign_auix(:index_form_id, index_form_id)
      |> assign_auix(:item_index, -1)
      |> assign_auix(:_myself, nil)
      |> IndexList.init(params, &IndexActions.set_actions/1)
    }
  end

  @doc """
  Handles URL parameter changes and updates socket state.

  Stores the current path and builds the routing stack.
  `auix_apply_action/2` runs after it and applies the current action.

  ## Parameters
  - `params` (map()) - URL/query parameters.
  - `url` (binary()) - Current URL.
  - `socket` (Socket.t()) - LiveView socket with `:auix` assigns.

  ## Returns
  `{:noreply, Socket.t()}` - Updated socket with the current path and routing stack.
  """
  @spec auix_handle_params(map(), binary(), Socket.t()) :: {:noreply, Socket.t()}
  def auix_handle_params(params, url, socket) do
    {:noreply,
     socket
     |> assign_auix(:enable_viewport?, true)
     |> assign_auix_current_path(url)
     |> assign_auix_uri_path()
     |> assign_auix_index_new_link()
     |> assign_index_routing_stack(params)
     |> render_with(&Renderer.render/1)}
  end

  @doc """
  Handles LiveView events for the index page.

  Supports delete events with custom context/functions or default auix context,
  forward/back navigation events, routing events, filtering, pagination, and selection.

  ## Parameters
  - `event` (binary()) - Event name.
  - `params` (map()) - Event parameters.
  - `socket` (Socket.t()) - LiveView socket.

  ## Returns
  `{:noreply, Socket.t()}` - Updated socket after event handling.
  """
  @spec auix_handle_event(binary(), term(), Socket.t()) :: {:noreply, Socket.t()}
  # An event value that is not a map, which a hook can push, is not one of these events. A handler
  # of the host's own sees it first.
  def auix_handle_event(_event, params, socket) when not is_map(params), do: {:noreply, socket}

  # A one-to-many child is deleted through `auix_delete_child` below. A legacy `"delete"` that still
  # carries `get_function`/`delete_function` is ignored: those references are never read from the
  # client, and the event must not fall through to the row-delete clause and remove a record by id.
  def auix_handle_event("delete", %{"get_function" => _}, socket), do: {:noreply, socket}
  def auix_handle_event("delete", %{"delete_function" => _}, socket), do: {:noreply, socket}

  # Deletes a child of the one-to-many list open in the form. The child resource and its CRUD
  # functions are resolved from the server's own configuration, never from the client, and the
  # record is deleted only when that list can reach it: it belongs to the parent being edited and
  # matches the list's `where`.
  def auix_handle_event(
        "auix_delete_child",
        %{"id" => id, "association" => association},
        %{assigns: %{live_action: action, auix: %{entity: parent, navigation: nav} = auix}} =
          socket
      )
      when action in [:edit, :show_edit] and parent != nil and is_binary(association) do
    socket =
      with %{data: %{resource: child_resource}} = field <-
             find_one_to_many_field(auix, association),
           layout_field = one_to_many_layout_field(auix, field),
           true <- child_row_delete?(layout_field),
           [_ | _] = rows_where <- one_to_many_rows_where(layout_field, parent, field, auix),
           %{
             get_function: %Connector{} = get_fun,
             delete_function: %Connector{} = delete_fun,
             list_function: %Connector{} = list_fun,
             primary_key: child_primary_key
           } <- child_parsed_opts(auix, child_resource),
           get_opts = backend_socket_opts(socket, get_fun),
           child = apply_get_function(get_fun, id, get_opts),
           scope = %{list_function: list_fun, primary_key: child_primary_key, where: rows_where},
           true <- IndexList.reachable?(child, scope, backend_socket_opts(socket, list_fun)),
           delete_opts = backend_socket_opts(socket, delete_fun),
           {:ok, _deleted} <- apply_delete_function(delete_fun, child, delete_opts) do
        publish_child_deleted(child)

        socket
        |> put_flash(:info, dt("Item deleted successfully"))
        |> patch_or_navigate(nav.current_path)
      else
        _ -> socket
      end

    {:noreply, socket}
  end

  def auix_handle_event("auix_delete_child", _params, socket), do: {:noreply, socket}

  def auix_handle_event(
        "delete",
        %{"id" => id},
        %{assigns: %{auix: _auix, streams: _streams}} = socket
      ) do
    case IndexList.delete(socket, id) do
      {socket, []} -> {:noreply, put_flash(socket, :error, dt("Item could not be deleted"))}
      {socket, _ids} -> {:noreply, put_flash(socket, :info, dt("Item deleted successfully"))}
    end
  end

  def auix_handle_event(
        "auix_route_forward",
        %{"route_type" => "navigate", "route_path" => path},
        socket
      ) do
    if Navigation.local_path?(path),
      do: {:noreply, auix_route_forward(socket, to: path)},
      else: {:noreply, socket}
  end

  def auix_handle_event(
        "auix_route_forward",
        %{"route_type" => "patch", "route_path" => path},
        socket
      ) do
    if Navigation.local_path?(path),
      do: {:noreply, auix_route_forward(socket, patch: path)},
      else: {:noreply, socket}
  end

  def auix_handle_event("auix_route_back", _params, socket) do
    {:noreply,
     socket
     |> IndexList.load_items()
     |> auix_route_back()}
  end

  def auix_handle_event(event, params, socket) when event in @list_events,
    do: IndexList.handle_event(event, params, socket)

  def auix_handle_event(
        "pagination_to_page",
        %{"page" => page},
        %{assigns: %{auix: %{pagination: %Pagination{}, navigation: nav}}} = socket
      ) do
    case IndexList.page_number(page) do
      nil ->
        {:noreply, socket}

      page ->
        {:noreply,
         auix_route_forward(socket, patch: "#{Navigation.path(nav, :index)}?page=#{page}")}
    end
  end

  def auix_handle_event("pagination_to_page", _params, socket), do: {:noreply, socket}

  def auix_handle_event(
        "pagination_previous",
        params,
        %{
          assigns: %{
            auix: %{
              pagination: %Pagination{} = pagination,
              layout_options: %{pagination_disabled?: pagination_disabled?},
              navigation: nav
            }
          }
        } = socket
      ) do
    if pagination_disabled? or Map.get(params, "pagination_disabled?") do
      {:noreply, paginate(socket, pagination.page - 1, Map.get(params, "items_per_page"))}
    else
      {:noreply,
       auix_route_forward(socket,
         patch: "#{Navigation.path(nav, :index)}?page=#{IndexList.previous_page(pagination)}"
       )}
    end
  end

  def auix_handle_event("pagination_previous", _params, socket), do: {:noreply, socket}

  def auix_handle_event(
        "pagination_next",
        params,
        %{
          assigns: %{
            auix: %{
              pagination: %Pagination{} = pagination,
              layout_options: %{pagination_disabled?: pagination_disabled?},
              navigation: nav
            }
          }
        } = socket
      ) do
    if pagination_disabled? or Map.get(params, "pagination_disabled?") do
      {:noreply, paginate(socket, pagination.page + 1, Map.get(params, "items_per_page"))}
    else
      {:noreply,
       auix_route_forward(socket,
         patch: "#{Navigation.path(nav, :index)}?page=#{IndexList.next_page(pagination)}"
       )}
    end
  end

  def auix_handle_event("pagination_next", _params, socket), do: {:noreply, socket}

  def auix_handle_event(
        "read_indexed_entry",
        %{"page" => new_page, "index" => index},
        socket
      ) do
    with int_new_page when is_integer(int_new_page) <- IndexList.page_number(new_page),
         int_index when is_integer(int_index) <- entry_index(index) do
      %{assigns: %{auix: %{primary_keys: primary_keys, navigation: nav}}} =
        new_socket = IndexList.load_page(socket, int_new_page)

      case Map.get(primary_keys, int_index) do
        nil ->
          {:noreply, new_socket}

        id ->
          found_id =
            id
            |> List.first()
            |> elem(1)

          {:noreply,
           patch_or_navigate(new_socket, Navigation.path(nav, record_action(socket), found_id))}
      end
    else
      _invalid -> {:noreply, socket}
    end
  end

  # An event the defaults do not handle, or a known one whose parameters do not match, comes from
  # a client that is not this page: it is ignored instead of stopping the view.
  def auix_handle_event(_event, _params, socket), do: {:noreply, socket}

  @doc """
  Handles info messages for the LiveView. Re-reads the current page after a save notification, an
  `%Aurora.Uix.Event{}` on the schema's topic (dropping deleted ids from the selection first;
  an open show of an affected record re-reads it on `:updated` and closes on `:deleted`, and an
  open form on an affected record shows a flash), or the `refresh` command; the `reset_selection`
  command clears the selection, then re-reads. The intent `{:read_indexed_entry, navigation}` of a
  form's record navigator moves to that record, as the navigator event does.
  Other messages are ignored.

  ## Parameters
  - `event_info` (term()) - Info message: `{component, {:saved, entity}}`, an
    `%Aurora.Uix.Event{}`, or an `Aurora.Uix.Events` command.
  - `socket` (Socket.t()) - LiveView socket.

  ## Returns
  `{:noreply, Socket.t()}` - Updated socket with the current page refreshed or unchanged.
  """
  @spec auix_handle_info(term(), Socket.t()) :: {:noreply, Socket.t()}
  def auix_handle_info(
        {_component, {:saved, _entity}},
        %{assigns: %{auix: _auix, streams: _streams}} = socket
      ) do
    {:noreply, IndexList.refresh_current_page(socket)}
  end

  def auix_handle_info(%Event{} = event, socket) do
    {:noreply,
     socket
     |> IndexList.apply_event(event)
     |> react_to_open_entity(event)}
  end

  def auix_handle_info({Events, :refresh}, socket),
    do: {:noreply, IndexList.refresh_current_page(socket)}

  def auix_handle_info({Events, :reset_selection}, socket) do
    {:noreply, IndexList.reset_selection(socket)}
  end

  def auix_handle_info({FormImpl, {:flash, flash}}, socket),
    do: {:noreply, assign_auix(socket, :_form_flash, flash)}

  def auix_handle_info(
        {Aurora.Uix, _component_id, {:saved, entity}},
        %{assigns: %{auix: auix, live_action: action}} = socket
      ) do
    {:noreply,
     socket
     |> clear_flash()
     |> put_flash(:info, FormImpl.saved_message(auix.name, action))
     |> route_after_save(entity, action)}
  end

  def auix_handle_info({Aurora.Uix, _component_id, {:read_indexed_entry, navigation}}, socket),
    do: auix_handle_event("read_indexed_entry", navigation, socket)

  def auix_handle_info({Aurora.Uix, _component_id, {:closed}}, %{assigns: %{auix: auix}} = socket) do
    {:noreply,
     socket
     |> put_form_flash(Map.get(auix, :_form_flash, %{}))
     |> auix_route_back_from(Map.get(auix, :_current_path) || "")}
  end

  def auix_handle_info(_input, socket) do
    {:noreply, socket}
  end

  @doc """
  Handles async results for selection operations.

  Selecting all items in large datasets is time consuming, therefore it is handled asynchronously.

  ## Parameters
  - `task` (atom()) - Task name (`:auix_selection_toggle_all` or `:auix_selection_delete_all`).
  - `result` (term()) - Result of the async task.
  - `socket` (Socket.t()) - LiveView socket.

  ## Returns
  `{:noreply, Socket.t()}` - Updated socket with the new selection.
  """
  @spec auix_handle_async(atom(), term(), Socket.t()) :: {:noreply, Socket.t()}
  def auix_handle_async(task, result, socket), do: IndexList.handle_async(task, result, socket)

  @doc """
  Applies the given action to the socket state.

  Handles `:edit`, `:show`, `:show_edit` actions by fetching and assigning entity (or, when no record
  matches the id, flashing an error and patching back to the index), `:new` action
  by creating new entity, and `:index` action by clearing entity assignment or paginating.

  ## Parameters
  - `socket` (Socket.t()) - LiveView socket.
  - `params` (map()) - Action parameters containing entity ID for actions that require it.

  ## Returns
  Socket.t() - Updated socket with action-specific entity assignment.
  """
  @spec auix_apply_action(Socket.t(), map()) :: Socket.t()
  def auix_apply_action(
        %{assigns: %{auix: auix, live_action: live_action}} = socket,
        %{"id" => id} = params
      )
      when live_action in [:edit, :show, :show_edit] do
    get_opts =
      socket
      |> backend_socket_opts(auix.get_function)
      |> Keyword.put(:preload, auix.preload)

    socket
    |> IndexList.get_reachable(id, get_opts)
    |> assign_record_entity(socket, params)
  end

  def auix_apply_action(%{assigns: %{auix: auix, live_action: :new}} = socket, params) do
    new_opts =
      socket
      |> backend_socket_opts(auix.new_function)
      |> Keyword.put(:preload, auix.preload)

    new_entity = apply_new_function(auix.new_function, %{}, new_opts)

    socket
    |> assign_new_entity(params, new_entity)
    |> assign_item_index()
    |> assign_live_component()
  end

  def auix_apply_action(%{assigns: %{live_action: :index}} = socket, %{"page" => page}) do
    case IndexList.page_number(page) do
      nil -> assign_auix(socket, :entity, nil)
      page -> paginate(socket, page, nil)
    end
  end

  def auix_apply_action(%{assigns: %{live_action: :index}} = socket, _params) do
    assign_auix(socket, :entity, nil)
  end

  @doc """
  Deprecated name of `auix_apply_action/2`, removed in 0.3.

  ## Parameters
  - `socket` (Socket.t()) - LiveView socket.
  - `params` (map()) - Action parameters.

  ## Returns
  Socket.t() - What `auix_apply_action/2` returns.
  """
  @deprecated "Use auix_apply_action/2 instead"
  @spec apply_action(Socket.t(), map()) :: Socket.t()
  def apply_action(socket, params), do: auix_apply_action(socket, params)

  ## PRIVATE

  # The parent one-to-many field whose key matches the client-supplied association name. Only the
  # resource's own fields are consulted, and the name is compared as a string, so no atom is created
  # from client input.
  @spec find_one_to_many_field(map(), binary()) :: map() | nil
  defp find_one_to_many_field(auix, association) do
    auix.configurations
    |> Map.get(auix.resource_name, %{})
    |> Map.get(:resource_config, %{})
    |> Map.get(:fields, %{})
    |> Map.values()
    |> Enum.find(fn
      %{type: :one_to_many_association, key: key} -> to_string(key) == association
      _field -> false
    end)
  end

  # The `where` of the one-to-many list the form renders, built as `OneToMany.load_rows/1` builds
  # it: the `where` of the form's layout field, or else the one of the field's `query_opts`.
  @spec one_to_many_rows_where(struct() | nil, struct(), map(), map()) :: list()
  defp one_to_many_rows_where(layout_field, parent, %{data: data} = field, auix) do
    query_opts = Map.get(field, :query_opts) || []
    field_where = (layout_field && layout_field.where) || query_opts[:where]

    OneToMany.rows_where(
      parent,
      data.owner_key,
      data.related_key,
      OneToMany.child_where(auix, field, field_where)
    )
  end

  # The node of the one-to-many field in the form layout, holding its `where` and its actions.
  @spec one_to_many_layout_field(map(), map()) :: struct() | nil
  defp one_to_many_layout_field(auix, %{key: key}) do
    auix.configurations
    |> get_in([auix.resource_name, :layout_trees, :form])
    |> List.wrap()
    |> Node.fields()
    |> Enum.find(&(&1.key == key))
  end

  # Only a list the form shows, with its row delete kept, deletes: a field the form layout leaves
  # out, or whose row delete it removed, refuses the event, which a client can still send.
  @spec child_row_delete?(struct() | nil) :: boolean()
  defp child_row_delete?(nil), do: false

  defp child_row_delete?(layout_field),
    do: {:remove_row_action, :default_row_delete} not in layout_field.actions

  # The compiled options of a related resource, holding its CRUD connectors.
  @spec child_parsed_opts(map(), atom()) :: map()
  defp child_parsed_opts(auix, resource) do
    auix.configurations
    |> Map.get(resource, %{})
    |> Map.get(:parsed_opts, %{})
  end

  # A record that does not exist, typically a stale link or a typed URL, has nothing to show or
  # edit, so the view returns to the index instead of rendering a nil entity.
  @spec assign_record_entity(struct() | nil, Socket.t(), map()) :: Socket.t()
  defp assign_record_entity(nil, %{assigns: %{auix: %{navigation: nav}}} = socket, _params) do
    socket
    |> assign_auix(:entity, nil)
    |> put_flash(:error, dt("Item not found"))
    |> patch_or_navigate(Navigation.path(nav, :index))
  end

  defp assign_record_entity(entity, socket, params) do
    socket
    |> assign_new_entity(params, entity)
    |> assign_item_index()
    |> assign_live_component()
  end

  # Mirrors `FormImpl.conditional_route_back/3`. The navigation of the form has no current path,
  # hence the empty one.
  @spec route_after_save(Socket.t(), struct(), atom()) :: Socket.t()
  defp route_after_save(%{assigns: %{auix: auix}} = socket, entity, :new) do
    binding = BasicHelpers.component_binding(auix.configurations, auix.resource_name, :form)

    if binding.one2many_rendered?,
      do:
        auix_route_back_to_edit(socket, BasicHelpers.primary_key_value(entity, auix.primary_key)),
      else: auix_route_back_from(socket, "")
  end

  defp route_after_save(socket, _entity, _action), do: auix_route_back_from(socket, "")

  # A redirect carries the flash put in the same callback, so the flash of the form is put here.
  @spec put_form_flash(Socket.t(), map()) :: Socket.t()
  defp put_form_flash(socket, flash) do
    Enum.reduce(flash, clear_flash(socket), fn {kind, message}, acc ->
      put_flash(acc, kind, message)
    end)
  end

  @spec subscribe_to_changes(Socket.t()) :: Socket.t()
  defp subscribe_to_changes(%{assigns: %{auix: auix}} = socket) do
    if connected?(socket), do: :ok = auix |> IndexList.resource_schema() |> Events.subscribe()
    socket
  end

  @spec publish_child_deleted(struct()) :: :ok | {:error, term()}
  defp publish_child_deleted(%schema{} = entity) do
    ids = [BasicHelpers.primary_key_value(entity, schema.__schema__(:primary_key))]
    Events.deleted(schema, ids, from: self())
  end

  @spec react_to_open_entity(Socket.t(), Event.t()) :: Socket.t()
  defp react_to_open_entity(
         %{assigns: %{live_action: live_action, auix: auix}} = socket,
         %Event{action: action, ids: ids}
       )
       when live_action in [:show, :edit, :show_edit] and action in [:updated, :deleted] do
    entity_id = BasicHelpers.primary_key_value(auix.entity, auix.primary_key)

    if not is_nil(entity_id) and entity_id in ids,
      do: react_to_change(socket, live_action, action, entity_id),
      else: socket
  end

  defp react_to_open_entity(socket, _event), do: socket

  @spec react_to_change(Socket.t(), atom(), Event.action(), term()) :: Socket.t()
  # The record is read again within the index's `where`: an update that moves it out closes the
  # view, the form too, so it cannot save the record again.
  defp react_to_change(%{assigns: %{auix: auix}} = socket, live_action, :updated, entity_id) do
    get_opts =
      socket
      |> backend_socket_opts(auix.get_function)
      |> Keyword.put(:preload, auix.preload)

    case {IndexList.get_reachable(socket, entity_id, get_opts), live_action} do
      {nil, _live_action} -> assign_record_entity(nil, socket, %{})
      {entity, :show} -> assign_auix(socket, :entity, entity)
      {_entity, _form_action} -> put_flash(socket, :info, "#{auix.name} updated successfully")
    end
  end

  defp react_to_change(
         %{assigns: %{auix: %{navigation: nav}}} = socket,
         :show,
         :deleted,
         _entity_id
       ) do
    socket
    |> put_flash(:info, dt("Item deleted successfully"))
    |> patch_or_navigate(Navigation.path(nav, :index))
  end

  defp react_to_change(socket, _form_action, :deleted, _entity_id),
    do: put_flash(socket, :info, dt("Item deleted successfully"))

  @spec paginate(Socket.t(), integer(), integer() | nil) :: Socket.t()
  defp paginate(
         %{
           assigns: %{
             live_action: :index,
             auix: %{pagination: %{per_page: per_page}}
           }
         } = socket,
         page,
         items_per_page
       )
       when is_nil(items_per_page) or items_per_page == per_page do
    socket
    |> IndexList.paginate(page, items_per_page)
    |> assign_auix(:entity, nil)
  end

  # This one will be triggered if the items_per_page is changed.
  # That is a typical case when the elements are rendered in a small device, and fallback to infinity scroll.
  defp paginate(%{assigns: %{live_action: :index}} = socket, page, items_per_page) do
    IndexList.paginate(socket, page, items_per_page)
  end

  # Only the index lists; a pagination event on a record route changes nothing.
  defp paginate(socket, _page, _items_per_page), do: socket

  # The position of a record-navigator entry, sent by the client as a number or its text.
  @spec entry_index(term()) :: integer() | nil
  defp entry_index(index) when is_integer(index), do: index

  defp entry_index(index) when is_binary(index) do
    case Integer.parse(index) do
      {int_index, ""} -> int_index
      _invalid -> nil
    end
  end

  defp entry_index(_index), do: nil

  @spec assign_live_component(Socket.t()) :: Socket.t()
  defp assign_live_component(%{assigns: %{auix: auix, live_action: :show}} = socket) do
    socket
    |> assign_auix(:live_component, auix.artifacts.show_component)
    |> assign_auix(:live_component_binding, live_component_binding(auix, :show_component, :show))
  end

  defp assign_live_component(%{assigns: %{auix: auix}} = socket) do
    socket
    |> assign_auix(:live_component, auix.artifacts.form_component)
    |> assign_auix(:live_component_binding, live_component_binding(auix, :form_component, :form))
  end

  # A component this module generated already holds these options.
  @spec live_component_binding(map(), atom(), :form | :show) :: map()
  defp live_component_binding(%{used: used} = auix, kind, layout_type) do
    if kind in used,
      do: BasicHelpers.component_binding(auix.configurations, auix.resource_name, layout_type),
      else: %{}
  end

  @spec assign_index_routing_stack(Socket.t(), map()) :: Socket.t()
  defp assign_index_routing_stack(%{assigns: %{auix: %{navigation: nav}}} = socket, params) do
    assign_auix_routing_stack(socket, params, %{type: :patch, path: Navigation.path(nav, :index)})
  end

  @spec record_action(Socket.t()) :: :show | :edit | :show_edit
  defp record_action(%{assigns: %{live_action: :show_edit}}), do: :show_edit
  defp record_action(%{assigns: %{live_action: :edit}}), do: :edit
  defp record_action(_socket), do: :show
end
