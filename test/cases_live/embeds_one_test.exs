defmodule Aurora.UixWeb.Test.EmbedsOneTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  alias Aurora.Uix.Guides.Accounts
  alias Aurora.Uix.Guides.Accounts.User
  alias Aurora.Uix.Repo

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
  end

  test "a save writes only the embed fields the embed layouts offer for editing", %{conn: conn} do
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
  end
end
