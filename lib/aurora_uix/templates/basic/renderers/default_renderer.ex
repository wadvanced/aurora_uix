defmodule Aurora.Uix.Templates.Basic.Renderers.DefaultRenderer do
  @moduledoc """
  The default field renderer — what a field renders when no renderer slot selects a
  more specific one.

  It is a single `render/1` that pattern-matches `@auix.layout_type`:

  - `:index` — the table-cell value: `:select` option labels, the `:selected_check__`
    row control, or the plain field value.
  - `:show` — the read-only `<.input disabled>` display.
  - `:form` — the `<.input>` form control, delegating association / embed / upload
    fields to their dedicated renderers.

  It is registered under the reserved `:default` key in `Aurora.Uix.Renderers.BuiltIn`
  and reached via `Aurora.Uix.Renderers.default/1`. It intentionally does **not**
  `use Aurora.Uix.Renderer`: it covers every layout type itself and must never
  delegate back to the default.
  """

  use Aurora.Uix.CoreComponentsImporter
  use Aurora.Uix.GettextResolver

  import Aurora.Uix.Templates.Basic.Components

  alias Aurora.Uix.Counter
  alias Aurora.Uix.Field.Upload
  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers
  alias Aurora.Uix.Templates.Basic.Renderers.EmbedsManyRenderer
  alias Aurora.Uix.Templates.Basic.Renderers.EmbedsOneRenderer
  alias Aurora.Uix.Templates.Basic.Renderers.ManyToMany
  alias Aurora.Uix.Templates.Basic.Renderers.ManyToOne
  alias Aurora.Uix.Templates.Basic.Renderers.MultiSelect
  alias Aurora.Uix.Templates.Basic.Renderers.OneToMany
  alias Aurora.Uix.Templates.Basic.Renderers.OneToOne
  alias Aurora.Uix.Templates.Basic.Renderers.UploadRenderer

  alias Phoenix.HTML.Form

  @doc """
  Renders a field with its default rendering for the current `@auix.layout_type`.
  """
  @spec render(map()) :: Phoenix.LiveView.Rendered.t()
  def render(%{auix: %{layout_type: :index}} = assigns), do: index_value(assigns)

  def render(%{field: %{type: :one_to_many_association}} = assigns),
    do: OneToMany.render(assigns)

  def render(%{field: %{type: :many_to_one_association}} = assigns),
    do: ManyToOne.render(assigns)

  def render(%{field: %{type: :one_to_one_association}} = assigns),
    do: OneToOne.render(assigns)

  def render(%{field: %{type: :many_to_many_association}} = assigns),
    do: ManyToMany.render(assigns)

  def render(%{field: %{type: :embeds_one}} = assigns),
    do: EmbedsOneRenderer.render(assigns)

  def render(%{field: %{type: :embeds_many}} = assigns),
    do: EmbedsManyRenderer.render(assigns)

  def render(%{field: %{upload: %Upload{}}} = assigns), do: UploadRenderer.render(assigns)

  # A multi-value select renders as a checkbox group, for the reasons `MultiSelect` documents.
  # Hidden fields stay on the generic clause below, which renders them as a single
  # `<input type="hidden">` rather than a list of boxes nobody can see.
  def render(
        %{field: %{hidden: false, html_type: :select, data: %{select: %{multiple: true}}}} =
          assigns
      ),
      do: MultiSelect.render(assigns)

  # Standard :show / :form field.
  def render(assigns) do
    assigns =
      assigns
      |> assign(:input_classes, "auix-form-field-input")
      |> assign(:select_opts, BasicHelpers.get_select_options(assigns))

    ~H"""
    <%= if @field.hidden do %>
      <input type="hidden" id={"#{@field.html_id}-#{@auix.layout_type}"}
        {if @auix.layout_type == :form, do: %{name: @auix.form[@field.key].name, value: @auix.form[@field.key].value},
         else: %{name: @field.key, value: @auix.entity[@field.key]}} />
    <% else %>
      <div class="auix-form-field-container">
        <.default_render_input
            auix={@auix}
            field={@field}
            input_classes={@input_classes}
            select_opts={@select_opts}
        />
      </div>
    <% end %>
    """
  end

  # PRIVATE

  # --- index cell values ---

  @spec index_value(map()) :: Phoenix.LiveView.Rendered.t()
  # The related record's label is resolved once per render by the index renderer, with the same
  # options the form select offers; a foreign key no option offers renders as stored.
  defp index_value(
         %{
           field: %{
             html_type: :select,
             option_label: option_label,
             data: %{resource: resource, related_key: related_key}
           }
         } = assigns
       )
       when option_label != nil and resource != nil and related_key != nil do
    assigns = Map.put(assigns, :value, related_label(assigns))

    ~H"""
    {@value}
    """
  end

  # A select shows the label of its selected option, as the form and the show view do. A
  # multi-value select also holds a list, and `Phoenix.HTML.Safe` raises on a list of atoms, so the
  # generic clause below cannot render one either.
  defp index_value(%{field: %{html_type: :select, data: %{select: %{opts: _opts}}}} = assigns) do
    assigns = Map.put(assigns, :select_labels, select_labels(assigns))

    ~H"""
      {@select_labels}
    """
  end

  defp index_value(%{field: %{key: :selected_check__}, entity: entity, auix: auix} = assigns) do
    assigns =
      Map.put(assigns, :selected_id, BasicHelpers.primary_key_value(entity, auix.primary_key))

    ~H"""
      <.input
          name={"#{@field.key}#{@selected_id}"}
          value={Map.get(@entity, @field.key)}
          type={"#{@field.html_type}"}
          label={dt(@field.label)}
          disabled={@auix.selection.toggle_all_mode != :none}
        />
    """
  end

  defp index_value(assigns) do
    assigns = Map.put(assigns, :value, index_cell_value(assigns))

    ~H"""
    {@value}
    """
  end

  # `Phoenix.HTML.Safe` accepts only bytes, binaries and lists, so any other list -- a scalar array
  # attribute, for instance -- has to be joined before it reaches the template.
  @spec index_cell_value(map()) :: term()
  defp index_cell_value(%{entity: entity, field: %{key: key}}) do
    case Map.get(entity, key) do
      values when is_list(values) -> Enum.map_join(values, ", ", &to_string/1)
      value -> value
    end
  end

  @spec related_label(map()) :: term()
  defp related_label(%{entity: entity, field: %{key: key}, auix: auix}) do
    value = Map.get(entity, key)

    auix
    |> Map.get(:select_labels, %{})
    |> Map.get(key, %{})
    |> Map.get(to_string(value), value)
  end

  # Maps every selected value of a select, single or multiple, to its option label, falling back to
  # the raw value when the entity holds something the options no longer offer.
  @spec select_labels(map()) :: binary()
  defp select_labels(%{field: %{key: key, data: %{select: %{opts: opts}}}, entity: entity}) do
    labels = Map.new(opts, &option_label_pair/1)

    entity
    |> Map.get(key)
    |> List.wrap()
    |> Enum.map_join(", ", &Map.get(labels, to_string(&1), to_string(&1)))
  end

  # An option is a `{label, value}` pair or a bare value that is its own label.
  @spec option_label_pair(term()) :: {binary(), binary()}
  defp option_label_pair({label, value}), do: {to_string(value), to_string(label)}
  defp option_label_pair(value), do: {to_string(value), to_string(value)}

  # --- show / form inputs ---

  @spec default_render_input(map()) :: Phoenix.LiveView.Rendered.t()
  # There is no single-value input that could round-trip a scalar array, and `<input
  # type="unimplemented">` would be a lie the browser silently renders as a text box. The value is
  # displayed read-only instead -- the same shape a many_to_many uses for its `:show` membership.
  defp default_render_input(%{field: %{html_type: :unimplemented}} = assigns) do
    assigns = Map.put(assigns, :items, read_only_items(assigns))

    ~H"""
      <div class="auix-form-field-container">
        <.auix_selected_list
          id={"#{@field.html_id}-#{@auix.layout_type}"}
          label={dt(@field.label)}
          items={@items}
          empty_message={dt("No items to show")}
        />
      </div>
    """
  end

  defp default_render_input(%{auix: %{layout_type: :form, primary_key: primary_key}} = assigns) do
    primary_key = if is_list(primary_key), do: List.first(primary_key), else: primary_key

    assigns =
      assigns
      |> BasicHelpers.assign_auix(:primary_key, primary_key)
      |> maybe_set_one_to_many_relation_to_readonly(assigns.auix[:one_to_many_related_key])

    ~H"""
      <div class="auix-form-field-container">
        <.input
          id={field_id(@auix.form, @field, @auix.primary_key, @auix.layout_type)}
          field={@auix.form[@field.key]}
          type={"#{@field.html_type}"}
          label={dt(@field.label)}
          options={@select_opts[:options]}
          multiple={@select_opts[:multiple]}
          readonly={@field.readonly}
          disabled={@field.disabled}
          class={@input_classes}
        />
      </div>
      <.maybe_create_hidden_field_for_one_to_many_field auix={@auix} field={@field}
        one_to_many_related_key={@auix[:one_to_many_related_key]} />
    """
  end

  defp default_render_input(%{auix: %{layout_type: :show, primary_key: primary_key}} = assigns) do
    primary_key = if is_list(primary_key), do: List.first(primary_key), else: primary_key
    assigns = BasicHelpers.assign_auix(assigns, :primary_key, primary_key)

    ~H"""
      <div class="auix-form-field-container">
        <.input
          id={field_id(@auix.entity, @field, @auix.primary_key, @auix.layout_type)}
          name={@field.key}
          value={Map.get(@auix.entity || %{}, @field.key)}
          type={"#{@field.html_type}"}
          label={dt(@field.label)}
          options={@select_opts[:options]}
          multiple={@select_opts[:multiple]}
          readonly={@field.readonly}
          disabled={true}
          class={@input_classes}
        />
      </div>
    """
  end

  # Reads the value from wherever the current layout keeps it -- the form on `:form`, the entity on
  # `:show` -- and normalises it to the list the read-only display expects.
  @spec read_only_items(map()) :: list()
  defp read_only_items(%{auix: %{layout_type: :form, form: form}, field: %{key: key}}),
    do: form[key].value |> List.wrap() |> Enum.map(&item_text/1)

  defp read_only_items(%{auix: %{entity: entity}, field: %{key: key}}),
    do: entity |> Map.get(key) |> List.wrap() |> Enum.map(&item_text/1)

  # A form holds whatever the client submitted: an item that is not text is shown as written.
  @spec item_text(term()) :: binary()
  defp item_text(item) when is_binary(item) or is_number(item) or is_atom(item),
    do: to_string(item)

  defp item_text(item) when is_struct(item),
    do: if(String.Chars.impl_for(item), do: to_string(item), else: inspect(item))

  defp item_text(item), do: inspect(item)

  @spec maybe_set_one_to_many_relation_to_readonly(map(), nil | atom()) :: map()
  defp maybe_set_one_to_many_relation_to_readonly(
         %{field: %{key: one_to_many_related_key} = field} = assigns,
         one_to_many_related_key
       ) do
    field
    |> struct(%{disabled: true, readonly: true})
    |> then(&Map.put(assigns, :field, &1))
  end

  defp maybe_set_one_to_many_relation_to_readonly(assigns, _one_to_many_related_key), do: assigns

  @spec maybe_create_hidden_field_for_one_to_many_field(map()) :: Phoenix.LiveView.Rendered.t()
  defp maybe_create_hidden_field_for_one_to_many_field(
         %{
           field: %{key: one_to_many_related_key},
           one_to_many_related_key: one_to_many_related_key
         } = assigns
       ) do
    ~H"""
      <.input
        field={@auix.form[@field.key]}
        type="hidden"
      />
    """
  end

  defp maybe_create_hidden_field_for_one_to_many_field(assigns), do: ~H""

  @spec field_id(struct() | map(), map(), atom(), atom()) :: binary()
  defp field_id(entity, field, primary_key, :show = layout_type) do
    "#{field.html_id}--#{Counter.next_count(:auix_fields_id)}--#{Map.get(entity || %{}, primary_key)}--#{layout_type}"
  end

  defp field_id(form, field, primary_key, :form = layout_type) do
    "#{field.html_id}--#{Form.input_id(form, field.key)}--#{item_text(form[primary_key].value)}--#{layout_type}"
  end
end
