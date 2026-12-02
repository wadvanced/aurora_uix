defmodule Aurora.UixWeb.Test.AshEmbedsTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test
  use Phoenix.Component

  alias Aurora.Uix.Guides.Blog.Author
  alias Aurora.Uix.Guides.Blog.Post

  alias Aurora.Uix.Integration.Ash.Crud, as: AshCrud
  alias Aurora.Uix.Integration.Ash.CrudSpec, as: AshCrudSpec

  alias Aurora.Uix.Templates.Basic.Helpers, as: BasicHelpers
  alias Aurora.UixWeb.Test.AshEmbedsTest

  auix_resource_metadata(:author, schema: Author, order_by: [:bio])

  auix_resource_metadata :post, schema: Post, order_by: [published_at: :desc] do
    field(:tags, expanded: &__MODULE__.always_expanded/1)
  end

  @doc false
  @spec always_expanded(map()) :: boolean()
  def always_expanded(_assigns), do: true

  auix_create_ui do
    index_columns(:author, [:name, :posts_count, :latest_post_title, :last_published_at])

    edit_layout :author do
      stacked([:name, :email, :posts, :posts_count, :latest_post_title, :post_titles])
    end

    edit_layout :post,
      new_title: "Embeds many" do
      stacked do
        inline([:status])
        stacked([:title, :content])
        stacked([:comment, :tags])
        stacked([:summary])
      end
    end
  end

  test "Show from list embeds-many", %{conn: conn} do
    test_count = 1
    delete_all_blog_data()

    author =
      1
      |> create_sample_authors()
      |> List.first()

    post =
      test_count
      |> create_sample_posts(%{
        author_id: author.id,
        comment: %{description: "My super comment"},
        tags: [
          %{name: "one"},
          %{name: "two"}
        ]
      })
      |> List.first()

    {:ok, view, _html} = live(conn, "/ash-embeds-posts/#{post.id}/show")

    view
    |> Kernel.tap(
      &assert(has_element?(&1, "div.auix-show-container a[name='auix-edit-post'] button"))
    )
    |> Kernel.tap(
      &assert(
        has_element?(
          &1,
          "div.auix-show-container input[name='title'][value='#{post.title}']"
        )
      )
    )
    |> Kernel.tap(
      &assert(
        has_element?(
          &1,
          "div.auix-show-container input[name='content'][value='#{post.content}']"
        )
      )
    )
    |> Kernel.tap(
      &assert(
        has_element?(
          &1,
          "div.auix-show-container select[name='status'] option[selected=''][value='#{post.status}']"
        )
      )
    )
    |> Kernel.tap(
      &assert(
        has_element?(
          &1,
          "div.auix-show-container input[id^='auix-field-post__comment-description-'][value='#{post.comment.description}']"
        )
      )
    )
    |> Kernel.tap(
      &has_element?(
        &1,
        "details[name^='auix-details-auix-field-post-tags-'] input[name='name'][value='#{Enum.at(post.tags, 0).name}']"
      )
    )
    |> Kernel.tap(
      &has_element?(
        &1,
        "details[name^='auix-details-auix-field-post-tags-'] input[name='name'][value='#{Enum.at(post.tags, 1).name}']"
      )
    )
  end

  test "embeds_many with :expanded renders the details open in show and edit", %{conn: conn} do
    delete_all_blog_data()

    author =
      1
      |> create_sample_authors()
      |> List.first()

    post =
      1
      |> create_sample_posts(%{
        author_id: author.id,
        comment: %{description: "My super comment"},
        tags: [%{name: "one"}]
      })
      |> List.first()

    details_open = "details[name^='auix-details-auix-field-post-tags-'][open]"

    {:ok, show_view, _html} = live(conn, "/ash-embeds-posts/#{post.id}/show")
    assert has_element?(show_view, details_open)

    {:ok, edit_view, _html} = live(conn, "/ash-embeds-posts/#{post.id}/edit")
    assert has_element?(edit_view, details_open)

    check_removing_the_last_entry_then_changing_and_saving_saves(conn)
    check_an_embed_value_no_input_of_the_form_sends_leaves_the_fo(conn)
  end

  test "Test forms creation", %{conn: _conn} do
    delete_all_blog_data()

    data =
      Ash.create!(Post, %{title: "Test post", comment: %{}})

    crud_spec = %AshCrudSpec{
      action: %{name: :update},
      resource: Post,
      auix_action_name: :change_function
    }

    field_name = :comment

    form =
      crud_spec
      |> AshCrud.change(data, :post, %{})
      |> to_form()

    assigns = %{field: form[field_name], inner_block: []}

    assert Phoenix.LiveViewTest.render_component(&inputs_for/1, assigns) =~
             "post[comment]"
  end

  test "Validate that summary calculation is a good resource" do
    summary_resource =
      :post
      |> AshEmbedsTest.auix_resource()
      |> get_in([:fields, :summary])

    assert summary_resource.type == :string
    assert summary_resource.html_type == :text
    assert summary_resource.label == "Summary"
  end

  test "Validate that posts_count aggregation is a good resource" do
    post_count_resource =
      :author
      |> AshEmbedsTest.auix_resource()
      |> get_in([:fields, :posts_count])

    assert post_count_resource.type == :integer
    assert post_count_resource.html_type == :number
    assert post_count_resource.label == "Posts Count"
  end

  test "Generated fields referenced in layouts are added to auix_preloads" do
    preloads = AshEmbedsTest.auix_preloads()

    assert :summary in preloads.post
    assert :posts_count in preloads.author
    assert :latest_post_title in preloads.author
    assert :post_titles in preloads.author
  end

  describe "aggregate kinds beyond :count" do
    test "each kind is a usable resource, typed from the aggregated attribute" do
      fields = get_in(AshEmbedsTest.auix_resource(:author), [:fields])

      assert %{type: :string, html_type: :text} = fields.latest_post_title
      assert %{type: :utc_datetime} = fields.last_published_at
      # A `:list` carries its item's type, and renders read-only like any other array.
      assert %{type: :string, html_type: :unimplemented} = fields.post_titles
    end

    test "a :first aggregate is usable as an index column and renders its value", %{conn: conn} do
      delete_all_blog_data()

      author = 1 |> create_sample_authors() |> List.first()
      _posts = create_sample_posts(1, %{author_id: author.id, title: "Aggregated title"})

      {:ok, index_view, _html} = live(conn, "/ash-embeds-authors")
      assert has_element?(index_view, "th", "Latest Post Title")
      assert has_element?(index_view, "td", "Aggregated title")

      # `:count` was blank in the index for the same reason -- the list query applied no preload --
      # so it guards the fix too.
      assert has_element?(index_view, "td", "1")

      {:ok, show_view, _html} = live(conn, "/ash-embeds-authors/#{author.id}/show")

      assert has_element?(
               show_view,
               "input[name='latest_post_title'][value='Aggregated title'][disabled]"
             )
    end
  end

  test "Show renders a calculation value without a manual read-action load", %{conn: conn} do
    delete_all_blog_data()

    author =
      1
      |> create_sample_authors()
      |> List.first()

    post =
      1
      |> create_sample_posts(%{author_id: author.id, comment: %{}})
      |> List.first()

    {:ok, view, _html} = live(conn, "/ash-embeds-posts/#{post.id}/show")

    assert has_element?(
             view,
             "div.auix-show-container input[name='summary'][value='#{post.title} is #{post.status}'][disabled]"
           )
  end

  # Part of "embeds_many with :expanded renders the details open in show and edit".
  @spec check_removing_the_last_entry_then_changing_and_saving_saves(Plug.Conn.t()) :: term()
  defp check_removing_the_last_entry_then_changing_and_saving_saves(conn) do
    delete_all_blog_data()
    [author] = create_sample_authors(1)

    [post] =
      create_sample_posts(1, %{
        author_id: author.id,
        comment: %{description: "My super comment"},
        tags: [%{name: "one"}, %{name: "two"}]
      })

    {:ok, view, _html} = live(conn, "/ash-embeds-posts/#{post.id}/edit")
    embeds = with_target(view, ".auix-embeds-many-container")

    # Removing the first entry keeps the second one, under the form's own name.
    render_click(embeds, "remove-entry", %{"entry_index" => 0})
    assert has_element?(view, "input[name='post[tags][0][name]'][value='two']")
    refute has_element?(view, "input[name='post[tags][1][name]']")

    render_click(embeds, "remove-entry", %{"entry_index" => 0})
    refute has_element?(view, "input[name='post[tags][0][name]']")

    # The field now renders one hidden input, which the form submits as "".
    assert has_element?(view, "input[type='hidden'][name='post[tags]']")
    assert view |> form("#auix-post-form") |> render_change() |> is_binary()
    assert has_element?(view, "input[type='hidden'][name='post[tags]']")

    view |> form("#auix-post-form") |> render_submit()

    assert Ash.get!(Post, post.id).tags == []
  end

  # Part of "embeds_many with :expanded renders the details open in show and edit".
  @spec check_an_embed_value_no_input_of_the_form_sends_leaves_the_fo(Plug.Conn.t()) :: term()
  defp check_an_embed_value_no_input_of_the_form_sends_leaves_the_fo(conn) do
    delete_all_blog_data()
    [author] = create_sample_authors(1)

    [post] =
      create_sample_posts(1, %{
        author_id: author.id,
        comment: %{description: "My super comment"},
        tags: [%{name: "one"}]
      })

    # Inside an embed, the keys the form library reads as its own are text, the form type follows
    # from the record, and the entries of a list come under their position. A save closes the
    # form, so each event gets a form of its own.
    for params <- [
          %{"comment" => nil},
          %{"comment" => ""},
          %{"tags" => nil},
          %{"_index" => %{"a" => 1}, "_union_type" => [%{}], "_persistent_id" => %{"a" => 1}},
          %{"id" => %{"a" => 1}},
          %{"comment" => %{"_form_type" => "destroy"}},
          %{"comment" => %{"_form_type" => "nope", "_index" => %{"a" => 1}}},
          %{"comment" => %{"_form_type" => %{"a" => 1}, "_persistent_id" => %{"a" => 1}}},
          %{"tags" => %{"0" => %{"_form_type" => "destroy", "name" => "n"}}},
          %{"tags" => %{"0" => %{"_persistent_id" => %{"a" => 1}, "name" => "n"}}},
          %{"tags" => %{"abc" => %{"name" => "n"}, "-1" => %{"name" => "m"}}}
        ],
        event <- ["validate", "save"] do
      {:ok, view, _html} = live(conn, "/ash-embeds-posts/#{post.id}/edit")
      form = with_target(view, "#auix-post-edit-modal [data-phx-component]")

      assert is_binary(render_click(form, event, %{"post" => params})),
             "#{event} #{inspect(params)}"

      # None of them removes an entry of the post.
      assert [_tag] = Ash.get!(Post, post.id).tags
    end
  end
end
