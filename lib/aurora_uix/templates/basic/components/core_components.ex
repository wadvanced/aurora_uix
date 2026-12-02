defmodule Aurora.Uix.Templates.Basic.CoreComponents do
  @moduledoc """
  Provides the core set of reusable UI components for Aurora UIX: modals, forms, inputs, flash
  messages, headers, lists and icons.

  Most functions in this module follow those of a Phoenix application's `core_components.ex`, styled
  with the `auix-*` classes.

  ## Key Features
  - Provides modal, form, flash, and input components for LiveView UIs.
  - All components are built with CSS classes for customization via the theme system.
  - Includes icon support via [Heroicons](https://heroicons.com). See `icon/1` for usage.
  - Designed for extensibility and override in your own application.
  - Well-documented with doc strings and declarative assigns for each component.
  - All components are compatible with Phoenix LiveView and Phoenix.Component.

  > #### Note {: .info}
  > This module may be injected as the core components module depending on the Aurora UIX template configuration.
  > Dynamic selection and import of the core components module is handled via `use Aurora.Uix.CoreComponentsImporter`,
  > which imports the core components module of the configured template (this module for the Basic
  > template).

  """
  use Aurora.Uix.GettextResolver
  use Phoenix.Component

  use Aurora.Uix.ComponentsResolver, :core_components

  alias Phoenix.HTML.Form
  alias Phoenix.LiveView.JS
  alias Phoenix.LiveView.Rendered

  require Logger

  @copyable_show_warnings? Application.compile_env(:aurora_uix, :copyable_show_warnings?, true)

  @doc """
  Renders a modal.

  ## Examples

      <.modal id="confirm-modal">
        This is a modal.
      </.modal>

  JS commands may be passed to the `:on_cancel` to configure
  the closing/cancel event, for example:

      <.modal id="confirm" on_cancel={JS.navigate(~p"/posts")}>
        This is another modal.
      </.modal>

  Set `hide_on_cancel?={false}` when `on_cancel` lets the server decide whether the modal
  closes: the modal then stays visible until the server removes it.

  """
  attr(:id, :string, required: true)
  attr(:show, :boolean, default: false)
  attr(:on_cancel, JS, default: %JS{})

  attr(:hide_on_cancel?, :boolean,
    default: true,
    doc: "when false, a cancel runs only `on_cancel` and the modal stays visible until removed"
  )

  attr(:auix, :map, default: %{})
  attr(:host_components, :any)
  slot(:inner_block, required: true)

  @spec modal(map) :: Rendered.t()
  def modal(%{host_components: nil} = assigns) do
    ~H"""
    <div
      id={@id}
      phx-mounted={@show && show_modal(@id)}
      phx-remove={hide_modal(@id)}
      data-cancel={if @hide_on_cancel?, do: JS.exec(@on_cancel, "phx-remove"), else: @on_cancel}
      class="auix-modal"
    >
      <div id={"#{@id}-bg"} class="auix-modal-background" aria-hidden="true" />
      <div
        class="auix-modal-container"
        aria-labelledby={"#{@id}-title"}
        aria-describedby={"#{@id}-description"}
        role="dialog"
        aria-modal="true"
        tabindex="0"
      >
        <div class="auix-modal-content">
          <div class="auix-modal-box">
            <.focus_wrap
              id={"#{@id}-container"}
              phx-window-keydown={JS.exec("data-cancel", to: uix_id_selector(@id))}
              phx-key="escape"
              phx-click-away={JS.exec("data-cancel", to: uix_id_selector(@id))}
              class="auix-modal-focus-wrap"
            >
              <div class="auix-modal-box-content">
                <div class="auix-modal-close-button-container">
                  <button
                    phx-click={JS.exec("data-cancel", to: uix_id_selector(@id))}
                    type="button"
                    class="auix-modal-close-button"
                    aria-label={dt("close")}
                  >
                    <.icon
                    name="hero-x-mark" class="auix-icon-size-button" />
                  </button>
                </div>
                <div id={"#{@id}-content"}>
                  {render_slot(@inner_block)}
                </div>
              </div>
            </.focus_wrap>
          </div>
        </div>
      </div>
    </div>
    """
  end

  resolve_component_for(:modal)

  @doc """
  Renders flash notices.

  ## Examples

      <.flash kind={:info} flash={@flash} />
      <.flash kind={:info} phx-mounted={uix_show("#flash")}>Welcome Back!</.flash>
  """
  attr(:id, :string, doc: "the optional id of flash container")
  attr(:flash, :map, default: %{}, doc: "the map of flash messages to display")
  attr(:title, :string, default: nil)

  attr(:kind, :atom,
    values: [:info, :success, :warning, :error],
    doc: "used for styling and flash lookup"
  )

  attr(:host_components, :any)
  attr(:rest, :global, doc: "the arbitrary HTML attributes to add to the flash container")

  slot(:inner_block, doc: "the optional inner block that renders the flash message")

  @spec flash(map) :: Rendered.t()
  def flash(%{host_components: nil} = assigns) do
    assigns = assign_new(assigns, :id, fn -> "flash-#{assigns.kind}" end)

    ~H"""
    <div
        :if={msg = render_slot(@inner_block) || Phoenix.Flash.get(@flash, @kind)}
        id={@id}
        phx-click={JS.push("lv:clear-flash", value: %{key: @kind}) |> uix_hide(uix_id_selector(@id))}
        role="alert"
        class={"auix-flash--#{@kind}"}
        {@rest}>
      <div :if={@title} class="auix-flash-title">
        <div>
          <.icon :if={@kind == :info} name="hero-information-circle-mini" class="auix-icon-size-4" />
          <.icon :if={@kind == :success} name="hero-check-circle-mini" class="auix-icon-size-4" />
          <.icon :if={@kind == :warning} name="hero-exclamation-triangle-mini" class="auix-icon-size-4" />
          <.icon :if={@kind == :error} name="hero-exclamation-circle-mini" class="auix-icon-size-4" />
          <span>{@title}</span>
        </div>
        <button type="button" class="auix-flash-close-button" aria-label={dt("close")}>
          <.icon name="hero-x-circle" />
        </button>
      </div>
      <div class="auix-flash-message"><.format_message msg={msg} /></div>
    </div>
    """
  end

  resolve_component_for(:flash)

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr(:flash, :map, required: true, doc: "the map of flash messages")
  attr(:id, :string, default: "flash-group", doc: "the optional id of flash container")
  attr(:host_components, :any)

  @spec flash_group(map()) :: Rendered.t()
  def flash_group(%{host_components: nil} = assigns) do
    ~H"""
    <div id={@id}>
      <.flash kind={:info} title={dt("Success!")} flash={@flash} />
      <.flash kind={:error} title={dt("Error!")} flash={@flash} />
      <.flash
        id="client-error"
        kind={:error}
        title={dt("We can't find the internet")}
        phx-disconnected={uix_show(".phx-client-error #client-error")}
        phx-connected={uix_hide("#client-error")}
        hidden
      >
        {dt("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="auix-icon-size-3 auix-animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={dt("Something went wrong!")}
        phx-disconnected={uix_show(".phx-server-error #server-error")}
        phx-connected={uix_hide("#server-error")}
        hidden
      >
        {dt("Hang in there while we get back on track")}
        <.icon name="hero-arrow-path" class="auix-icon-size-3 auix-animate-spin" />
      </.flash>
    </div>
    """
  end

  resolve_component_for(:flash_group)

  @doc """
  Renders a simple form.

  ## Examples

      <.simple_form for={@form} phx-change="validate" phx-submit="save">
        <.input field={@form[:email]} label="Email"/>
        <.input field={@form[:username]} label="Username" />
        <:actions>
          <.button>Save</.button>
        </:actions>
      </.simple_form>
  """
  attr(:for, :any, required: true, doc: "the data structure for the form")
  attr(:as, :any, default: nil, doc: "the server side parameter to collect all input under")
  attr(:host_components, :any)

  attr(:rest, :global,
    include: ~w(autocomplete name rel action enctype method novalidate target multipart),
    doc: "the arbitrary HTML attributes to apply to the form tag"
  )

  slot(:inner_block, required: true)
  slot(:actions, doc: "the slot for form actions, such as a submit button")

  @spec simple_form(map) :: Rendered.t()
  def simple_form(%{host_components: nil} = assigns) do
    ~H"""
    <.form :let={f} for={@for} as={@as} {@rest}>
      <div class="auix-simple-form-content">
        {render_slot(@inner_block, f)}
        <div :for={action <- @actions} class="auix-simple-form-actions">
          {render_slot(action, f)}
        </div>
      </div>
    </.form>
    """
  end

  resolve_component_for(:simple_form)

  @doc """
  Renders a button.

  ## Examples

      <.button>Send!</.button>
      <.button phx-click="go" class="ml-2">Send!</.button>
  """
  attr(:type, :string, default: nil)
  attr(:host_components, :any)

  attr(:class, :string,
    default: "auix-button",
    doc:
      "color/variant class; one of auix-button, auix-button--alt, auix-button--danger, auix-index-all-action-button"
  )

  attr(:rest, :global, include: ~w(disabled form name value))

  slot(:inner_block, required: true)

  @spec button(map) :: Rendered.t()
  def button(%{host_components: nil} = assigns) do
    ~H"""
    <button
      type={@type}
      class={["auix-button-default", @class]}
      {@rest}
    >
      {render_slot(@inner_block)}
    </button>
    """
  end

  resolve_component_for(:button)

  @doc """
  Renders an input with label and error messages.

  A `Phoenix.HTML.FormField` may be passed as argument,
  which is used to retrieve the input name, id, and values.
  Otherwise all attributes may be passed explicitly.

  ## Types

  This function accepts all HTML input types, considering that:

    * You may also set `type="select"` to render a `<select>` tag

    * `type="checkbox"` is used exclusively to render boolean values

    * For live file uploads, see `Phoenix.Component.live_file_input/1`

  See https://developer.mozilla.org/en-US/docs/Web/HTML/Element/input
  for more information. Unsupported types, such as hidden and radio,
  are best written directly in your templates.

  ## Copyable inputs

  When `copyable` is set to `true`, a copy-to-clipboard button is rendered next to
  the input. Two requirements must be met for this to work:

    1. The input **must** have a valid, non-empty `id`. Without one the copy button
       silently does nothing. A `Logger.warning` is emitted at render time when this
       condition is not met (suppressible via `config :aurora_uix, :copyable_show_warnings?, false`).

    2. When calling `<.input copyable>` outside the generated UI (e.g. from a custom
       `renderer:` function), you must render through Aurora UIX core components or
       import them via `use Aurora.Uix.CoreComponentsImporter`, so the
       `AuixCopyToClipboard` JS hook and associated markup are available.

  ## Examples

      <.input field={@form[:email]} type="email" />
      <.input name="my-input" errors={["oh no!"]} />
  """
  attr(:id, :any, default: nil)
  attr(:name, :any)
  attr(:label, :string, default: nil)
  attr(:value, :any)

  attr(:type, :string, default: "text")

  attr(:field, Phoenix.HTML.FormField,
    doc: "a form field struct retrieved from the form, for example: @form[:email]"
  )

  attr(:errors, :list, default: [])
  attr(:checked, :boolean, doc: "the checked flag for checkbox inputs")
  attr(:prompt, :string, default: nil, doc: "the prompt for select inputs")
  attr(:options, :list, doc: "the options to pass to Phoenix.HTML.Form.options_for_select/2")
  attr(:multiple, :boolean, default: false, doc: "the multiple flag for select inputs")

  attr(:fieldset_class, :string, default: "", doc: "optional label class adendum")
  attr(:label_class, :string, default: "", doc: "optional label class adendum")
  attr(:input_class, :string, default: "", doc: "optional input class adendum")
  attr(:option_class, :string, default: "", doc: "optional option class adendum for select")
  attr(:omit_label?, :boolean, default: false, doc: "If true, label is not rendered at all")

  attr(:copyable, :boolean,
    default: false,
    doc:
      "If true, renders a copy-to-clipboard button next to the input. Requires a valid, non-empty `id`."
  )

  attr(:host_components, :any)

  attr(:rest, :global,
    include: ~w(accept autocomplete capture cols disabled form list max maxlength min minlength
                multiple pattern placeholder readonly required rows size step)
  )

  @spec input(map) :: Rendered.t()
  def input(%{field: %Phoenix.HTML.FormField{} = field, host_components: nil} = assigns) do
    errors = if Phoenix.Component.used_input?(field), do: field.errors, else: []

    assigns =
      assigns
      |> assign(field: nil, id: assigns.id || field.id)
      |> assign(:errors, Enum.map(errors, &translate_error(&1)))
      |> assign_new(:name, fn -> if assigns.multiple, do: field.name <> "[]", else: field.name end)
      |> assign_new(:value, fn -> field.value end)

    input(assigns)
  end

  def input(%{type: "checkbox", host_components: nil} = assigns) do
    assigns =
      assign_new(assigns, :checked, fn ->
        Form.normalize_value("checkbox", single_value(assigns[:value]))
      end)

    ~H"""
    <fieldset class={["auix-fieldset", @fieldset_class]}>
      <label :if={!@omit_label?} class={["auix-checkbox-label", @label_class]}>
        <input type="hidden" name={@name} value="false" disabled={@rest[:disabled]} />
        <input
          type="checkbox"
          id={@id}
          name={@name}
          value="true"
          checked={@checked}
          class={["auix-checkbox", @input_class]}
          {@rest}
        />
        <%= if is_binary(@label) do %>
          {@label}
        <% end %>
      </label>
      <.error :for={msg <- @errors}>{msg}</.error>
    </fieldset>
    """
  end

  def input(%{type: "select", host_components: nil} = assigns) do
    ~H"""
    <fieldset class={["auix-fieldset", @fieldset_class]}>
      <.label :if={!@omit_label?} class={"auix-select-label " <> @label_class} for={@id}>{@label}</.label>
      <select
        id={@id}
        name={@name}
        class={["auix-select", @input_class]}
        multiple={@multiple}
        {@rest}
      >
        <option class={@option_class} :if={@prompt} value="">{@prompt}</option>
        {Phoenix.HTML.Form.options_for_select(@options, selected_values(@value))}
      </select>
      <.error :for={msg <- @errors}>{msg}</.error>
    </fieldset>
    """
  end

  def input(%{type: "textarea", host_components: nil} = assigns) do
    maybe_log_copyable_warning(assigns)

    ~H"""
    <fieldset class={["auix-fieldset", @fieldset_class]}>
      <.label :if={!@omit_label?} class={@label_class} for={@id}>{@label}</.label>
      <div class={if @copyable, do: "auix-copyable-container auix-copyable-container--textarea", else: ""}>
        <textarea
          id={@id}
          name={@name}
          class={[(if @errors == [], do: "auix-textarea",
              else: "auix-textarea--errors"),
            @input_class
          ]}
          {@rest}
        ><%= Phoenix.HTML.Form.normalize_value("textarea", single_value(@value)) %></textarea>
        <button
          :if={@copyable}
          type="button"
          id={"#{@id}-copy-button"}
          phx-hook="AuixCopyToClipboard"
          data-auix-copy-target={@id}
          data-auix-copied-message={dt("Copied!")}
          class="auix-copyable-button"
          aria-label={dt("Copy to clipboard")}
        >
          <.icon name="hero-clipboard-document" class="auix-icon-size-4" />
        </button>
      </div>
      <.error :for={msg <- @errors}>{msg}</.error>
    </fieldset>
    """
  end

  # All other inputs text, datetime-local, url, password, etc. are handled here...
  def input(%{host_components: nil} = assigns) do
    maybe_log_copyable_warning(assigns)

    ~H"""
    <fieldset class={["auix-fieldset", @fieldset_class]}>
      <.label :if={!@omit_label?} class={@label_class} for={@id}>{@label}</.label>
      <div class={if @copyable, do: "auix-copyable-container", else: ""}>
        <input
          type={@type}
          name={@name}
          id={@id}
          value={input_value(@type, single_value(@value))}
          class={[(if @errors == [], do: "auix-input", else: "auix-input--errors"), @input_class]}
          {@rest}
        />
        <button
          :if={@copyable}
          type="button"
          id={"#{@id}-copy-button"}
          phx-hook="AuixCopyToClipboard"
          data-auix-copy-target={@id}
          data-auix-copied-message={dt("Copied!")}
          class="auix-copyable-button"
          aria-label={dt("Copy to clipboard")}
        >
          <.icon name="hero-clipboard-document" class="auix-icon-size-4" />
        </button>
      </div>
      <.error :for={msg <- @errors}>{msg}</.error>
    </fieldset>
    """
  end

  resolve_component_for(:input)

  # A form holds whatever the client submitted for a field. A value an input cannot show, a map or
  # a list that is not text, renders as no value.
  @spec single_value(term()) :: term()
  defp single_value(value) when is_non_struct_map(value), do: nil

  defp single_value(values) when is_list(values),
    do: if(Enum.all?(values, &is_binary/1), do: values)

  defp single_value(value), do: value

  # A date-time input takes `YYYY-MM-DDTHH:MM`. A stored value outside the years 0000..9999 has no
  # such form: it is shown as its own text, so the record still opens.
  @spec input_value(binary(), term()) :: term()
  defp input_value("datetime-local", %{year: year} = value) when year < 0 or year > 9999,
    do: to_string(value)

  defp input_value("datetime-local", value) when is_binary(value) do
    if value =~ ~r/\A\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}/,
      do: Form.normalize_value("datetime-local", value),
      else: value
  end

  defp input_value(type, value), do: Form.normalize_value(type, value)

  @spec selected_values(term()) :: term()
  defp selected_values(values) when is_list(values),
    do: Enum.reject(values, &(is_list(&1) or is_non_struct_map(&1)))

  defp selected_values(value), do: single_value(value)

  @doc """
  Renders a label.
  """
  attr(:for, :string, default: nil)
  attr(:host_components, :any)
  attr(:class, :string, default: nil, doc: "class override")
  slot(:inner_block, required: true)

  @spec label(map) :: Rendered.t()
  def label(%{host_components: nil} = assigns) do
    ~H"""
    <label for={@for} class={["auix-label", @class]}>
      {render_slot(@inner_block)}
    </label>
    """
  end

  resolve_component_for(:label)

  @doc """
  Generates a generic error message.
  """
  attr(:host_components, :any)
  slot(:inner_block, required: true)

  @spec error(map) :: Rendered.t()
  def error(%{host_components: nil} = assigns) do
    ~H"""
    <p class="auix-error-message">
      <.icon name="hero-exclamation-circle-mini" class="auix-icon-size-5" />
      {render_slot(@inner_block)}
    </p>
    """
  end

  resolve_component_for(:error)

  @doc """
  Renders a header with title.
  """
  attr(:host_components, :any)
  attr(:class, :string, default: nil)

  slot(:inner_block, required: true)
  slot(:subtitle)
  slot(:actions)

  @spec header(map) :: Rendered.t()
  def header(%{host_components: nil} = assigns) do
    ~H"""
    <header class={[(if @actions == [], do: "auix-header", else: "auix-header--top-actions"), @class]}>
      <div class="auix-header-title-container">
        <h1 class="auix-header-title">
          {render_slot(@inner_block)}
        </h1>
        <%= if @subtitle != [] do %>
          <p class="auix-header-subtitle">
            {render_slot(@subtitle)}
          </p>
        <% end %>
      </div>
      <div class="auix-header--bottom-actions">{render_slot(@actions)}</div>
    </header>
    """
  end

  resolve_component_for(:header)

  @doc """
  Renders a data list.

  ## Examples

      <.list>
        <:item title="Title"><%= @post.title %></:item>
        <:item title="Views"><%= @post.views %></:item>
      </.list>
  """
  attr(:host_components, :any)

  slot :item, required: true do
    attr(:title, :string, required: true)
  end

  @spec list(map) :: Rendered.t()
  def list(%{host_components: nil} = assigns) do
    ~H"""
    <div class="auix-list">
      <dl class="auix-list-container">
        <div :for={item <- @item} class="auix-list-item">
          <dt class="auix-list-item-title">{item.title}</dt>
          <dd class="auix-list-item-content">{render_slot(item)}</dd>
        </div>
      </dl>
    </div>
    """
  end

  resolve_component_for(:list)

  @doc """
  Renders a back navigation link.

  ## Examples

      <.back navigate={~p"/posts"}>Back to posts</.back>
  """
  attr(:navigate, :any, required: true)
  attr(:host_components, :any)
  slot(:inner_block, required: true)

  @spec back(map) :: Rendered.t()
  def back(%{host_components: nil} = assigns) do
    ~H"""
    <div class="auix-back-link-container">
      <.link
        navigate={@navigate}
        class="auix-back-link"
      >
        <.icon name="hero-arrow-left" class="auix-icon-size-3" />
        {render_slot(@inner_block)}
      </.link>
    </div>
    """
  end

  resolve_component_for(:back)

  @doc """
  Renders a [Heroicon](https://heroicons.com).

  Heroicons come in four styles – outline, solid, mini and micro.
  By default, the outline style is used; the others are applied with the `-solid`, `-mini` and
  `-micro` suffixes.

  You can customize the size and colors of the icons by setting
  width, height, and background color classes.

  The icon classes come from the application's Heroicons setup, or from the file
  `mix auix.gen.icons` writes to `assets/css/auix-icons.css` (see "Icons Configuration" in the
  Getting Started guide).

  ## Examples

      <.icon name="hero-x-mark-solid" />
      <.icon name="hero-arrow-path" class="auix-icon-size-3 auix-animate-spin" />
  """
  attr(:name, :string, required: true)
  attr(:host_components, :any)
  attr(:class, :string, default: nil)

  @spec icon(map) :: Rendered.t()
  def icon(%{host_components: nil, name: "hero-" <> _} = assigns) do
    ~H"""
    <span class={[@name, @class]} />
    """
  end

  resolve_component_for(:icon)

  @doc """
  Renders the icon of an action.

  The icon is told apart by its text: a name starting with `hero-` is a
  [Heroicon](https://heroicons.com), a text starting with `/` or `http` is an image URL, and any
  other text, such as `"←"`, is shown as it is. An atom is read as its text.

  ## Examples

      <.action_icon icon="hero-plus" class="auix-icon-size-button" />
      <.action_icon icon="/images/archive.svg" class="auix-icon-size-5" />
      <.action_icon icon="←" />
  """
  attr(:icon, :any,
    required: true,
    doc: "a hero icon name (atom, string), an image URL, a character"
  )

  attr(:class, :string, default: nil, doc: "classes added to the icon, such as its size")
  attr(:host_components, :any)

  @spec action_icon(map) :: Rendered.t()
  def action_icon(%{host_components: nil} = assigns) do
    icon = to_string(assigns.icon)
    assigns = assigns |> assign(:icon_text, icon) |> assign(:icon_kind, icon_kind(icon))

    ~H"""
    <.icon :if={@icon_kind == :hero} name={@icon_text} class={@class} />
    <img :if={@icon_kind == :url} src={@icon_text} alt="" class={["auix-action-icon-image", @class]} />
    <span :if={@icon_kind == :text} class={["auix-action-icon-text", @class]}>{@icon_text}</span>
    """
  end

  resolve_component_for(:action_icon)

  @doc """
  Renders the content of an action button: its icon and its label.

  From the `sm` breakpoint up the label shows and the icon hides; below it only the icon shows.
  With `icon_always?`, the icon shows at every width and only the label hides below the
  breakpoint. Put the label on the button as `title` and `aria-label` too, so it stays available
  when it hides.

  ## Examples

      <.button title="Archive" aria-label="Archive">
        <.action_content icon="hero-archive-box" label="Archive" />
      </.button>
  """
  attr(:icon, :any, required: true, doc: "the icon, as `action_icon/1` takes it")
  attr(:label, :any, required: true, doc: "the label")
  attr(:icon_always?, :boolean, default: false, doc: "shows the icon at every width")
  attr(:icon_class, :string, default: "auix-icon-size-button", doc: "classes added to the icon")
  attr(:host_components, :any)

  @spec action_content(map) :: Rendered.t()
  def action_content(%{host_components: nil} = assigns) do
    ~H"""
    <span :if={not @icon_always?} class="auix-action-icon"><.action_icon icon={@icon} class={@icon_class} /></span>
    <.action_icon :if={@icon_always?} icon={@icon} class={@icon_class} />
    <span class="auix-action-label">{@label}</span>
    """
  end

  resolve_component_for(:action_content)

  ## JS Commands

  @doc """
  Shows an element by adding classes for a transition animation.

  ## Examples

      <button phx-click={uix_show("#my-element")}>Show</button>
  """
  @spec uix_show(JS.t() | nil, binary) :: JS.t()
  def uix_show(js \\ %JS{}, selector) do
    JS.show(js,
      to: selector,
      time: 300,
      transition:
        {"auix-show-transition", "auix-show-transition--start", "auix-show-transition-end"}
    )
  end

  @doc """
  Builds a CSS selector matching an element by id, with an optional id suffix.

  Unlike `#id`, the attribute selector is valid for any id value, including ids
  that start with a digit (such as UUIDv7) or contain special characters.

  ## Examples

      uix_id_selector("019b-7dd2")
      #=> ~s([id="019b-7dd2"])
  """
  @spec uix_id_selector(term(), binary) :: binary
  def uix_id_selector(id, suffix \\ "") do
    escaped = "#{id}#{suffix}" |> String.replace("\\", "\\\\") |> String.replace("\"", "\\\"")
    ~s([id="#{escaped}"])
  end

  @doc """
  Hides an element by adding classes for a transition animation.

  ## Examples

      <button phx-click={uix_hide("#my-element")}>Hide</button>
  """
  @spec uix_hide(JS.t() | nil, binary) :: JS.t()
  def uix_hide(js \\ %JS{}, selector) do
    JS.hide(js,
      to: selector,
      time: 200,
      transition:
        {"auix-hide-transition", "auix-hide-transition--start", "auix-hide-transition--end"}
    )
  end

  @doc """
  Shows a modal with transition animations.
  The modal must have a container with the given ID and child elements with IDs
  suffixed with "-bg" and "-container".

  ## Examples

      <button phx-click={show_modal("confirm-modal")}>Open modal</button>
  """
  @spec show_modal(JS.t() | nil, binary) :: JS.t()
  def show_modal(js \\ %JS{}, id) when is_binary(id) do
    js
    |> JS.show(to: uix_id_selector(id))
    |> JS.show(
      to: uix_id_selector(id, "-bg"),
      time: 300,
      transition:
        {"auix-show-modal-transition", "auix-show-modal-transition--start",
         "auix-show-modal-transition--end"}
    )
    |> uix_show(uix_id_selector(id, "-container"))
    |> JS.add_class("auix-show-modal", to: "body")
    |> JS.focus_first(to: uix_id_selector(id, "-content"))
  end

  @doc """
  Hides a modal with transition animations.
  The modal must have a container with the given ID and child elements with IDs
  suffixed with "-bg" and "-container".

  ## Examples

      <button phx-click={hide_modal("confirm-modal")}>Close modal</button>
  """
  @spec hide_modal(JS.t() | nil, binary) :: JS.t()
  def hide_modal(js \\ %JS{}, id) do
    js
    |> JS.hide(
      to: uix_id_selector(id, "-bg"),
      transition:
        {"auix-hide-modal-transition", "auix-hide-modal-transition--start",
         "auix-hide-modal-transition--end"}
    )
    |> uix_hide(uix_id_selector(id, "-container"))
    |> JS.remove_class("auix-show-modal", to: "body")
    |> JS.pop_focus()
  end

  @doc """
  Translates an error message using gettext.
  """
  @spec translate_error(tuple) :: binary
  def translate_error({msg, opts}) do
    # When using gettext, we typically pass the strings we want
    # to translate as a static argument:
    #
    #     # Translate the number of files with plural rules
    #     dngettext("errors", "1 file", "%{count} files", count)
    #
    # However the error messages in our forms and APIs are generated
    # dynamically, so we need to translate them by calling Gettext
    # with our gettext backend as first argument. Translations are
    # available in the errors.po file (as we use the "errors" domain).
    if count = opts[:count] do
      Gettext.dngettext(gettext_backend(), "errors", msg, msg, count, opts)
    else
      Gettext.dgettext(gettext_backend(), "errors", msg, opts)
    end
  end

  @doc """
  Translates the errors for a field from a keyword list of errors.
  """
  @spec translate_errors(list, keyword) :: list
  def translate_errors(errors, field) when is_list(errors) do
    for {^field, {msg, opts}} <- errors, do: translate_error({msg, opts})
  end

  ## PRIVATE
  @spec format_message(map) :: Rendered.t()
  defp format_message(%{msg: [_msg]} = assigns) do
    ~H"""
    {@msg}
    """
  end

  defp format_message(%{msg: msgs} = assigns) when is_list(msgs) do
    ~H"""
    <ul>
      <li :for={msg <- @msg}>{msg}</li>
    </ul>
    """
  end

  defp format_message(%{msg: msg} = assigns) when is_binary(msg) do
    ~H"""
    {@msg}
    """
  end

  defp format_message(assigns) do
    ~H"""
    {inspect(@msg)}
    """
  end

  @spec maybe_log_copyable_warning(map()) :: :ok
  if @copyable_show_warnings? do
    defp maybe_log_copyable_warning(%{copyable: true, id: id})
         when is_nil(id) or id == "" do
      Logger.warning(
        "Aurora UIX: a copyable input was rendered without a valid `id`. " <>
          "The copy-to-clipboard button will not work. " <>
          "Pass an `id` attribute (or a `field`) to the `<.input>` component."
      )

      :ok
    end
  end

  defp maybe_log_copyable_warning(_assigns), do: :ok

  # How `action_icon/1` shows an icon: a Heroicon, an image, the text itself.
  @spec icon_kind(binary()) :: :hero | :url | :text
  defp icon_kind("hero-" <> _name), do: :hero
  defp icon_kind("/" <> _path), do: :url
  defp icon_kind("http" <> _url), do: :url
  defp icon_kind(_text), do: :text
end
