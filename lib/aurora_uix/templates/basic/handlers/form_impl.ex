defmodule Aurora.Uix.Templates.Basic.Handlers.FormImpl do
  @moduledoc """
  Behaviour and macro for the handlers of a generated form component.

  `use Aurora.Uix.Templates.Basic.Handlers.FormImpl` defines the `Phoenix.LiveComponent` callbacks
  `update/2` and `handle_event/3`, delegating to the overridable `auix_update/2`,
  `auix_handle_event/3` and `auix_save_entity/2`.

  ## Key Features

    - Builds the form with the change function of the resource and validates it as the user types.
    - Handles `"save"` itself: consumes the uploads, calls `auix_save_entity/2`, reports and publishes
      the saved record, and shows the backend errors.
    - Guards a close request while the form has unsaved changes.

  ## Key Constraints

    - Expects the `:auix` assign in the component socket.
    - `"save"` does not reach `auix_handle_event/3`; override `auix_save_entity/2` to change how a
      record is persisted.
    - `save_entity/2` is deprecated and will be removed in 0.3: an override of it still runs, called
      by the default `auix_save_entity/2`.
  """
  use Aurora.Uix.GettextResolver

  import Aurora.Uix.Integration.Crud
  import Aurora.Uix.Templates.Basic.Helpers
  import Phoenix.Component, only: [assign: 3]
  import Phoenix.LiveView

  alias Aurora.Uix.Events
  alias Aurora.Uix.Layout.Options, as: LayoutOptions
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
  assigns (`:edit` and `:show_edit` for updates, `:new` for creation).

  ## Parameters
  - `socket` (Socket.t()) - Current socket with assigns containing action type.
  - `entity_params` (map()) - Parameters conforming to the entity schema for persistence.

  ## Returns
  `{:ok, struct()}` - If the entity was correctly saved.
  `{:error, term()}` - An `Ecto.Changeset`, an Ash error or a message, shown as an error flash.
  """
  @callback auix_save_entity(socket :: Socket.t(), entity_params :: map()) ::
              {:ok, struct()} | {:error, Ecto.Changeset.t()}

  @doc """
  Deprecated name of `c:auix_save_entity/2`, removed in 0.3.

  The default `auix_save_entity/2` calls it, so an existing override keeps working. Override
  `c:auix_save_entity/2` instead.
  """
  @doc deprecated: "Override auix_save_entity/2 instead"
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
      # with empty params, so `auix_save_entity/2` still runs.
      def handle_event(
            "save",
            params,
            %{assigns: %{action: action, auix: auix}} = socket
          ) do
        entity_params = FormImpl.form_params(socket, Map.get(params, auix.module, %{}))

        with %{} <- entity_params,
             {:ok, consumed_params} <- FormImpl.auix_consume_uploads(socket, entity_params),
             {:ok, entity} <- auix_save_entity(socket, consumed_params) do
          FormImpl.report_saved(socket, entity)
          FormImpl.publish_saved(action, entity)

          {:noreply, FormImpl.assign_saved_entity(socket, action, entity)}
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
             |> put_flash(:error, format_ash_error(ash_error))
             |> assign_auix(:form, FormImpl.validated_form(socket, entity_params))}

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
      def auix_save_entity(socket, entity_params), do: save_entity(socket, entity_params)

      @doc false
      @impl FormImpl
      defdelegate save_entity(socket, entity_params), to: FormImpl, as: :auix_save_entity

      defoverridable LiveComponent
      defoverridable auix_update: 2
      defoverridable auix_handle_event: 3
      defoverridable auix_save_entity: 2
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
     |> assign_auix_navigation(routing_stack)
     |> assign_layout_options()
     |> FormActions.set_actions()
     |> maybe_allow_uploads(auix)
     |> then(fn s -> assign_auix(s, :uploads, s.assigns[:uploads] || %{}) end)
     |> BasicHelpers.assign_upload_downloadable()
     |> BasicHelpers.assign_upload_file_info()
     |> BasicHelpers.assign_embeds_expanded()
     |> render_with(&Renderer.render/1)}
  end

  @doc """
  Handles the form events other than `"save"`: validation, section switching, uploads and closing.
  Raises for any other event.

  ## Parameters
  - `event` (binary()) - `"validate"`, `"switch_section"`, `"auix_cancel_upload"`,
    `"auix_download_upload"`, `"auix_route_back"`, `"auix_request_close"`, `"read_indexed_entry"`
    (the record navigator, guarded like closing), `"auix_keep_editing"` or `"auix_discard_changes"`.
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
    form = validated_form(socket, entity_params)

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
    {:noreply, route_back_from_close(socket)}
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

  def auix_handle_event(
        "read_indexed_entry",
        %{"page" => _page, "index" => _index} = params,
        %{assigns: %{auix: auix}} = socket
      ) do
    {:noreply, request_navigation(socket, auix, Map.take(params, ["page", "index"]))}
  end

  def auix_handle_event("auix_keep_editing", _params, socket) do
    {:noreply,
     socket
     |> assign_auix(:_discard_confirm_open?, false)
     |> assign_auix(:_pending_navigation, nil)}
  end

  def auix_handle_event("auix_discard_changes", _params, %{assigns: %{auix: auix}} = socket) do
    socket =
      socket
      |> assign_auix(:_discard_confirm_open?, false)
      |> assign_auix(:_form_dirty?, false)
      |> assign_auix(:_pending_navigation, nil)

    case Map.get(auix, :_pending_navigation) do
      %{} = navigation -> {:noreply, report_intent(socket, {:read_indexed_entry, navigation})}
      nil -> {:noreply, route_back_from_close(socket)}
    end
  end

  # An event the defaults do not handle, or a known one whose parameters do not match, comes from
  # a client that is not this page: it is ignored instead of stopping the view.
  def auix_handle_event(_event, _params, socket), do: {:noreply, socket}

  @doc """
  Keeps the submitted values the form offers for editing, before they are saved.

  The params come from the client, so they are filtered by
  `Aurora.Uix.Templates.Basic.Handlers.FormParams.for_save/2`: only the fields the form layout places for editing are kept, in embeds and one-to-one forms too,
  plus the form's own keys that start with `_`. The key that ties a new child to its one-to-many
  parent is taken from the record, not from the params.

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

  Creates a record for the `:new` action, and updates the record for `:edit` and `:show_edit`.

  ## Parameters
  - `socket` (Socket.t()) - The current LiveView socket with action and auix assigns.
  - `entity_params` (map()) - UI entity changes to persist.

  ## Returns
  `{:ok, struct()}` - If the entity was correctly saved.
  `{:error, term()}` - An `Ecto.Changeset`, an Ash error or a message, shown as an error flash.

  """
  @spec auix_save_entity(Socket.t(), map()) ::
          {:ok, struct()} | {:error, Ecto.Changeset.t()}
  def auix_save_entity(%{assigns: %{action: action, auix: auix}} = socket, entity_params)
      when action in [:edit, :show_edit] do
    update_opts = backend_socket_opts(socket, auix.update_function)

    apply_update_function(
      auix.update_function,
      socket.assigns[:auix][:entity],
      entity_params,
      update_opts
    )
  end

  def auix_save_entity(%{assigns: %{action: :new, auix: auix}} = socket, entity_params) do
    create_opts = backend_socket_opts(socket, auix.create_function)
    apply_create_function(auix.create_function, entity_params, create_opts)
  end

  @doc """
  Deprecated name of `auix_save_entity/2`, removed in 0.3.

  ## Parameters
  - `socket` (Socket.t()) - The current LiveView socket with action and auix assigns.
  - `entity_params` (map()) - UI entity changes to persist.

  ## Returns
  `{:ok, struct()} | {:error, term()}` - What `auix_save_entity/2` returns.
  """
  @deprecated "Use auix_save_entity/2 instead"
  @spec save_entity(Socket.t(), map()) ::
          {:ok, struct()} | {:error, Ecto.Changeset.t()}
  def save_entity(socket, entity_params), do: auix_save_entity(socket, entity_params)

  @doc """
  Builds the form for the submitted params, flagged as validated so fields show their errors.

  ## Parameters
  - `socket` (Socket.t()) - The form component socket.
  - `entity_params` (map()) - The submitted params of the form.

  ## Returns
  `Phoenix.HTML.Form.t()` - The named form carrying the errors of the params.
  """
  @spec validated_form(Socket.t(), map()) :: Phoenix.HTML.Form.t()
  def validated_form(%{assigns: %{auix: auix}} = socket, entity_params) do
    change_opts = backend_socket_opts(socket, auix.change_function)

    auix.change_function
    |> apply_change_function(
      socket.assigns[:auix][:entity],
      auix.module,
      entity_params,
      change_opts
    )
    |> to_named_form(auix.module, action: :validate)
  end

  @doc """
  Handles post-save navigation based on action and rendering context.

  For `:new` actions in one-to-many contexts, redirects to edit mode of the created entity.
  Otherwise, navigates back in the routing stack.
  The generated LiveView routes after a save itself; this function stays for host handlers that call it.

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
        %{assigns: %{auix: %{entity: entity, primary_key: primary_key}}} = socket,
        :new,
        true
      ) do
    auix_route_back_to_edit(socket, BasicHelpers.primary_key_value(entity, primary_key))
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
  Reports a save of the form to its parent.

  An embedded form reports the intent `{:saved, entity}` to `auix.notify`. A hosted form first
  sends `{FormImpl, {:saved, entity}}` with `notify_parent/1`, on which the LiveView re-reads its
  page, then reports the intent, on which the LiveView navigates.

  ## Parameters
  - `socket` (Socket.t()) - The form component socket.
  - `entity` (struct()) - The saved record.

  ## Returns
  `:ok`
  """
  @spec report_saved(Socket.t(), struct()) :: :ok
  def report_saved(%{assigns: %{auix: %{notify: _notify}}} = socket, entity) do
    report_intent(socket, {:saved, entity})
    :ok
  end

  def report_saved(socket, entity) do
    notify_parent({:saved, entity})
    report_intent(socket, {:saved, entity})
    :ok
  end

  @doc """
  Puts the flash of a successful save.

  An embedded form shows its own info flash. A hosted form only clears its flash: the generated
  LiveView puts the info flash when it navigates, so the page holds one `#flash-info`.

  ## Parameters
  - `socket` (Socket.t()) - The form component socket.
  - `action` (atom()) - The form action: `:new` reports a created record, any other an updated one.

  ## Returns
  `Socket.t()` - The socket with its flash updated.
  """
  @spec put_saved_flash(Socket.t(), atom()) :: Socket.t()
  def put_saved_flash(%{assigns: %{auix: %{notify: _notify}}} = socket, action) do
    socket
    |> clear_flash()
    |> put_flash(:info, saved_message(socket.assigns.auix.name, action))
  end

  def put_saved_flash(socket, _action), do: clear_flash(socket)

  @doc """
  Puts the saved record in the form after a save, read again within the resource's `where`.

  The form keeps editing the record as the backend returns it. When the read finds nothing, the
  saved record is outside what the form may edit: an embedded form reports `{:closed}` to its
  parent, and a hosted form, which the LiveView leaves after a save, keeps the record the save
  returned.

  ## Parameters
  - `socket` (Socket.t()) - The form component socket.
  - `action` (atom()) - The form action of the save.
  - `entity` (struct()) - The record `auix_save_entity/2` returned.

  ## Returns
  `Socket.t()` - The socket with the saved flash and the record read again.
  """
  @spec assign_saved_entity(Socket.t(), atom(), struct()) :: Socket.t()
  def assign_saved_entity(%{assigns: %{auix: auix}} = socket, action, entity) do
    get_opts =
      socket
      |> BasicHelpers.backend_socket_opts(auix.get_function)
      |> Keyword.put(:preload, auix.preload)
      |> BasicHelpers.put_resource_where(auix)

    socket = put_saved_flash(socket, action)
    saved_id = BasicHelpers.primary_key_value(entity, auix.primary_key)

    # A form that stays on the page edits the record it saved, so a second save does not create
    # another one.
    case apply_get_function(auix.get_function, saved_id, get_opts) do
      nil ->
        # Read again with its preloads, outside the `where`: it is the record the user saved.
        saved =
          apply_get_function(auix.get_function, saved_id, Keyword.delete(get_opts, :where)) ||
            entity

        socket
        |> assign(:action, :edit)
        |> assign_auix(:entity, saved)
        |> close_unreachable()

      saved ->
        socket
        |> assign(:action, :edit)
        |> assign_auix(:entity, saved)
    end
  end

  @doc """
  Builds the info message of a successful save.

  ## Parameters
  - `name` (binary()) - The resource display name.
  - `action` (atom()) - The form or LiveView action: `:new` reports a created record, any other
    an updated one.

  ## Returns
  `binary()` - The message.
  """
  @spec saved_message(binary(), atom()) :: binary()
  def saved_message(name, :new), do: "#{name} created successfully"
  def saved_message(name, _action), do: "#{name} updated successfully"

  @doc """
  Publishes the saved record on its schema's topic, skipping the calling LiveView.

  ## Parameters
  - `action` (atom()) - The form action: `:new`, `:edit` or `:show_edit`.
  - `entity` (struct()) - The record returned by `auix_save_entity/2`.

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

  # LiveView cannot consume an upload that is still transferring, and a save can arrive first.
  @spec upload_in_progress?(Socket.t(), atom()) :: boolean()
  defp upload_in_progress?(socket, key) do
    case socket.assigns |> Map.get(:uploads, %{}) |> Map.get(key) do
      %{entries: entries} -> Enum.any?(entries, &(not &1.done?))
      nil -> false
    end
  end

  @spec consume_uploads(Socket.t(), list(), map() | nil) :: {:ok, map()} | {:error, term()}
  # Path is LiveView's managed temporary upload path, not a client-supplied path.
  # sobelow_skip ["Traversal.FileModule"]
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

  @spec put_parent_key(map(), map()) :: map()
  defp put_parent_key(params, %{one_to_many_related_key: nil}), do: params

  defp put_parent_key(params, %{one_to_many_related_key: key, entity: %{} = entity})
       when is_atom(key),
       do: Map.put(params, Atom.to_string(key), Map.get(entity, key))

  defp put_parent_key(params, _auix), do: params

  @spec do_consume_uploads(Phoenix.LiveView.Socket.t(), map(), list()) ::
          :no_change | {:ok, term()} | {:error, term()}
  defp do_consume_uploads(_socket, _field, []), do: :no_change

  defp do_consume_uploads(socket, %{key: key, upload: %{consume: consume}}, binaries)
       when is_function(consume) do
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
  defp request_close(socket, %{_discard_confirm_open?: true}) do
    socket
    |> assign_auix(:_discard_confirm_open?, false)
    |> assign_auix(:_pending_navigation, nil)
  end

  defp request_close(
         socket,
         %{_form_dirty?: true, layout_options: %{unsaved_changes_guard_disabled?: false}}
       ),
       do: assign_auix(socket, :_discard_confirm_open?, true)

  defp request_close(socket, _auix), do: route_back_from_close(socket)

  @spec close_unreachable(Socket.t()) :: Socket.t()
  defp close_unreachable(%{assigns: %{auix: %{notify: _notify}}} = socket),
    do: report_intent(socket, {:closed})

  defp close_unreachable(socket), do: socket

  # The LiveView owns the index page the navigator moves through, so a clean form hands it the
  # move; a changed form first asks, keeping the move until the user discards.
  @spec request_navigation(Socket.t(), map(), map()) :: Socket.t()
  defp request_navigation(
         socket,
         %{_form_dirty?: true, layout_options: %{unsaved_changes_guard_disabled?: false}},
         navigation
       ) do
    socket
    |> assign_auix(:_discard_confirm_open?, true)
    |> assign_auix(:_pending_navigation, navigation)
  end

  defp request_navigation(socket, _auix, navigation),
    do: report_intent(socket, {:read_indexed_entry, navigation})

  # An embedded form reports to its parent. A hosted form also hands its flash to the LiveView,
  # which pushes the route and cannot read the flash of a component.
  @spec route_back_from_close(Socket.t()) :: Socket.t()
  defp route_back_from_close(%{assigns: %{auix: %{notify: _notify}}} = socket),
    do: report_intent(socket, {:closed})

  defp route_back_from_close(socket) do
    notify_parent({:flash, socket.assigns.flash})
    report_intent(socket, {:closed})
  end

  @spec maybe_allow_uploads(Socket.t(), map()) :: Socket.t()
  defp maybe_allow_uploads(socket, auix) do
    auix
    |> BasicHelpers.upload_fields()
    |> Enum.reduce(socket, fn field, acc ->
      if Map.has_key?(acc.assigns[:uploads] || %{}, field.key) do
        acc
      else
        Phoenix.LiveView.allow_upload(acc, field.key, field.upload.allow)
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
