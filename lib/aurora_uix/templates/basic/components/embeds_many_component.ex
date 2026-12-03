defmodule Aurora.Uix.Templates.Basic.EmbedsManyComponent do
  @moduledoc """
  A LiveComponent for managing embeds_many associations in Aurora.Uix forms.

  This component provides a complete interface for displaying, adding, and
  managing embedded records within a parent form. It handles the rendering of
  existing embedded entries, modal dialogs for adding new entries, and
  integrates with Aurora.Uix's action system for custom operations.

  ## Required Assigns

  * `:auix` - Aurora.Uix context containing form state, layout configuration,
    and resource definitions
  * `:field` - Field definition map with `:data` containing `:resource` name
    for the embedded schema

  ## Layout Requirements

  The component expects `:layout_type` to be `:form` and requires layout
  configuration for the embedded resource to be available in the Aurora.Uix
  context.

  ## Example

      <.live_component
        module={Aurora.Uix.Templates.Basic.EmbedsManyComponent}
        id="user-addresses"
        auix={@auix}
        field={%{
          key: :addresses,
          html_id: "user_addresses",
          data: %{resource: :address}
        }}
      />
  """

  use Aurora.Uix.CoreComponentsImporter
  use Aurora.Uix.GettextResolver
  use Phoenix.LiveComponent

  import Aurora.Uix.Integration.Crud

  import Aurora.Uix.Templates.Basic.Helpers,
    only: [
      assign_auix: 3,
      assign_auix_new: 3,
      backend_socket_opts: 2,
      embed_dom_suffix: 1,
      get_layout: 3,
      get_resource: 3,
      maybe_assign_actor: 2,
      put_embed_step: 3
    ]

  alias Aurora.Uix.Templates.Basic.Actions.EmbedsMany, as: EmbedsManyActions
  alias Aurora.Uix.Templates.Basic.Handlers.FormParams
  alias Aurora.Uix.Templates.Basic.Renderer

  alias Phoenix.LiveView.JS
  alias Phoenix.LiveView.Rendered
  alias Phoenix.LiveView.Socket

  @impl Phoenix.LiveComponent
  @spec update(map(), Socket.t()) :: {:ok, Socket.t()}
  def update(
        %{
          field: %{data: %{resource: embed_resource_name}, key: key},
          auix: %{layout_type: layout_type}
        } = assigns,
        socket
      )
      when layout_type in [:form, :show] do
    layout_tree = get_layout(assigns, embed_resource_name, layout_type)

    field_key = to_string(key)

    primary_key =
      get_resource(assigns, embed_resource_name, [:parsed_opts, :primary_key])

    primary_key_field = List.first(primary_key)

    primary_key_type =
      get_resource(assigns, embed_resource_name, [
        :resource_config,
        :fields,
        primary_key_field,
        :type
      ])

    {:ok,
     socket
     |> assign(:auix, assigns.auix)
     |> assign(:field, assigns.field)
     |> assign(:dom_id, assigns.field.html_id <> embed_dom_suffix(assigns.auix))
     |> assign_new(:details_opened, fn ->
       assigns.auix |> Map.get(:embeds_expanded, %{}) |> Map.get(key, false)
     end)
     |> maybe_assign_actor(assigns.auix)
     |> assign_new_embeds_many_form()
     |> assign_auix_new(:enable_add_embeds, false)
     |> assign_auix(
       :embeds_many_action_icons,
       Map.get(assigns.auix.layout_tree, :action_icons, [])
     )
     |> assign_auix(:layout_tree, layout_tree)
     |> assign_auix(:resource_name, embed_resource_name)
     |> assign_auix(:primary_key, primary_key)
     |> assign_auix(:primary_key_type, primary_key_type)
     |> assign_auix(:field_key, field_key)
     |> EmbedsManyActions.set_actions()}
  end

  @doc """
  Renders the embeds_many component interface.

  Displays existing embedded entries with their configured actions, and
  provides either a modal for adding new entries (when enabled) or footer
  actions. The layout is determined by the embedded resource's form
  configuration.

  ## Parameters

  * `assigns` (map()) - Component assigns containing:
    * `:auix` (map()) - Aurora.Uix context with `:layout_type` set to `:form` or `:show`.
    * `:field` (map()) - Field definition with `:data` map containing
      `:resource` atom identifying the embedded schema

  ## Returns

  A rendered `Phoenix.LiveView.Rendered` struct with the complete embeds_many
  interface.
  """
  @impl Phoenix.LiveComponent
  @spec render(map()) :: Rendered.t()
  def render(assigns) do
    ~H"""
      <div class="auix-embeds-many-container">
        <details name={"auix-details-#{@dom_id}"} class="auix-embeds-many-details" open={@details_opened}>
          <summary class="auix-embeds-many-summary" phx-click="toggle-details-state" phx-target={@myself}>
              <div class="auix-embeds-many-summary-content">
                <span>{dt(@field.label)}</span>
                <span :if={!@details_opened} class="auix-button-badge">
                  <.embedded_entries_count auix={@auix} field={@field} />
                </span>
              </div>
          </summary>
          <div class="auix-embeds-many-content">
            <.header>
              <div :if={!@auix.enable_add_embeds} class="auix-embeds-many-header-container">
                <div class="auix-embeds-many-header-actions" name="auix-embeds_many-header_actions">
                  <%= for %{function_component: action} <- @auix.embeds_many_header_actions do %>
                    {action.(%{auix: @auix, field: @field, target: @myself})}
                  <% end %>
                </div>
              </div>
            </.header>
            <.embedded_entries auix={@auix} field={@field} target={@myself} dom_id={@dom_id}/>
            <div :if={@auix.enable_add_embeds} >
              <.portal id={"auix-embeds-many-add-#{@dom_id}-#{@auix.layout_type}-wrapper"} target="#portal-target">
                <.modal id={"auix-embeds-many-add-#{@dom_id}-#{@auix.layout_type}-modal"} 
                          show={@auix.enable_add_embeds}
                          on_cancel={JS.push("toggle-add-embeds", target: @myself)}>
                  <.header>
                    <span>{dt("Add new entry")}</span>
                  </.header>
                  <.simple_form
                    for={@auix.new_entry_form}
                    id={"auix-embeds-many-#{@dom_id}-#{@auix.layout_type}-add-form"}
                    phx-target={@myself}
                    phx-change={JS.push("validate", target: @myself)}
                    phx-submit="add-embeds-many"
                    phx-click={JS.exec("phx-remove-class", to: "#modal")}
                  >
                    <Renderer.render_inner_elements auix={Map.merge(@auix, %{form: @auix.new_entry_form, fields_to_reject: @auix.primary_key})} />
                    <.flash flash={@flash} kind={:error}/>
                    <.flash flash={@flash} kind={:info}/>
                    <div class="auix-embeds-many-new-entry-container">
                      <div class="auix-embeds-many-new-entry-actions" name="auix-embeds_many-new_entry_actions">
                        <%= for %{function_component: action} <- @auix.embeds_many_new_entry_actions do %>
                          {action.(%{auix: @auix, field: @field, target: @myself, form_id: "auix-embeds-many-#{@dom_id}-#{@auix.layout_type}-add-form"})}
                        <% end %>
                      </div>
                    </div>
                  </.simple_form>
                </.modal>
              </.portal>      
            </div>        
            <div :if={!@auix.enable_add_embeds} class="auix-embeds-many-footer-container">
              <div class="auix-embeds-many-footer-actions" name="auix-embeds_many-footer_actions">
                <%= for %{function_component: action} <- @auix.embeds_many_footer_actions do %>
                  {action.(%{auix: @auix, field: @field, target: @myself})}
                <% end %>
              </div>
            </div>
          </div>
        </details>
      </div>
    """
  end

  @doc """
  Handles the events of the component:

  - `"toggle-add-embeds"` - Opens or closes the modal of a new entry
  - `"toggle-details-state"` - Expands or collapses the collection
  - `"validate"` - Validates the new entry with the change function of the parent record
  - `"add-embeds-many"` - Adds the new entry, or flashes an error when it has errors
  - `"remove-entry"` - Removes an existing entry

  ## Parameters

  * `event` (String.t()) - The event name
  * `params` (map()) - Event parameters
  * `socket` (Phoenix.LiveView.Socket.t()) - The current socket

  ## Returns

  `{:noreply, Phoenix.LiveView.Socket.t()}` with the updated socket.
  """
  @impl Phoenix.LiveComponent
  @spec handle_event(String.t(), term(), Phoenix.LiveView.Socket.t()) ::
          {:noreply, Phoenix.LiveView.Socket.t()}
  # Event values that are not a map do not come from this page.
  def handle_event(_event, params, socket) when not is_map(params), do: {:noreply, socket}

  # The show view lists the entries: it adds, validates and removes none.
  def handle_event(event, _params, %{assigns: %{auix: %{layout_type: :show}}} = socket)
      when event in ["validate", "add-embeds-many", "remove-entry", "toggle-add-embeds"],
      do: {:noreply, socket}

  def handle_event(
        "toggle-add-embeds",
        _params,
        %{assigns: %{auix: %{enable_add_embeds: enable_add_embeds}}} = socket
      ) do
    {:noreply,
     socket
     |> assign_auix(:enable_add_embeds, not enable_add_embeds)
     |> assign_new_embeds_many_form()}
  end

  def handle_event(
        "toggle-details-state",
        _params,
        %{assigns: %{details_opened: details_opened}} = socket
      ) do
    {:noreply, assign(socket, :details_opened, not details_opened)}
  end

  def handle_event("validate", params, %{assigns: %{auix: auix, field: field}} = socket) do
    params = cast_params(params, auix)
    path = Map.get(auix, :embed_path, [])

    change_opts = backend_socket_opts(socket, auix.change_function)

    errors =
      auix.change_function
      |> apply_change_function(
        auix.entity,
        field.key,
        path_params(Map.get(auix, :root_form) || auix.form, path, field.key, [params], auix),
        change_opts
      )
      |> changes_at(path, field.key)
      |> Kernel.||(%{})
      |> Enum.filter(&(&1.action == :insert))
      |> List.first(%{})
      |> Map.get(:errors, [])

    new_entry_form =
      params
      |> to_form()
      |> struct(%{errors: errors, action: :validate})

    {:noreply, assign_auix(socket, :new_entry_form, new_entry_form)}
  end

  def handle_event(
        "add-embeds-many",
        _params,
        %{assigns: %{auix: %{new_entry_form: %{action: action}}}} = socket
      )
      when is_nil(action) do
    {:noreply, socket}
  end

  def handle_event(
        "add-embeds-many",
        params,
        %{assigns: %{auix: %{new_entry_form: %{errors: []}} = auix, field: field}} =
          socket
      ) do
    changes = add_embed_entry_changes(auix, field, params)

    {:noreply,
     socket
     |> apply_entries(changes)
     |> assign_new_embeds_many_form()
     |> put_flash(:info, dt("Entry added successfully"))}
  end

  def handle_event("add-embeds-many", _params, socket) do
    {:noreply, put_flash(socket, :error, dt("Entry contains errors"))}
  end

  def handle_event(
        "remove-entry",
        %{"entry_index" => entry_index},
        %{assigns: %{auix: %{form: %{}} = auix, field: field}} = socket
      )
      when is_integer(entry_index) do
    changes =
      auix.form
      |> get_entries(field, auix)
      |> List.delete_at(entry_index)

    {:noreply,
     socket
     |> apply_entries(changes)
     |> assign_new_embeds_many_form()
     |> put_flash(:info, dt("Entry removed successfully"))}
  end

  # An index that is not a number, an entry removed outside a form, or an event the component
  # does not handle comes from a client that is not this page: it changes nothing.
  def handle_event(_event, _params, socket), do: {:noreply, socket}

  ## PRIVATE

  attr(:auix, :map)
  attr(:field, :map)
  attr(:target, :string)
  attr(:dom_id, :string)
  @spec embedded_entries(map()) :: Rendered.t()
  defp embedded_entries(%{auix: %{layout_type: :form}} = assigns) do
    ~H"""
    <%= if no_entries_submitted?(@auix.form, @field.key) do %>
        <input type="hidden" id={"#{@dom_id}-#{@auix.layout_type}"} name={@auix.form[@field.key].name} value={[]} />
    <% else %>
      <.inputs_for :let={embed_form} field={@auix.form[@field.key]}>
        <div class="auix-embeds-many-entry-contents">
          <div class="auix-embeds-many-entry--badge">
            <span class="auix-embeds-many-entry--badge-text">{embed_form.index + 1}</span>
          </div>
          <Renderer.render_inner_elements auix={@auix |> put_embed_step(@field, embed_form.index) |> Map.put(:form, embed_form)} />
          <div class="auix-embeds-many-existing-container">
            <div class="auix-embeds-many-existing-actions" name="auix-embeds_many-existing_actions">
              <%= for %{function_component: action} <- @auix.embeds_many_existing_actions do %>
                {action.(%{auix: @auix, field: @field, entry_index: embed_form.index, target: @target})}
              <% end %>
            </div>
          </div>
        </div>
      </.inputs_for>
    <% end %>    
    """
  end

  defp embedded_entries(%{auix: %{entity: entity, layout_type: :show}, field: field} = assigns) do
    assigns =
      entity
      |> Map.get(field.key, [])
      |> then(&assign_auix(assigns, :embedded_entries, &1))

    ~H"""
    <%= for {embed_entry, entry_index} <- Enum.with_index(@auix.embedded_entries || []) do %>
        <div class="auix-embeds-many-entry-contents">
          <div class="auix-embeds-many-entry--badge">
            <span class="auix-embeds-many-entry--badge-text">{entry_index + 1}</span>
          </div>
          <Renderer.render_inner_elements auix={@auix |> Map.put(:entity, embed_entry) |> put_embed_step(@field, entry_index)} />
          <div class="auix-embeds-many-existing-container">
            <div class="auix-embeds-many-existing-actions" name="auix-embeds_many-existing_actions">
              <%= for %{function_component: action} <- @auix.embeds_many_existing_actions do %>
                {action.(%{auix: @auix, field: @field, entry_index: entry_index, target: @target})}
              <% end %>
            </div>
          </div>
        </div>
    <% end %>
    """
  end

  @spec embedded_entries_count(map) :: Rendered.t()
  defp embedded_entries_count(%{auix: %{layout_type: :form, form: %{params: []}}} = _assigns),
    do: ""

  defp embedded_entries_count(%{auix: %{layout_type: :form, form: form}, field: field} = assigns) do
    assigns =
      form
      |> current_entries(field.key)
      |> Enum.count()
      |> then(&Map.put(assigns, :embedded_entries_count, &1))

    ~H"""
    <%= if @embedded_entries_count > 0 do%>
      {@embedded_entries_count}
    <% end %>
    """
  end

  defp embedded_entries_count(
         %{auix: %{entity: entity, layout_type: :show}, field: field} = assigns
       ) do
    assigns =
      entity
      |> Map.get(field.key)
      |> entries_list()
      |> Enum.count()
      |> then(&Map.put(assigns, :embedded_entries_count, &1))

    ~H"""
    <%= if @embedded_entries_count > 0 do%>
      {@embedded_entries_count}
    <% end %>
    """
  end

  # Initializes the form for adding new embedded entries.
  #
  # Creates a Phoenix.HTML.Form struct with default values for all fields
  # defined in the embedded resource configuration. Default values are
  # determined by field type.
  @spec assign_new_embeds_many_form(Phoenix.LiveView.Socket.t()) ::
          Phoenix.LiveView.Socket.t()
  defp assign_new_embeds_many_form(
         %{assigns: %{field: %{data: %{resource: embed_resource_name}}} = assigns} = socket
       ) do
    assigns
    |> get_resource(embed_resource_name, [:resource_config, :fields])
    |> Map.new(&map_embed_field/1)
    |> to_form()
    |> then(&assign_auix(socket, :new_entry_form, &1))
  end

  @spec get_entries(map(), map(), map()) :: list()
  defp get_entries(form, field, auix) do
    form
    |> current_entries(field.key)
    |> Enum.map(&entry_params(&1, field.data.resource, auix))
    |> Enum.reject(&is_nil/1)
  end

  # The entries the form holds, without the ones a change already replaced or deleted: the
  # backend keeps those in the form's value to remove them on a save.
  @spec current_entries(map(), atom()) :: list()
  defp current_entries(form, field_key) do
    form[field_key]
    |> Map.get(:value)
    |> entries_list()
    |> Enum.reject(&removed_change?/1)
  end

  # A change the backend marked as removed, not an entry that has a field named `action`.
  @spec removed_change?(term()) :: boolean()
  defp removed_change?(%_{action: action, changes: %{}, data: _data}),
    do: action in [:replace, :delete]

  defp removed_change?(_entry), do: false

  # A form whose last entry was removed holds no entries in its params, as a list or as a map of
  # indexes, under the name a backend gives the field. It submits one empty value for the field,
  # so the save removes them.
  @spec no_entries_submitted?(map(), atom()) :: boolean()
  defp no_entries_submitted?(%{params: params}, field_key) when is_map(params) do
    case Enum.reject([params[Atom.to_string(field_key)], params[field_key]], &is_nil/1) do
      [] -> false
      values -> Enum.all?(values, &(&1 in [[], %{}]))
    end
  end

  defp no_entries_submitted?(_form, _field_key), do: false

  # A field without entries holds `nil` on a backend that allows it, and a form holds whatever the
  # client submitted for it.
  @spec entries_list(term()) :: list()
  defp entries_list(entries) when is_list(entries), do: entries
  defp entries_list(entries) when is_non_struct_map(entries), do: Map.values(entries)
  defp entries_list(_entries), do: []

  # A nested form built from a saved entry that wasn't edited carries empty params: its values
  # are in its data (#634).
  @spec extract_changes(map()) :: map() | nil
  defp extract_changes(%{params: params, data: data})
       when params in [nil, %{}] and is_struct(data),
       do: data

  defp extract_changes(%{params: params}), do: params
  defp extract_changes(entry), do: entry

  # The params of one entry: what the client submitted for it, or the values of a stored entry
  # that wasn't edited.
  @spec entry_params(term(), atom(), map()) :: map() | nil
  defp entry_params(entry, resource, auix) do
    case extract_changes(entry) do
      struct when is_struct(struct) -> struct_params(struct, resource, auix)
      map when is_map(map) -> Map.new(map, fn {key, value} -> {to_string(key), value} end)
      nil -> nil
    end
  end

  # A stored entry as params, nested entries included: a backend takes params, never a struct. A
  # field left out keeps its stored value: the backend updates the entry it matches by primary
  # key.
  @spec struct_params(struct(), atom(), map()) :: map()
  defp struct_params(struct, resource, auix) do
    auix
    |> get_resource(resource, [:resource_config, :fields])
    |> Enum.flat_map(&field_params(struct, &1, auix))
    |> Map.new()
  end

  @spec field_params(struct(), {atom(), map()}, map()) :: [{binary(), term()}]
  defp field_params(_struct, {_key, %{type: type}}, _auix)
       when type in [
              :one_to_many_association,
              :many_to_one_association,
              :one_to_one_association,
              :many_to_many_association
            ],
       do: []

  defp field_params(struct, {_key, %{key: key, type: :embeds_one, data: data}}, auix) do
    case Map.get(struct, key) do
      value when is_struct(value) ->
        [{Atom.to_string(key), struct_params(value, data.resource, auix)}]

      _value ->
        []
    end
  end

  defp field_params(struct, {_key, %{key: key, type: :embeds_many, data: data}}, auix) do
    case Map.get(struct, key) do
      values when is_list(values) ->
        [{Atom.to_string(key), Enum.map(values, &struct_params(&1, data.resource, auix))}]

      _value ->
        []
    end
  end

  defp field_params(struct, {_key, %{key: key}}, _auix) do
    case Map.fetch(struct, key) do
      {:ok, %module{}} when module not in [Date, Time, NaiveDateTime, DateTime, Decimal] -> []
      {:ok, value} -> [{Atom.to_string(key), value}]
      :error -> []
    end
  end

  # Applies the entries of the list to the record, as params built from the form of the record
  # down the embed path, and gives the component its nested form.
  @spec apply_entries(Socket.t(), list()) :: Socket.t()
  defp apply_entries(socket, entries) do
    %{auix: auix, field: field} = socket.assigns
    path = Map.get(auix, :embed_path, [])
    root_form = Map.get(auix, :root_form) || auix.form
    change_opts = backend_socket_opts(socket, auix.change_function)

    auix.change_function
    |> apply_change_function(
      auix.entity,
      auix.module,
      path_params(root_form, path, field.key, entries, auix),
      change_opts
    )
    |> to_form()
    |> then(&put_changed_form(socket, &1, path))
  end

  # The nested form keeps the id `inputs_for` gave it: the entry and remove-button ids derive
  # from it, and the form built down the path carries none.
  @spec put_changed_form(Socket.t(), Phoenix.HTML.Form.t(), list()) :: Socket.t()
  defp put_changed_form(socket, form, []), do: assign_auix(socket, :form, form)

  defp put_changed_form(socket, form, path) do
    socket
    |> assign_auix(:root_form, form)
    |> assign_auix(:form, %{form_at_path(form, path) | id: socket.assigns.auix.form.id})
  end

  # The params of the record that change the list under `key` at the end of `path`: each step
  # keeps the primary key of the record it nests, or the params of every entry of its list.
  @spec path_params(Phoenix.HTML.Form.t(), [map()], atom(), list(), map()) :: map()
  defp path_params(_form, [], key, entries, _auix), do: %{Atom.to_string(key) => entries}

  defp path_params(
         form,
         [%{key: step_key, index: nil, resource: resource} | rest],
         key,
         entries,
         auix
       ) do
    nested = form |> nested_forms(step_key) |> List.first()

    %{
      Atom.to_string(step_key) =>
        nested
        |> record_key_params(resource, auix)
        |> Map.merge(path_params(nested, rest, key, entries, auix))
    }
  end

  defp path_params(
         form,
         [%{key: step_key, index: index, resource: resource} | rest],
         key,
         entries,
         auix
       ) do
    nested = form |> nested_forms(step_key) |> Enum.at(index)

    step_entries =
      form
      |> current_entries(step_key)
      |> Enum.map(&entry_params(&1, resource, auix))

    %{
      Atom.to_string(step_key) =>
        List.update_at(
          step_entries,
          index,
          &Map.merge(&1, path_params(nested, rest, key, entries, auix))
        )
    }
  end

  # The call `Phoenix.Component.inputs_for/1` makes for the nested forms of a field.
  @spec nested_forms(Phoenix.HTML.Form.t(), atom()) :: [Phoenix.HTML.Form.t()]
  defp nested_forms(form, key), do: form.impl.to_form(form.source, form, key, [])

  @spec form_at_path(Phoenix.HTML.Form.t(), [map()]) :: Phoenix.HTML.Form.t()
  defp form_at_path(form, path) do
    Enum.reduce(path, form, fn %{key: key, index: index}, acc ->
      acc |> nested_forms(key) |> Enum.at(index || 0)
    end)
  end

  # The primary key of the record a single nested form edits, which a backend matches the record
  # by. A new record has none.
  @spec record_key_params(Phoenix.HTML.Form.t() | nil, atom(), map()) :: map()
  defp record_key_params(nil, _resource, _auix), do: %{}
  defp record_key_params(%{data: nil}, _resource, _auix), do: %{}

  defp record_key_params(%{data: data}, resource, auix) do
    auix
    |> get_resource(resource, [:parsed_opts, :primary_key])
    |> primary_key_list()
    |> Enum.map(&{Atom.to_string(&1), Map.get(data, &1)})
    |> Enum.reject(fn {_key, value} -> is_nil(value) end)
    |> Map.new()
  end

  @spec primary_key_list(term()) :: [atom()]
  defp primary_key_list(keys) when is_list(keys), do: keys
  defp primary_key_list(_keys), do: []

  # The changes the change function made to the list under `key` at the end of `path`.
  @spec changes_at(term(), [map()], atom()) :: term()
  defp changes_at(source, path, key) do
    path
    |> Enum.concat([%{key: key, index: nil}])
    |> Enum.reduce(source, &step_changes/2)
  end

  @spec step_changes(map(), term()) :: term()
  defp step_changes(%{key: key, index: nil}, %{changes: %{} = changes}), do: Map.get(changes, key)

  defp step_changes(%{key: key, index: index}, %{changes: %{} = changes}) do
    changes |> Map.get(key) |> then(&if(is_list(&1), do: Enum.at(&1, index)))
  end

  defp step_changes(_step, _source), do: nil

  @spec add_embed_entry_changes(map(), map(), map()) :: list()
  defp add_embed_entry_changes(%{form: form} = auix, field, params) do
    params = cast_params(params, auix)

    form
    |> get_entries(field, auix)
    |> Enum.reverse()
    |> then(&[params | &1])
    |> Enum.reverse()
  end

  # The new entry's own form keys are left out, and a value no input of its field renders is
  # dropped, so the entry renders again.
  @spec cast_params(map(), map()) :: map()
  defp cast_params(params, auix) do
    params
    |> Enum.reject(fn {key, _value} -> key |> to_string() |> String.starts_with?("_") end)
    |> Map.new()
    |> then(&FormParams.for_validate(auix, &1))
  end

  # Maps a field definition to a tuple of field name and default value.
  @spec map_embed_field({atom(), map()}) :: {atom(), term()}
  defp map_embed_field({_id, %{name: name, type: type}}) do
    type
    |> default_value()
    |> then(&{name, &1})
  end

  # Returns the default value for a field based on its type.
  #
  # String and binary_id fields default to empty string, all other types
  # default to nil.
  @spec default_value(atom()) :: term()
  defp default_value(type) when type in [:binary_id, :string], do: ""
  defp default_value(_type), do: nil
end
