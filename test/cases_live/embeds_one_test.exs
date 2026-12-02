defmodule Aurora.UixWeb.Test.EmbedsOneTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  alias Aurora.Uix.Guides.Accounts
  alias Aurora.Uix.Guides.Accounts.User
  alias Aurora.Uix.Repo
  alias Aurora.Uix.Templates.Basic.Handlers.FormParams
  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers

  auix_resource_metadata(:user, context: Accounts, schema: User)

  # The embedded resources show one field read-only each.
  auix_resource_metadata :user__profile, schema: User.Profile do
    field(:dark_mode, readonly: true)
  end

  auix_resource_metadata :user__emails, schema: User.Email do
    field(:name, readonly: true)
  end

  auix_create_ui do
    index_columns(:user, [:given_name, :family_name, :profile])

    edit_layout :user,
      new_title: "Embeds one" do
      stacked do
        inline([:given_name, :family_name])
        inline([:avatar_url])
        stacked([:profile, :emails])
      end
    end
  end

  test "Show data", %{conn: conn} do
    test_count = 5
    delete_all_accounts_data()
    create_sample_users(test_count)

    {:ok, view, html} = live(conn, "/embeds-one-users")
    refute html =~ "Profile"
    assert html =~ "Given Name"

    assert(
      view
      |> render()
      |> LazyHTML.from_document()
      |> LazyHTML.query("table.auix-items-table tbody tr")
      |> Enum.count() == test_count
    )
  end

  test "New data", %{conn: conn} do
    delete_all_accounts_data()

    {:ok, view, html} = live(conn, "/embeds-one-users/new")
    assert html =~ "Embeds one"
    assert html =~ "Creates a new &#39;User&#39; record in your database"

    view
    |> form(
      "#auix-user-form",
      %{
        "user" => %{
          "given_name" => "John Test",
          "family_name" => "thetest@test.com",
          "avatar_url" => "https://noexist-avatar.svg",
          "profile" => %{
            "online" => true,
            "dark_mode" => false,
            "visibility" => "friends_only"
          }
        }
      }
    )
    |> render_submit()

    # A form opened at its own URL has no page to go back to: the save returns to the index.
    assert view |> assert_patch() |> URI.parse() |> Map.fetch!(:path) == "/embeds-one-users"

    users = Accounts.list_users()

    users
    |> List.first()
    |> tap(&assert(&1.given_name == "John Test"))
    |> tap(&assert(&1.family_name == "thetest@test.com"))
    |> tap(&assert(&1.avatar_url == "https://noexist-avatar.svg"))
    |> tap(&assert(&1.profile.online == true))
    # Read-only in the profile layout: a new profile takes no value for it.
    |> tap(&assert(&1.profile.dark_mode == nil))
    |> tap(&assert(&1.profile.visibility == :friends_only))

    check_a_save_writes_only_the_embed_fields_the_embed_layouts_o(conn)
    check_an_entry_keeps_the_key_the_form_submits_for_it_whether(conn)
    check_an_embed_value_no_input_of_the_form_sends_changes_nothi(conn)
  end

  @doc false
  @spec host_emails(map()) :: binary()
  def host_emails(_assigns), do: ""

  @spec layout_renderer(term(), atom(), function()) :: term()
  defp layout_renderer(%{tag: :field, name: name} = node, name, renderer),
    do: Map.put(node, :config, Keyword.put(Map.get(node, :config, []), :renderer, renderer))

  defp layout_renderer(%{inner_elements: inner_elements} = node, name, renderer),
    do: %{node | inner_elements: Enum.map(inner_elements, &layout_renderer(&1, name, renderer))}

  defp layout_renderer(nodes, name, renderer) when is_list(nodes),
    do: Enum.map(nodes, &layout_renderer(&1, name, renderer))

  defp layout_renderer(node, _name, _renderer), do: node

  @spec drop_field(term(), atom()) :: term()
  defp drop_field(%{inner_elements: inner_elements} = node, name) do
    kept = Enum.reject(inner_elements, &match?(%{tag: :field, name: ^name}, &1))
    %{node | inner_elements: Enum.map(kept, &drop_field(&1, name))}
  end

  defp drop_field(node, _name), do: node

  # Part of "New data".
  @spec check_a_save_writes_only_the_embed_fields_the_embed_layouts_o(Plug.Conn.t()) :: term()
  defp check_a_save_writes_only_the_embed_fields_the_embed_layouts_o(conn) do
    delete_all_accounts_data()

    [user] =
      create_sample_users(1, %{emails: [%User.Email{email: "orig@test.com", name: "Orig"}]})

    [email] = user.emails
    {:ok, view, _html} = live(conn, "/embeds-one-users/#{user.id}/edit")

    view
    |> element("#auix-user-form")
    |> render_submit(%{
      "user" => %{
        "profile" => %{"online" => "true", "dark_mode" => "true"},
        "emails" => %{"0" => %{"id" => email.id, "email" => "new@test.com", "name" => "Forged"}}
      }
    })

    saved = Repo.get!(User, user.id)
    assert saved.profile.online == true
    assert saved.profile.dark_mode == false
    assert [%{email: "new@test.com", name: "Orig"}] = saved.emails

    # The profile keeps the id of the record's own profile, so a save without it updates that one.
    {:ok, reopened, _html} = live(conn, "/embeds-one-users/#{user.id}/edit")

    reopened
    |> with_target("#auix-user-edit-modal [data-phx-component]")
    |> render_click("save", %{"user" => %{"profile" => %{"online" => "false"}}})

    assert Repo.get!(User, user.id).profile.online == false

    # An embed whose form offers nothing for editing submits only its read-only values: a record
    # without the embed gets none, and a record with it keeps its own.
    %{socket: %{assigns: %{auix: auix}}} = :sys.get_state(reopened.pid)

    form_auix = %{
      configurations: auix.configurations,
      resource_name: :user,
      layout_tree: BasicHelpers.get_layout(auix, :user, :form),
      fields_to_reject: [:online, :visibility],
      entity: nil
    }

    params = %{"given_name" => "N", "profile" => %{"online" => "true", "dark_mode" => "true"}}

    assert FormParams.for_save(form_auix, params) == %{"given_name" => "N"}

    assert FormParams.for_save(%{form_auix | entity: saved}, params) ==
             %{
               "given_name" => "N",
               "profile" => %{"id" => saved.profile.id, "dark_mode" => false}
             }
  end

  # Part of "New data".
  @spec check_an_entry_keeps_the_key_the_form_submits_for_it_whether(Plug.Conn.t()) :: term()
  defp check_an_entry_keeps_the_key_the_form_submits_for_it_whether(conn) do
    delete_all_accounts_data()

    [user] =
      create_sample_users(1, %{emails: [%User.Email{email: "orig@test.com", name: "Orig"}]})

    [email] = user.emails
    {:ok, view, _html} = live(conn, "/embeds-one-users/#{user.id}/edit")
    %{socket: %{assigns: %{auix: auix}}} = :sys.get_state(view.pid)

    # The emails layout without its `id` field: the form still submits the entry's hidden key.
    without_id =
      update_in(auix.configurations.user__emails.layout_trees.form, &drop_field(&1, :id))

    form_auix = %{
      configurations: without_id.configurations,
      resource_name: :user,
      layout_tree: BasicHelpers.get_layout(auix, :user, :form),
      entity: user
    }

    params = %{"emails" => %{"0" => %{"id" => email.id, "email" => "new@test.com"}}}

    for filter <- [&FormParams.for_validate/2, &FormParams.for_save/2] do
      assert filter.(form_auix, params) == params
    end

    # A `renderer:` the form layout sets on a field is declared for the form: the save takes
    # what it sends, here for the emails, which the default rules would read entry by entry.
    in_layout = %{
      form_auix
      | layout_tree: layout_renderer(form_auix.layout_tree, :emails, &__MODULE__.host_emails/1)
    }

    own_shape = %{"emails" => %{"work" => %{"email" => "w@test.com"}}}
    assert FormParams.for_save(in_layout, own_shape) == own_shape
    assert FormParams.for_save(form_auix, own_shape) == %{}
  end

  # Part of "New data".
  @spec check_an_embed_value_no_input_of_the_form_sends_changes_nothi(Plug.Conn.t()) :: term()
  defp check_an_embed_value_no_input_of_the_form_sends_changes_nothi(conn) do
    delete_all_accounts_data()

    [user] =
      create_sample_users(1, %{emails: [%User.Email{email: "orig@test.com", name: "Orig"}]})

    {:ok, view, _html} = live(conn, "/embeds-one-users/#{user.id}/edit")
    form = with_target(view, "#auix-user-edit-modal [data-phx-component]")

    # A profile without its id is the record's own profile while the form validates, as it is on
    # a save; no value at all for an embed leaves the embed as it is.
    # Inside an embed, the keys the form library reads as its own are text, and the entries of a
    # list come under their position.
    for params <- [
          %{"profile" => %{"online" => "true"}},
          %{"profile" => %{"id" => %{"a" => 1}, "visibility" => %{"a" => 1}}},
          %{"profile" => nil},
          %{"profile" => ""},
          %{"emails" => nil},
          %{"emails" => %{"0" => %{"_persistent_id" => %{"a" => 1}, "email" => "a@b.c"}}},
          %{"emails" => %{"abc" => %{"name" => "n"}, "-1" => %{"name" => "m"}}}
        ] do
      assert is_binary(render_click(form, "validate", %{"user" => params})), inspect(params)
    end

    # Entries that do not come under their position are not an emptied list: the save keeps the
    # stored ones.
    render_click(form, "save", %{
      "user" => %{"profile" => nil, "emails" => %{"abc" => %{"name" => "n"}}}
    })

    saved = Repo.get!(User, user.id)
    assert saved.profile.id == user.profile.id
    assert [%{email: "orig@test.com"}] = saved.emails
  end
end
