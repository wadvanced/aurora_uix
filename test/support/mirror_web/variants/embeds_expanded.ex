defmodule Aurora.UixWeb.Test.Mirror.Variants.EmbedsExpanded do
  @moduledoc """
  The `embeds-expanded` views variant: the embedded contacts of a product opened by default, with
  replaced action icons.

  ## Key Features

  - Declares the contacts as expanded in the layouts only: a boolean in the form layout and a
    function of the assigns in the show layout
  - Replaces the add and remove entry icons of the contacts
  - Places the packaging, and shows the packaging notes and the contact names read-only in their
    embed layouts; the packaging layout has two sections

  ## Key Constraints

  - Only for test scenarios
  - Used through `Aurora.UixWeb.Test.MirrorAsh.EmbedsExpanded` and
    `Aurora.UixWeb.Test.MirrorCtx.EmbedsExpanded`
  """

  alias Aurora.UixWeb.Test.Mirror.Variants.EmbedsExpanded
  alias Aurora.UixWeb.Test.Mirror.Variants.Renderers, as: RenderersVariant

  @doc """
  Declares the variant's resources and UI in the caller.

  ## Parameters
  - `opts` (keyword()) - `backend: :ash | :ctx`.

  ## Returns
  Macro.t() - The quoted variant.
  """
  @spec __using__(keyword()) :: Macro.t()
  defmacro __using__(opts) do
    quote do
      use Aurora.UixWeb.Test.Mirror, unquote(opts)

      # The packaging has a renderer the layouts share, which leaves each one to the default
      # renderer.
      mirror_resource :product do
        field(:packaging, renderer: &RenderersVariant.shared_default/1)
      end

      auix_create_ui do
        edit_layout :product do
          stacked([
            :reference,
            :name,
            :quantity_initial,
            :packaging,
            contacts: [
              expanded: true,
              action_icons: [
                default_header_enable_add_entry: "hero-sparkles",
                default_remove_entry: "hero-x-mark"
              ]
            ]
          ])
        end

        show_layout :product do
          stacked([:reference, :name, contacts: [expanded: &EmbedsExpanded.always_expanded/1]])
        end

        edit_layout :product__packaging do
          sections do
            section "Packing" do
              inline([:material])
            end

            section "Handling" do
              inline([:fragile, {:notes, [readonly: true]}])
            end
          end
        end

        edit_layout :product__contacts do
          inline([:email, {:name, [readonly: true]}])
        end

        show_layout :product__contacts do
          inline([:email, :name])
        end
      end
    end
  end

  @doc false
  @spec always_expanded(map()) :: boolean()
  def always_expanded(_assigns), do: true
end
