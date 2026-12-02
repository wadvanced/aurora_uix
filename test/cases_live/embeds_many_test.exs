defmodule Aurora.UixWeb.Test.EmbedsManyTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  alias Aurora.Uix.Guides.Accounts
  alias Aurora.Uix.Guides.Accounts.User
  alias Aurora.Uix.Repo
  alias Aurora.Uix.Templates.Basic.EmbedsManyComponent

  auix_resource_metadata(:user, context: Accounts, schema: User)

  auix_create_ui do
    index_columns(:user, [:given_name, :family_name, :emails])

    edit_layout :user,
      new_title: "Embeds many" do
      stacked do
        inline([:given_name, :family_name])
        inline([:avatar_url])
        stacked([:profile, :emails])
      end
    end
  end

  test "Show list embeds-many", %{conn: conn} do
    test_count = 5
    delete_all_accounts_data()

    create_sample_users(test_count)

    {:ok, _view, html} = live(conn, "/embeds-many-users")
    refute html =~ "Emails"
    assert html =~ "Given Name"

    assert(
      html
      |> LazyHTML.from_document()
      |> LazyHTML.query("table.auix-items-table tbody tr")
      |> Enum.count() == test_count
    )
  end

  test "Show from list embeds-many", %{conn: conn} do
    test_count = 1
    delete_all_accounts_data()

    user =
      test_count
      |> create_sample_users(%{
        profile: %{online: true, dark_mode: true, visibility: :public},
        emails: [
          %{email: "is_paul@test.com", name: "Work"},
          %{email: "personal_paul@test.com", name: "Home"}
        ]
      })
      |> List.first()

    {:ok, view, _html} = live(conn, "/embeds-many-users/#{user.id}/show")

    # The show view lists the entries: it adds, validates and removes none, and an index that is
    # not a number removes none.
    embeds = with_target(view, ".auix-embeds-many-container")

    for {event, params} <- [
          {"remove-entry", %{"entry_index" => 0}},
          {"remove-entry", %{"entry_index" => "0"}},
          {"toggle-add-embeds", %{}},
          {"validate", %{"email" => "x@y.z"}},
          {"add-embeds-many", %{"email" => "x@y.z", "name" => "N"}},
          {"no_such_event", %{}}
        ] do
      assert is_binary(render_click(embeds, event, params)), "#{event} #{inspect(params)}"
    end

    view
    |> Kernel.tap(
      &assert(has_element?(&1, "div.auix-show-container a[name='auix-edit-user'] button"))
    )
    |> Kernel.tap(
      &assert(
        has_element?(
          &1,
          "div.auix-show-container input[name='given_name'][value='#{user.given_name}']"
        )
      )
    )
    |> Kernel.tap(
      &assert(
        has_element?(
          &1,
          "div.auix-show-container input[name='avatar_url'][value='#{user.avatar_url}']"
        )
      )
    )
    |> Kernel.tap(
      &assert(
        has_element?(
          &1,
          "div.auix-show-container input[id^='auix-field-user__profile-online-'][value='#{user.profile.online}']"
        )
      )
    )
    |> Kernel.tap(
      &assert(
        has_element?(
          &1,
          "div.auix-show-container input[id^='auix-field-user__profile-dark_mode-'][value='#{user.profile.dark_mode}']"
        )
      )
    )
    |> Kernel.tap(
      &assert(
        has_element?(
          &1,
          "div.auix-show-container select[id^='auix-field-user__profile-visibility-'] option[selected][value='#{user.profile.visibility}']"
        )
      )
    )
    |> Kernel.tap(
      &has_element?(
        &1,
        "details[name^='auix-details-auix-field-user-emails-'] input[name='email'][value='#{Enum.at(user.emails, 0).email}']"
      )
    )
    |> Kernel.tap(
      &has_element?(
        &1,
        "details[name^='auix-details-auix-field-user-emails-'] input[name='email'][value='#{Enum.at(user.emails, 1).email}']"
      )
    )
    |> Kernel.tap(
      &has_element?(
        &1,
        "details[name^='auix-details-auix-field-user-emails-'] input[name='name'][value='#{Enum.at(user.emails, 0).name}']"
      )
    )
    |> Kernel.tap(
      &has_element?(
        &1,
        "details[name^='auix-details-auix-field-user-emails-'] input[name='name'][value='#{Enum.at(user.emails, 1).name}']"
      )
    )
  end

  test "Create new user with emails", %{conn: conn} do
    delete_all_accounts_data()

    {:ok, view, _html} = live(conn, "/embeds-many-users/new")
    embeds = with_target(view, ".auix-embeds-many-container")

    # Adding an entry the user has not changed yet leaves the entry form open.
    render_click(embeds, "toggle-add-embeds", %{})

    assert is_binary(
             render_click(embeds, "add-embeds-many", %{"email" => "x@y.z", "name" => "N"})
           )

    # A hook can push an event value that is not a map.
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}}}

    assert {:noreply, ^socket} =
             EmbedsManyComponent.handle_event(
               "validate",
               "x",
               socket
             )

    check_an_entry_that_fails_its_validation_keeps_the_form_open(conn)
    check_removing_the_last_entry_then_changing_and_saving_saves(conn)
  end

  # Part of "Create new user with emails".
  @spec check_an_entry_that_fails_its_validation_keeps_the_form_open(Plug.Conn.t()) :: term()
  defp check_an_entry_that_fails_its_validation_keeps_the_form_open(conn) do
    delete_all_accounts_data()
    [user] = create_sample_users(1, %{emails: [%{email: "only@test.com", name: "Work"}]})

    {:ok, view, _html} = live(conn, "/embeds-many-users/#{user.id}/edit")

    view
    |> form("#auix-user-form", %{"user" => %{"emails" => %{"0" => %{"email" => "not an email"}}}})
    |> render_submit()

    assert has_element?(view, "#auix-user-form")
    assert has_element?(view, "#flash-error", "emails.email:")
    assert [%{email: "only@test.com"}] = Repo.get!(User, user.id).emails
  end

  # Part of "Create new user with emails".
  @spec check_removing_the_last_entry_then_changing_and_saving_saves(Plug.Conn.t()) :: term()
  defp check_removing_the_last_entry_then_changing_and_saving_saves(conn) do
    delete_all_accounts_data()
    [user] = create_sample_users(1, %{emails: [%{email: "only@test.com", name: "Work"}]})

    {:ok, view, _html} = live(conn, "/embeds-many-users/#{user.id}/edit")

    view
    |> with_target(".auix-embeds-many-container")
    |> render_click("remove-entry", %{"entry_index" => 0})

    # The field now renders one hidden input, which the form submits as "", with the entries
    # count showing in the collapsed field.
    assert has_element?(view, "input[type='hidden'][name='user[emails]']")
    assert view |> form("#auix-user-form") |> render_change() |> is_binary()
    assert has_element?(view, "input[type='hidden'][name='user[emails]']")

    view |> form("#auix-user-form") |> render_submit()

    assert Repo.get!(User, user.id).emails == []
  end
end
