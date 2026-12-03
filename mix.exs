defmodule Aurora.Uix.MixProject do
  use Mix.Project

  @source_url "https://github.com/wadvanced/aurora_uix"
  @version "0.2.2-rc.1"

  @spark_extensions Enum.join(
                      [
                        "Aurora.Uix.Layout.ResourceMetadata",
                        "Aurora.Uix.Layout.CreateUI",
                        "Aurora.Uix.Templates.Theme.Extension",
                        "Aurora.Uix.Layout.Options.Extension"
                      ],
                      ","
                    )

  def project do
    [
      app: :aurora_uix,
      version: @version,
      elixir: "~> 1.17",
      start_permanent: Mix.env() == :prod,
      consolidate_protocols: Mix.env() != :test,
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      deps: deps(),
      elixirc_paths: elixirc_paths(Mix.env()),
      xref: xref(Mix.env()),
      dialyzer: [
        plt_add_apps: [:eex, :mix],
        # A fixed project path, so scripts/build_cache.sh can pack and restore the PLTs.
        plt_local_path: "priv/plts",
        plt_core_path: "priv/plts",
        ignore_warnings: ".dialyzer.ignore-warnings"
      ],
      aliases: aliases(),
      listeners: [Phoenix.CodeReloader],
      # Hex
      description: "Low code UI for the elixir's Phoenix Framework",
      package: [
        name: "aurora_uix",
        maintainers: ["Federico Alcántara"],
        licenses: ["MIT"],
        links: %{"GitHub" => @source_url},
        files:
          ~w(.formatter.exs mix.exs README.md CHANGELOG.md LICENSE.md assets/js lib priv/static/css priv/static/classes.js),
        exclude_patterns: [
          ~r"/-local-.*",
          ~r"/aurora_uix_web*",
          ~r"/aurora_uix/guides/*",
          ~r"/aurora_uix/repo\.ex$",
          ~r"/aurora_uix/application\.ex$",
          ~r"^assets/js/app\.js$",
          ~r"^priv/static/css/.*-[0-9a-f]{32}\.css",
          ~r"\.gz$"
        ]
      ],

      # Docs
      name: "Aurora UIX",
      docs: [
        main: "overview",
        logo: "./guides/images/aurora_uix-icon.png",
        assets: %{
          "./guides/overview/images/" => "images",
          "./guides/core/images/" => "images",
          "./guides/customization/images/" => "images"
        },
        extras: [
          "CONTRIBUTING.md",
          "CHANGELOG.md",
          "guides/overview/overview.md",
          "guides/overview/theme_gallery.md",
          "guides/introduction/getting_started.md",
          "guides/tutorial/build_your_first_app.md",
          "guides/core/resource_metadata.md",
          "guides/core/layouts.md",
          "guides/core/liveview.md",
          "guides/core/handlers.md",
          "guides/core/live_updates.md",
          "guides/core/components.md",
          "guides/core/organizing_modules.md",
          "guides/core/ash_integration.md",
          "guides/core/ash_authorization.md",
          "guides/core/internationalization.md",
          "guides/customization/customization.md",
          "guides/customization/styling.md",
          "guides/customization/theming.md",
          "guides/customization/writing_a_style_bridge.md",
          "guides/customization/overriding_components.md",
          "guides/customization/predefined_renderers.md",
          "guides/customization/custom_actions.md",
          "guides/advanced/advanced_usage.md",
          "guides/advanced/custom_backends.md",
          "guides/advanced/troubleshooting.md",
          "guides/whats_new/0.2.1.md",
          "guides/whats_new/0.1.8.md"
        ],
        groups_for_extras: [
          Introduction: [
            ~r{guides/overview/.*},
            ~r{guides/introduction/.*},
            ~r{guides/tutorial/.*}
          ],
          "Core Concepts": ~r{guides/core/.*},
          "Customization & Extension": ~r{guides/customization/.*},
          Advanced: ~r{guides/advanced/.*},
          "What's New": ~r{guides/whats_new/.*},
          Developers: [~r"CONTRIBUTING.*", ~r"CHANGELOG.*"]
        ],
        groups_for_modules: [
          "Getting Started": [
            Aurora.Uix,
            Aurora.Uix.Dsl
          ],
          "LiveView Support": [
            Aurora.Uix.Events,
            Aurora.Uix.Live.ComponentHooks,
            Aurora.Uix.Navigation
          ],
          "Core Data Structures": [
            Aurora.Uix.Event,
            Aurora.Uix.Field.Upload,
            Aurora.Uix.Action,
            Aurora.Uix.Counter,
            Aurora.Uix.Field,
            Aurora.Uix.Filter,
            Aurora.Uix.Resource,
            Aurora.Uix.Selection,
            Aurora.Uix.Stack,
            Aurora.Uix.Stack.EmptyStackError
          ],
          Layouts: [
            Aurora.Uix.Layout.CreateUI.IndexColumns,
            Aurora.Uix.Layout.CreateUI.IndexLive,
            Aurora.Uix.Layout.Options.Definition,
            Aurora.Uix.Layout.Options.Extension,
            Aurora.Uix.Layout.Options.Extension.BuildOptions,
            Aurora.Uix.Layout.Options.Extension.Dsl,
            Aurora.Uix.Layout.Options.Option,
            Aurora.Uix.Layout.RenderTree,
            Aurora.Uix.Layout.ResourceMetadata.Dsl,
            Aurora.Uix.Layout.ResourceMetadata.ResolveResources,
            Aurora.Uix.Layout.CreateUI,
            Aurora.Uix.Layout.CreateUI.Dsl,
            Aurora.Uix.Layout.CreateUI.Call,
            Aurora.Uix.Layout.CreateUI.GenerateUI,
            Aurora.Uix.Layout.Helpers,
            Aurora.Uix.Layout.Options,
            Aurora.Uix.Layout.Options.Form,
            Aurora.Uix.Layout.Options.Index,
            Aurora.Uix.Layout.Options.Show,
            Aurora.Uix.Layout.ResourceMetadata
          ],
          "Layout Nodes": [
            Aurora.Uix.Layout.Node,
            Aurora.Uix.Layout.Node.Card,
            Aurora.Uix.Layout.Node.Field,
            Aurora.Uix.Layout.Node.Form,
            Aurora.Uix.Layout.Node.Group,
            Aurora.Uix.Layout.Node.Index,
            Aurora.Uix.Layout.Node.Inline,
            Aurora.Uix.Layout.Node.Section,
            Aurora.Uix.Layout.Node.Sections,
            Aurora.Uix.Layout.Node.Show,
            Aurora.Uix.Layout.Node.Stacked
          ],
          "Parsers & Integration": [
            Aurora.Uix.Parser,
            Aurora.Uix.Parsers.Common,
            Aurora.Uix.Integration.Connector,
            Aurora.Uix.Integration.ContextParserDefaults,
            Aurora.Uix.Integration.Crud,
            Aurora.Uix.Integration.FieldsParser
          ],
          "Context Integration": [
            Aurora.Uix.Integration.Ctx.ContextParserDefaults,
            Aurora.Uix.Integration.Ctx.Crud,
            Aurora.Uix.Integration.Ctx.CrudSpec,
            Aurora.Uix.Integration.Ctx.FieldsParser
          ],
          "Ash Integration": [
            Aurora.Uix.Integration.Ash.ContextParserDefaults,
            Aurora.Uix.Integration.Ash.Crud,
            Aurora.Uix.Integration.Ash.CrudSpec,
            Aurora.Uix.Integration.Ash.FieldsParser,
            Aurora.Uix.Integration.Ash.QueryParser
          ],
          "Default Integration": [
            Aurora.Uix.Integration.Default.FieldsParser
          ],
          "Template System": [
            Aurora.Uix.Templates.Theme.Definition,
            Aurora.Uix.Templates.Theme.Extension,
            Aurora.Uix.Templates.Theme.Extension.BuildRules,
            Aurora.Uix.Templates.Theme.Extension.Dsl,
            Aurora.Uix.Templates.Theme.Include,
            Aurora.Uix.Templates.Theme.Rule,
            Aurora.Uix.Template,
            Aurora.Uix.Templates.Basic,
            Aurora.Uix.Templates.CssSanitizer,
            Aurora.Uix.Templates.Theme,
            Aurora.Uix.Templates.ThemeHelper
          ],
          Renderers: [
            Aurora.Uix.Renderer,
            Aurora.Uix.RendererRegistrar,
            Aurora.Uix.Renderers,
            Aurora.Uix.Renderers.BuiltIn,
            Aurora.Uix.Templates.Basic.Renderers.DefaultRenderer,
            Aurora.Uix.Templates.Basic.Renderers.Predefined.ToggleSwitch,
            Aurora.Uix.Templates.Basic.Renderers.Predefined.Color,
            Aurora.Uix.Templates.Basic.Renderers.Predefined.Badge,
            Aurora.Uix.Templates.Basic.Renderers.Predefined.ProgressBar,
            Aurora.Uix.Templates.Basic.Renderers.Predefined.Url,
            Aurora.Uix.Templates.Basic.Renderers.Predefined.Rating
          ],
          "Basic Template - Actions": [
            Aurora.Uix.Templates.Basic.Actions.ManyToMany,
            Aurora.Uix.Templates.Basic.Actions.MultiSelect,
            Aurora.Uix.Templates.Basic.Actions,
            Aurora.Uix.Templates.Basic.Actions.EmbedsMany,
            Aurora.Uix.Templates.Basic.Actions.Form,
            Aurora.Uix.Templates.Basic.Actions.Index,
            Aurora.Uix.Templates.Basic.Actions.OneToMany,
            Aurora.Uix.Templates.Basic.Actions.ShowComponent
          ],
          "Basic Template - Components": [
            Aurora.Uix.Templates.Basic.Components,
            Aurora.Uix.Templates.Basic.Components.FilteringComponents,
            Aurora.Uix.Templates.Basic.ConfirmButton,
            Aurora.Uix.Templates.Basic.CoreComponents,
            Aurora.Uix.Templates.Basic.EmbedsManyComponent,
            Aurora.Uix.Templates.Basic.RoutingComponents
          ],
          "Basic Template - Generators": [
            Aurora.Uix.Templates.Basic.Generators.FormGenerator,
            Aurora.Uix.Templates.Basic.Generators.IndexGenerator,
            Aurora.Uix.Templates.Basic.Generators.ShowComponentGenerator,
            Aurora.Uix.Templates.Basic.ModulesGenerator
          ],
          "Basic Template - Handlers": [
            Aurora.Uix.Templates.Basic.Handlers.IndexComponent,
            Aurora.Uix.Templates.Basic.Handlers.IndexComponentImpl,
            Aurora.Uix.Templates.Basic.Handlers.IndexList,
            Aurora.Uix.Templates.Basic.Handlers.Form,
            Aurora.Uix.Templates.Basic.Handlers.FormImpl,
            Aurora.Uix.Templates.Basic.Handlers.Index,
            Aurora.Uix.Templates.Basic.Handlers.IndexImpl,
            Aurora.Uix.Templates.Basic.Handlers.ShowComponent,
            Aurora.Uix.Templates.Basic.Handlers.ShowComponentImpl
          ],
          "Basic Template - Renderers": [
            Aurora.Uix.Templates.Basic.Renderers.ManyToMany,
            Aurora.Uix.Templates.Basic.Renderers.MultiSelect,
            Aurora.Uix.Templates.Basic.Renderers.OneToOne,
            Aurora.Uix.Templates.Basic.Renderers.UploadRenderer,
            Aurora.Uix.Templates.Basic.Helpers,
            Aurora.Uix.Templates.Basic.Renderer,
            Aurora.Uix.Templates.Basic.Renderers.EmbedsManyRenderer,
            Aurora.Uix.Templates.Basic.Renderers.EmbedsOneRenderer,
            Aurora.Uix.Templates.Basic.Renderers.FieldRenderer,
            Aurora.Uix.Templates.Basic.Renderers.FormRenderer,
            Aurora.Uix.Templates.Basic.Renderers.IndexRenderer,
            Aurora.Uix.Templates.Basic.Renderers.ManyToOne,
            Aurora.Uix.Templates.Basic.Renderers.OneToMany,
            Aurora.Uix.Templates.Basic.Renderers.SectionsRenderer,
            Aurora.Uix.Templates.Basic.Renderers.ShowComponentRenderer
          ],
          "Basic Template - Themes": [
            Aurora.Uix.Templates.Basic.Themes.Breakpoints,
            Aurora.Uix.Templates.Basic.Themes.ThemeBase,
            Aurora.Uix.Templates.Basic.Themes.Baseline,
            Aurora.Uix.Templates.Basic.Themes.Base,
            Aurora.Uix.Templates.Basic.Themes.BaseVariables,
            Aurora.Uix.Templates.Basic.Themes.BlueGraphite,
            Aurora.Uix.Templates.Basic.Themes.VitreousMarble,
            Aurora.Uix.Templates.Basic.Themes.WhiteCharcoal
          ],
          "General Helpers": [
            Aurora.Uix.Repo,
            Aurora.Uix.BehaviourHelper,
            Aurora.Uix.ComponentsResolver,
            Aurora.Uix.ComponentsResolverHelper,
            Aurora.Uix.CoreComponentsImporter,
            Aurora.Uix.GettextResolver,
            Aurora.Uix.GettextBackend,
            Aurora.Uix.Helpers.Common,
            Aurora.Uix.RouteHelper
          ],
          "Mix Tasks": [
            Mix.Tasks.Auix.Gen.TailwindClasses,
            Mix.Tasks.Auix.Gen.Icons,
            Mix.Tasks.Auix.Gen.Stylesheet
          ]
        ],
        exclude: ["lib/aurora_uix_web/**/*", "lib/aurora_uix/guides/**/*"],
        before_closing_body_tag: &before_closing_body_tag/1,
        filter_modules: &filter_modules/2
      ]
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger, :runtime_tools]
    ]
    |> demo_application(Mix.env())

    # end
  end

  # Mix deps.
  defp deps do
    [
      {:sobelow, "~> 0.14", only: [:dev, :test], runtime: false},
      {:ash, "~> 3.39"},
      {:ash_phoenix, "~> 2.3"},
      {:ash_postgres, "~> 2.16", only: [:dev, :test]},
      {:aurora_ctx, "~> 0.1.11"},
      {:accessible, "~> 0.3"},
      {:bandit, "~> 1.15", only: [:dev, :test]},
      {:css_parser, "~> 0.1"},
      {:gettext, "~> 1.0"},
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.2.0",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1,
       only: :dev,
       runtime: false},
      {:phoenix, "~> 1.8"},
      {:phoenix_ecto, "~> 4.7"},
      {:phoenix_html, "~> 4.4"},
      {:phoenix_live_dashboard, "~> 0.9", only: [:dev, :test]},
      {:phoenix_live_view, "~> 1.2"},
      {:phoenix_live_reload, "~> 1.7", only: :dev},
      {:simple_sat, "~> 0.1"},
      {:struct_inspect, "~> 0.1"},

      ## Dev and test dependencies: the demo app and the asset build
      {:telemetry_metrics, "~> 1.2", only: [:dev, :test]},
      {:telemetry_poller, "~> 1.3", only: [:dev, :test]},
      {:esbuild, "~> 0.10", only: [:dev, :test], runtime: Mix.env() == :dev},

      ## Test dependencies
      {:credo, "~> 1.7", only: [:dev, :test], runtime: false},
      {:dialyxir, "~> 1.4", only: [:dev], runtime: false},
      {:doctor, "~> 0.23", only: :dev, runtime: false},
      {:ex_doc, "~> 0.40", only: [:dev, :test], runtime: false},
      {:image, "~> 0.75", only: :test},
      {:lazy_html, ">= 0.0.0", only: :test},
      {:sourceror, "~> 1.13", only: [:dev, :test], runtime: false},
      {:wallaby, "~> 0.31", only: :test, runtime: false}
    ]
  end

  # The demo app of dev and test starts its repo, PubSub and endpoint; a host compiles this
  # package in :prod, where the library starts nothing.
  defp demo_application(application, env) when env in [:dev, :test],
    do: Keyword.put(application, :mod, {Aurora.Uix.Application, []})

  defp demo_application(application, _env), do: application

  defp elixirc_paths(:test), do: ["lib", "test/support/"]
  defp elixirc_paths(_), do: ["lib"]

  defp xref(:test) do
    "test/cases_live"
    |> xref_excluded_test_modules()
    |> then(&[exclude: &1])
  end

  defp xref(_), do: []

  defp xref_excluded_test_modules(prefix) do
    prefix
    |> File.ls!()
    |> Enum.filter(&String.ends_with?(&1, ".exs"))
    |> Enum.reduce([], &test_module_name("#{prefix}/#{&1}", &2))
  end

  defp test_module_name(file_name, acc) do
    file_name
    |> File.read!()
    |> String.split("\n")
    |> Enum.filter(&(String.starts_with?(&1, "defmodule ") and String.ends_with?(&1, "Test do")))
    |> List.first()
    |> String.split()
    |> Enum.at(1)
    |> expanded_test_module_names(acc)
  end

  defp expanded_test_module_names(name, acc) do
    Enum.reduce(
      [
        "Product.Index",
        "ProductTransaction.Index",
        "ProductLocation.Index",
        "Product.Show",
        "ProductTransaction.Show",
        "ProductLocation.Show"
      ],
      acc,
      &[Module.concat(name, &1) | &2]
    )
  end

  defp aliases do
    [
      "assets.build": [
        "compile",
        "phx.digest.clean --all",
        "auix.gen.icons",
        "auix.gen.stylesheet --baseline --force",
        "esbuild aurora_uix",
        "phx.digest"
      ],
      "assets.deploy": [
        "compile",
        "phx.digest.clean --all",
        "auix.gen.icons",
        "auix.gen.stylesheet --baseline --force",
        "esbuild aurora_uix",
        "phx.digest"
      ],
      "assets.setup": ["esbuild.install --if-missing"],
      consistency: [
        "auix.gen.tailwind_classes",
        "format",
        "spark.formatter --extensions #{@spark_extensions}",
        "compile --warnings-as-errors",
        "credo --strict",
        "dialyzer",
        "doctor",
        "sobelow --config"
      ]
    ]
  end

  # ExDoc's copy button joins the text of the child elements of `code`, so a plain `text` block
  # (no highlighting spans) copies as empty. This copies the whole text of such blocks instead.
  defp before_closing_body_tag(_),
    do: """
    <script type="module" src="https://cdnjs.cloudflare.com/ajax/libs/mermaid/10.4.0/mermaid.esm.min.mjs"></script>
    <script>
      document.addEventListener("click", (event) => {
        const button = event.target.closest("pre > .copy-button")
        const code = button && button.parentElement.querySelector(":scope > code")
        if (!code || code.children.length > 0) return
        event.stopImmediatePropagation()
        navigator.clipboard.writeText(code.textContent).then(() => {
          button.classList.add("clicked")
          setTimeout(() => button.classList.remove("clicked"), 3000)
        })
      }, true)
    </script>
    """

  defp filter_modules(module, _map) do
    module
    |> to_string()
    |> process_starts_with()
  end

  defp process_starts_with(module) do
    ["Elixir.Aurora.Uix.Guides", "Elixir.Aurora.UixWeb"]
    |> Enum.map(fn string -> module |> String.starts_with?(string) |> Kernel.!() end)
    |> Enum.all?()
  end
end
