defmodule Aurora.UixWeb.Test.AshWhereLayoutTest do
  use Aurora.UixWeb.Test.UICase, :phoenix_case
  use Aurora.UixWeb.Test.WebCase, :aurora_uix_for_test

  alias Aurora.Uix.Guides.Blog.Author

  @shuffled_references [
    "test_order-11",
    "test_order-03",
    "test_order-20",
    "test_order-08",
    "test_order-14",
    "test_order-05",
    "test_order-19",
    "test_order-17",
    "test_order-02",
    "test_order-10",
    "test_order-16",
    "test_order-07",
    "test_order-12",
    "test_order-09",
    "test_order-18",
    "test_order-04",
    "test_order-13",
    "test_order-06",
    "test_order-01",
    "test_order-15"
  ]

  @test_names Enum.map(5..13, &"Author test_order-#{String.pad_leading("#{&1}", 2, "0")}")

  auix_resource_metadata(:author, ash_resource: Author, order_by: :email)

  # When you define a link in a test, add a line to test/support/app_web/routes.ex
  # See section `Including cases_live tests in the test server` in the README.md file.
  auix_create_ui do
    index_columns(:author, [:name, :email, :bio],
      order_by: :name,
      where: [
        {:email, :between, "author_test_order-05@test.com", "author_test_order-13@test.com"}
      ],
      or_where: [{:email, :eq, "author_test_order-01@test.com"}],
      select: [:id]
    )
  end

  test "index where and order_by select and sort the rows", %{conn: conn} do
    delete_all_blog_data()
    create_shuffled_authors(@shuffled_references)

    {:ok, view, _html} = live(conn, "/ash-where-layout-authors")

    assert column_texts(view, 2) == @test_names

    check_a_page_change_keeps_the_index_where_and_order(conn)
  end

  @spec create_shuffled_authors(list(binary())) :: :ok
  defp create_shuffled_authors(reference_ids) do
    Enum.each(reference_ids, fn reference_id ->
      create_sample_authors(1, %{
        name: "Author #{reference_id}",
        email: "author_#{reference_id}@test.com",
        bio: "Bio #{reference_id}"
      })
    end)
  end

  @spec column_texts(Phoenix.LiveViewTest.View.t(), pos_integer()) :: list(binary())
  defp column_texts(view, position) do
    view
    |> render()
    |> LazyHTML.from_document()
    |> LazyHTML.query("#auix-table-ash-where-layout-authors-index tr td:nth-of-type(#{position})")
    |> Enum.map(&(&1 |> LazyHTML.text() |> String.trim()))
  end

  # Part of "index where and order_by select and sort the rows".
  @spec check_a_page_change_keeps_the_index_where_and_order(Plug.Conn.t()) :: term()
  defp check_a_page_change_keeps_the_index_where_and_order(conn) do
    delete_all_blog_data()

    # 45 authors inside the where, 45 outside it, 40 rows per page.
    for group <- ["06", "90"], index <- 1..45 do
      number = String.pad_leading("#{index}", 3, "0")
      create_shuffled_authors(["test_order-#{group}-#{number}"])
    end

    last_inside = Enum.map(41..45, &"Author test_order-06-0#{&1}")

    {:ok, view, _html} = live(conn, "/ash-where-layout-authors")
    assert length(column_texts(view, 2)) == 40

    render_click(view, "pagination_to_page", %{"page" => "2"})
    assert column_texts(view, 2) == last_inside

    # The infinite scroll reads the next page with the same query.
    {:ok, scrolled, _html} = live(conn, "/ash-where-layout-authors")

    render_click(scrolled, "pagination_next", %{
      "pagination_disabled?" => true,
      "items_per_page" => 40
    })

    scrolled_names = column_texts(scrolled, 2)
    assert Enum.all?(scrolled_names, &String.starts_with?(&1, "Author test_order-06-"))
    assert Enum.take(scrolled_names, -5) == last_inside
  end
end
