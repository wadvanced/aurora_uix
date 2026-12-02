defmodule Aurora.Uix.Templates.Basic.Handlers.FormImpl do
  @moduledoc """
  Behaviour and macro for implementing form live view component handlers in Aurora UIX LiveView templates.

  Provides a set of callbacks and a `__using__/1` macro to standardize the handling of mount, parameter changes,
  events, info messages, and action application. Designed for use with Phoenix LiveView and
  Aurora UIX conventions.

  ## Key Features

    - Defines required callbacks for form live component lifecycle and event handling.
    - Supplies a macro to inject default implementations and imports for LiveView modules.
    - Integrates with Aurora UIX context and module generators for dynamic entity management.

  ## Key Constraints

    - Expects the `:auix` assign to be present in the LiveView socket.
    - Designed for use with Phoenix LiveView and Aurora UIX context modules.
    - Assumes certain structure in the `auix` assign (e.g., `modules.context`, `source_key`, etc.).

  """
  use Aurora.Uix.GettextResolver

  import Aurora.Uix.Integration.Crud
  import Aurora.Uix.Templates.Basic.Helpers
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView

  alias Aurora.Uix.Events
  alias Aurora.Uix.Layout.Options, as: LayoutOptions
  alias Aurora.Uix.Stack
  alias Aurora.Uix.Templates.Basic.Actions.Form, as: FormActions
  alias Aurora.Uix.Templates.Basic.Handlers.FormImpl
  alias Aurora.Uix.Templates.Basic.Handlers.FormParams
  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers
  alias Aurora.Uix.Templates.Basic.Renderer

  alias Phoenix.LiveComponent
  alias Phoenix.LiveView.Socket
  alias Phoenix.LiveView.UploadConfig

  @doc """
  Updates the form state and assigns for the LiveComponent.

  ## Parameters
  - `assigns` (map()) - Assigns containing at least `%{auix: %{entity: map(), routing_stack: Stack.t()}}`.
  - `socket` (Socket.t()) - The current LiveView socket.

  ## Returns
  `{:ok, Socket.t()}` - The updated socket with form and routing stack assigned.
  """
  @callback auix_update(assigns :: map(), socket :: Socket.t()) :: {:ok, Socket.t()}

  @doc """
  Internally handles all LiveView events for the form component.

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
  Performs the creation or update of an entity.

  Should perform the creation or update of an entity based on the current action in the socket
  assigns (`:edit` for updates, `:new` for creation).

  ## Parameters
  - `socket` (Socket.t()) - Current socket with assigns containing action type.
  - `entity_params` (map()) - Parameters conforming to the entity schema for persistence.

  ## Returns
  `{:ok, struct()}` - If the entity was correctly saved.
  `{:error, Ecto.Changeset.t()}` - If any error occurred with changeset details.
  """
  @callback save_entity(socket :: Socket.t(), entity_params :: map()) ::
              {:ok, struct()} | {:error, Ecto.Changeset.t()}

  defmacro __using__(_opts) do
    quote do
      @behaviour LiveComponent
      @behaviour FormImpl

      @doc false
      @impl LiveComponent
      @spec update(map(), Socket.t()) :: {:ok, Socket.t()}
      def update(assigns, socket), do: auix_update(assigns, socket)

      @doc false
      @impl LiveComponent
      @spec handle_event(binary(), term(), Socket.t()) :: {:noreply, Socket.t()}
      # A save value that is not a map does not come from this form.
      def handle_event("save", params, socket) when not is_map(params), do: {:noreply, socket}

      # A form whose fields all write under other names submits nothing under its own: it saves
      # with empty params, so `save_entity/2` still runs.
      def handle_event(
            "save",
            params,
            %{assigns: %{action: action, auix: auix}} = socket
          ) do
        entity_params = FormImpl.form_params(socket, Map.get(params, auix.module, %{}))

        with %{} <- entity_params,
             {:ok, consumed_params} <- FormImpl.auix_consume_uploads(socket, entity_params),
             {:ok, entity} <- save_entity(socket, consumed_params) do
          FormImpl.notify_parent({:saved, entity})
          FormImpl.publish_saved(action, entity)

          get_opts =
            socket
            |> BasicHelpers.backend_socket_opts(auix.get_function)
            |> Keyword.put(:preload, auix.preload)

          new_entity =
            entity
            |> BasicHelpers.primary_key_value(auix.primary_key)
            |> then(&apply_get_function(auix.get_function, &1, get_opts))

          {:noreply,
           socket
           |> clear_flash()
           |> put_flash(:info, "#{auix.name} updated successfully")
           |> assign(:action, :edit)
           |> assign_auix(:entity, new_entity)
           |> FormImpl.conditional_route_back(action, auix.one2many_rendered?)}
        else
          {:error, %Ecto.Changeset{} = changeset} ->
            {:noreply,
             socket
             |> clear_flash()
             |> put_flash(:error, format_changeset_errors(changeset))
             |> assign_auix(:form, BasicHelpers.to_named_form(changeset, auix.module))}

          {:error, %{errors: _} = ash_error} ->
            {:noreply,
             socket
             |> clear_flash()
             |> put_flash(:error, format_ash_error(ash_error))}

          {:error, reason} ->
            {:noreply,
             socket
             |> clear_flash()
             |> put_flash(:error, reason)}

          nil ->
            {:noreply, socket}
        end
      end

      def handle_event(event, params, socket), do: auix_handle_event(event, params, socket)

      @doc false
      @impl FormImpl
      defdelegate auix_update(assigns, socket), to: FormImpl

      @doc false
      @impl FormImpl
      defdelegate auix_handle_event(event, params, socket), to: FormImpl

      @doc false
      @impl FormImpl
      defdelegate save_entity(socket, entity_params), to: FormImpl

      defoverridable LiveComponent
      defoverridable auix_update: 2
      defoverridable auix_handle_event: 3
      defoverridable save_entity: 2
    end
  end

  @doc """
  Updates the form state and assigns for the LiveComponent.

  ## Parameters
  - `assigns` (map()) - Assigns containing at least `%{auix: %{entity: map(), routing_stack: Stack.t()}}`.
  - `socket` (Socket.t()) - The current LiveView socket.

  ## Returns
  `{:ok, Socket.t()}` - The updated socket with form and routing stack assigned.
  """
  @spec auix_update(map(), Socket.t()) :: {:ok, Socket.t()}
  def auix_update(
        %{auix: %{entity: entity, routing_stack: routing_stack}} = _assigns,
        %{assigns: %{auix: auix}} = socket
      ) do
    change_opts = backend_socket_opts(socket, auix.change_function)

    form =
      auix.change_function
      |> apply_change_function(entity, auix.module, %{}, change_opts)
      |> to_named_form(auix.module)

    {:ok,
     socket
     |> assign_auix_new(:form, form)
     |> assign_auix_new(:_sections, %{})
     |> assign_auix_new(:_form_dirty?, false)
     |> assign_auix_new(:_discard_confirm_open?, false)
     |> assign_auix(:_myself, socket.assigns.myself)
     |> assign_auix(:routing_stack, routing_stack || Stack.new())
     |> assign_layout_options()
     |> FormActions.set_actions()
     |> maybe_allow_uploads(auix)
     |> then(fn s -> assign_auix(s, :uploads, s.assigns[:uploads] || %{}) end)
     |> BasicHelpers.assign_upload_downloadable()
     |> BasicHelpers.assign_embeds_expanded()
     |> render_with(&Renderer.render/1)}
  end

  @doc """
  Handles form-related events such as validation, saving, and section switching.

  ## Parameters
  - `event` (binary()) - The event name (e.g., "validate", "switch_section", "auix_request_close",
    "auix_keep_editing", "auix_discard_changes").
  - `params` (map()) - Parameters from the event.
  - `socket` (Socket.t()) - The current LiveView socket.

  ## Returns
  `{:noreply, Socket.t()}` - The updated socket after handling the event.

  """
  @spec auix_handle_event(binary(), term(), Socket.t()) ::
          {:noreply, Socket.t()}
  # An event value that is not a map, which a hook can push, is not one of these events. A handler
  # of the host's own sees it first.
  def auix_handle_event(_event, params, socket) when not is_map(params), do: {:noreply, socket}

  # def auix_handle_event(event, params, %{assigns: %{auix: auix}} = socket) do
  #   entity_params = Map.get(params, auix.module)
  #   handle_event(event, params, entity_params, socket)
  # end

  # The many-to-many and multi-value select toggle-alls ride this same event rather than a
  # `phx-click`: clicking a checkbox fires `click` and then `change`, and the trailing change would
  # re-validate with the pre-click selection and undo the toggle. `_target` is what distinguishes
  # it, exactly as the index layout distinguishes its row-selection checkboxes. Must precede the
  # generic "validate" clause below.
  #
  # The leading blank reproduces the renderer's hidden sentinel, so the host's blank-rejection path
  # runs exactly as it does for a browser submit.
  # Form values that are not a map do not come from this form.
  def auix_handle_event("validate", params, %{assigns: %{auix: auix}} = socket)
      when is_map_key(params, auix.module) and not is_map(:erlang.map_get(auix.module, params)),
      do: {:noreply, socket}

  def auix_handle_event(
        "validate",
        %{"_target" => ["auix_toggle_all__" <> field_key]} = params,
        %{assigns: %{auix: auix}} = socket
      ) do
    values =
      case Map.get(params, "auix_toggle_all__" <> field_key) do
        "true" -> BasicHelpers.select_candidate_ids(socket.assigns, field_key)
        _cleared -> []
      end

    # The field name comes from the client: one the form does not toggle changes nothing.
    # Retargeting is not cosmetic: it both stops this clause from matching its own recursive call
    # and points `used_input?/1` at the field the user actually changed.
    if BasicHelpers.toggle_all_field?(auix, field_key) do
      params
      |> Map.update(auix.module, %{}, &Map.put(&1, field_key, ["" | values]))
      |> Map.put("_target", [auix.module, field_key])
      |> then(&auix_handle_event("validate", &1, socket))
    else
      {:noreply, socket}
    end
  end

  def auix_handle_event(
        "validate",
        params,
        %{assigns: %{auix: auix}} = socket
      ) do
    entity_params = FormParams.for_validate(auix, Map.get(params, auix.module, %{}))

    socket = Phoenix.LiveView.clear_flash(socket)
    change_opts = backend_socket_opts(socket, auix.change_function)

    form =
      auix.change_function
      |> apply_change_function(
        socket.assigns[:auix][:entity],
        auix.module,
        entity_params,
        change_opts
      )
      |> to_named_form(auix.module, action: :validate)

    {:noreply,
     socket
     |> assign_auix(:form, form)
     |> assign_auix(:_form_dirty?, true)}
  end

  def auix_handle_event("switch_section", %{"tab-id" => sections_tab_id}, socket)
      when is_binary(sections_tab_id) do
    case Jason.decode(sections_tab_id) do
      {:ok, %{"sections_id" => sections_id, "tab_id" => tab_id}} ->
        socket = Phoenix.LiveView.clear_flash(socket)
        {:noreply, assign_auix_sections(socket, sections_id, tab_id)}

      _malformed ->
        {:noreply, socket}
    end
  end

  def auix_handle_event("auix_route_back", _params, socket) do
    {:noreply, auix_route_back(socket)}
  end

  # Only an upload the form allows is cancelled, the resource's or one a handler added; the field
  # name is compared as text, so no atom is built from it. LiveView keeps other entries in
  # `uploads`, which are not uploads.
  def auix_handle_event("auix_cancel_upload", %{"field" => field, "ref" => ref}, socket) do
    upload =
      socket.assigns
      |> Map.get(:uploads, %{})
      |> Enum.find_value(fn
        {key, %UploadConfig{} = config} when is_atom(key) ->
          if Atom.to_string(key) == field, do: {key, config}

        _not_an_upload ->
          nil
      end)

    # LiveView raises for a ref it does not hold, such as one already cancelled.
    case upload do
      {key, %UploadConfig{entries: entries}} ->
        if Enum.any?(entries, &(&1.ref == ref)),
          do: {:noreply, Phoenix.LiveView.cancel_upload(socket, key, ref)},
          else: {:noreply, socket}

      nil ->
        {:noreply, socket}
    end
  end

  def auix_handle_event("auix_download_upload", %{"field" => field}, socket) do
    {:noreply, BasicHelpers.download_upload(socket, field)}
  end

  def auix_handle_event("auix_request_close", _params, %{assigns: %{auix: auix}} = socket) do
    {:noreply, request_close(socket, auix)}
  end

  def auix_handle_event("auix_keep_editing", _params, socket) do
    {:noreply, assign_auix(socket, :_discard_confirm_open?, false)}
  end

  def auix_handle_event("auix_discard_changes", _params, socket) do
    {:noreply,
     socket
     |> assign_auix(:_discard_confirm_open?, false)
     |> assign_auix(:_form_dirty?, false)
     |> route_back_from_close()}
  end

  # An event the defaults do not handle, or a known one whose parameters do not match, comes from
  # a client that is not this page: it is ignored instead of stopping the view.
  def auix_handle_event(_event, _params, socket), do: {:noreply, socket}

  @doc """
  Keeps the submitted values the form offers for editing, before they are saved.

  The params come from the client, so they are filtered by
  `Aurora.Uix.Templates.Basic.Handlers.FormParams.for_save/2`: only the fields the form layout places
  for editing are kept, in embeds and one-to-one forms too, plus the form's own keys that start with
  `_`. The key that ties a new child to its one-to-many parent is taken from the record, not from
  the params.

  ## Parameters
  - `socket` (Socket.t()) - The form socket.
  - `entity_params` (term()) - The params submitted under the form's name; `%{}` when the form
    submits nothing under it.

  ## Returns
  `map() | nil` - The params to save, or `nil` when the submitted value is not a map.
  """
  @spec form_params(Socket.t(), term()) :: map() | nil
  def form_params(%{assigns: %{auix: auix}}, entity_params) when is_map(entity_params) do
    auix
    |> FormParams.for_save(entity_params)
    |> put_parent_key(auix)
  end

  def form_params(_socket, _entity_params), do: nil

  @doc """
  Saves or updates the entity using the given params.

  Based on the action type (`:new` or `:edit`), either creates a new entity or updates an
  existing one.

  ## Parameters
  - `socket` (Socket.t()) - The current LiveView socket with action and auix assigns.
  - `entity_params` (map()) - UI entity changes to persist.

  ## Returns
  `{:ok, struct()}` - If the entity was correctly saved.
  `{:error, Ecto.Changeset.t()}` - If any error occurred with changeset details.

  """
  @spec save_entity(Socket.t(), map()) ::
          {:ok, struct()} | {:error, Ecto.Changeset.t()}
  def save_entity(%{assigns: %{action: action, auix: auix}} = socket, entity_params)
      when action in [:edit, :show_edit] do
    update_opts = backend_socket_opts(socket, auix.update_function)

    apply_update_function(
      auix.update_function,
      socket.assigns[:auix][:entity],
      entity_params,
      update_opts
    )
  end

  def save_entity(%{assigns: %{action: :new, auix: auix}} = socket, entity_params) do
    create_opts = backend_socket_opts(socket, auix.create_function)
    apply_create_function(auix.create_function, entity_params, create_opts)
  end

  @doc """
  Handles post-save navigation based on action and rendering context.

  For `:new` actions in one-to-many contexts, redirects to edit mode of the created entity.
  Otherwise, navigates back in the routing stack.

  ## Parameters
  - `socket` (Socket.t()) - Current socket with auix assigns.
  - `action` (atom()) - Form action (`:new` or `:edit`).
  - `one2many_rendered?` (boolean()) - Whether this is a one-to-many form context.

  ## Returns
  Socket.t() - Updated socket after navigation.

  """
  @spec conditional_route_back(
          Socket.t(),
          atom(),
          boolean()
        ) :: Socket.t()
  def conditional_route_back(
        %{
          assigns: %{
            auix: %{routing_stack: routing_stack, entity: entity, primary_key: primary_key} = auix
          }
        } =
          socket,
        :new,
        true
      ) do
    # The stack comes from the link that opened the form: it may hold nothing, or an origin that
    # is not this resource's index. The edit path is the view's own.
    origin_path = origin_path(routing_stack)
    base_path = edit_base_path(auix[:uri_path], origin_path)

    id_segment =
      entity
      |> BasicHelpers.primary_key_value(primary_key)
      |> to_string()
      |> URI.encode(&URI.char_unreserved?/1)

    # The origin is dropped when it is this resource's index, which the edit path falls back to
    # by itself. Any other origin, such as the form of a parent, stays the way back.
    kept_stack =
      if origin_path in [nil, base_path],
        do: without_origin(routing_stack),
        else: routing_stack

    socket
    |> assign_auix(
      :routing_stack,
      Stack.push(kept_stack, %{type: :navigate, path: "#{base_path}/#{id_segment}/edit"})
    )
    |> auix_route_back()
  end

  def conditional_route_back(socket, _action, _one2many_rendered?),
    do: auix_route_back(socket)

  @doc """
  Sends a message to the parent LiveView with the operation result.

  Used to notify the parent component of successful operations.

  ## Parameters

    - `msg` - Tuple message to send (e.g., `{:saved, entity}`)

  ## Returns

    - `:ok`
  """
  @spec notify_parent(tuple()) :: :ok
  def notify_parent(msg), do: send(self(), {__MODULE__, msg})

  @doc """
  Publishes the saved record on its schema's topic, skipping the calling LiveView.

  ## Parameters
  - `action` (atom()) - The form action: `:new`, `:edit` or `:show_edit`.
  - `entity` (struct()) - The record returned by `save_entity/2`.

  ## Returns
  `:ok | {:error, term()}`
  """
  @spec publish_saved(atom(), struct()) :: :ok | {:error, term()}
  def publish_saved(:new, entity), do: Events.created(entity, from: self())
  def publish_saved(_action, entity), do: Events.updated(entity, from: self())

  @doc """
  Consumes all uploaded entries for upload fields and merges the results into entity params.

  For each upload field, reads the uploaded binaries and calls the field's `:consume` callback.
  Returns `{:ok, updated_params}` on success, or `{:error, reason}` if any callback returns
  an error (aborting further processing).

  When no file is selected for a field, the callback is not invoked and the field is left
  untouched in the params (`:no_change` short-circuit).

  ## Parameters
  - `socket` (Socket.t()) - The current LiveView socket.
  - `entity_params` (map()) - The raw entity parameters from the form submission.

  ## Returns
  `{:ok, map()}` - Updated params with consumed upload values merged in.
  `{:error, term()}` - If a `:consume` callback returns `{:error, reason}`.
  """
  @spec auix_consume_uploads(Socket.t(), map()) ::
          {:ok, map()} | {:error, term()}
  def auix_consume_uploads(%{assigns: %{auix: auix}} = socket, entity_params) do
    fields = BasicHelpers.upload_fields(auix)

    if Enum.any?(fields, &upload_in_progress?(socket, &1.key)),
      do: {:error, dt("Wait for the upload to finish")},
      else: consume_uploads(socket, fields, entity_params)
  end

  ## PRIVATE

  @spec put_parent_key(map(), map()) :: map()
  defp put_parent_key(params, %{one_to_many_related_key: nil}), do: params

  defp put_parent_key(params, %{one_to_many_related_key: key, entity: %{} = entity})
       when is_atom(key),
       do: Map.put(params, Atom.to_string(key), Map.get(entity, key))

  defp put_parent_key(params, _auix), do: params

  # The path of the entry a form was opened from, without its query.
  @spec origin_path(struct()) :: binary() | nil
  defp origin_path(%Stack{values: []}), do: nil

  defp origin_path(stack) do
    case Stack.pop!(stack) do
      {_rest, %{path: path}} when is_binary(path) -> path |> URI.parse() |> Map.get(:path)
      _other -> nil
    end
  end

  @spec without_origin(struct()) :: struct()
  defp without_origin(%Stack{values: []} = stack), do: stack
  defp without_origin(stack), do: stack |> Stack.pop!() |> elem(0)

  @spec edit_base_path(term(), binary() | nil) :: binary()
  defp edit_base_path(uri_path, _origin_path) when is_binary(uri_path) and uri_path != "",
    do: "/#{uri_path}"

  defp edit_base_path(_uri_path, origin_path), do: origin_path || ""

  # LiveView cannot consume an upload that is still transferring, and a save can arrive first.
  @spec upload_in_progress?(Socket.t(), atom()) :: boolean()
  defp upload_in_progress?(socket, key) do
    case socket.assigns |> Map.get(:uploads, %{}) |> Map.get(key) do
      %{entries: entries} -> Enum.any?(entries, &(not &1.done?))
      nil -> false
    end
  end

  @spec consume_uploads(Socket.t(), list(), map() | nil) :: {:ok, map()} | {:error, term()}
  defp consume_uploads(socket, fields, entity_params) do
    Enum.reduce_while(fields, {:ok, entity_params || %{}}, fn field, {:ok, params} ->
      binaries =
        Phoenix.LiveView.consume_uploaded_entries(socket, field.key, fn %{path: path}, _entry ->
          {:ok, File.read!(path)}
        end)

      case do_consume_uploads(socket, field, binaries) do
        :no_change -> {:cont, {:ok, params}}
        {:ok, value} -> {:cont, {:ok, Map.put(params, to_string(field.key), value)}}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  @spec do_consume_uploads(Phoenix.LiveView.Socket.t(), map(), list()) ::
          :no_change | {:ok, term()} | {:error, term()}
  defp do_consume_uploads(_socket, _field, []), do: :no_change

  defp do_consume_uploads(socket, %{key: key, data: %{upload: %{consume: consume}}}, binaries) do
    case Function.info(consume)[:arity] do
      1 -> consume.(binaries)
      2 -> consume.(socket, binaries)
      3 -> consume.(socket, binaries, key)
      _ -> :no_change
    end
  end

  defp do_consume_uploads(_socket, _field, _binaries), do: :no_change

  # An open dialog means the request came from `Esc` while it was shown: treat it as "keep editing".
  @spec request_close(Socket.t(), map()) :: Socket.t()
  defp request_close(socket, %{_discard_confirm_open?: true}),
    do: assign_auix(socket, :_discard_confirm_open?, false)

  defp request_close(
         socket,
         %{_form_dirty?: true, layout_options: %{unsaved_changes_guard_disabled?: false}}
       ),
       do: assign_auix(socket, :_discard_confirm_open?, true)

  defp request_close(socket, _auix), do: route_back_from_close(socket)

  # The component auix deliberately carries no `_current_path` (its presence changes save routing);
  # the close path is supplied separately and applied only for this back navigation.
  @spec route_back_from_close(Socket.t()) :: Socket.t()
  defp route_back_from_close(%{assigns: %{auix: auix}} = socket) do
    socket
    |> assign_auix(:_current_path, Map.get(auix, :_close_path, ""))
    |> auix_route_back()
  end

  @spec maybe_allow_uploads(Socket.t(), map()) :: Socket.t()
  defp maybe_allow_uploads(socket, auix) do
    auix
    |> BasicHelpers.upload_fields()
    |> Enum.reduce(socket, fn field, acc ->
      if Map.has_key?(acc.assigns[:uploads] || %{}, field.key) do
        acc
      else
        Phoenix.LiveView.allow_upload(acc, field.key, field.data.upload.allow)
      end
    end)
  end

  @spec assign_layout_options(Socket.t()) :: Socket.t()
  defp assign_layout_options(socket) do
    :form
    |> LayoutOptions.available_options()
    |> Enum.reduce(socket, &BasicHelpers.assign_auix_option(&2, &1))
  end
end
