defmodule Aurora.Uix.Templates.Basic.Renderers.Predefined.Url do
  @moduledoc """
  Predefined `:url` renderer for string fields holding a link.

  - `:index` — editing is not special; delegates to the default plain-text cell,
    since a clickable link here would compete with the row's click-to-show navigation.
  - `:show` — the value as a clickable link opening in a new tab.
  - `:form` — editing is not special; delegates to the default text input.
  """

  use Aurora.Uix.Renderer

  alias Aurora.Uix.Renderers

  @impl Aurora.Uix.Renderer
  def render(%{auix: %{layout_type: :show}} = assigns) do
    assigns = assign(assigns, :value, display_value(assigns))

    ~H"""
    <div class="auix-show-field">
      <span class="auix-label">{dt(@field.label)}</span>
      <.link :if={link?(@value)} href={@value} target="_blank" rel="noopener" class="auix-url">
        {@value}
      </.link>
      <span :if={not link?(@value) and @value not in [nil, ""]}>{"#{@value}"}</span>
    </div>
    """
  end

  def render(%{auix: %{layout_type: lt}} = assigns) when lt in [:index, :form],
    do: Renderers.default(assigns)

  # A link raises for a scheme it does not know, such as `javascript:`. A stored value with one
  # is shown as text; a value without a scheme stays a link.
  @link_schemes ~w(http: https: ftp: ftps: mailto: news: irc: gopher: nntp: feed: telnet: mms:
                   rtsp: svn: tel: fax: xmpp:)

  @spec link?(term()) :: boolean()
  defp link?(value) when is_binary(value) and value != "",
    do: String.starts_with?(value, @link_schemes) or not scheme?(value)

  defp link?(_value), do: false

  @spec scheme?(binary()) :: boolean()
  defp scheme?("/" <> _rest), do: false

  defp scheme?(value) do
    case :binary.match(value, [":", "/", "?", "#"]) do
      {position, 1} -> binary_part(value, position, 1) == ":"
      :nomatch -> false
    end
  end
end
