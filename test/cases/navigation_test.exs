defmodule Aurora.Uix.Test.NavigationTest do
  use ExUnit.Case, async: true
  use Aurora.Uix.CoreComponentsImporter

  import Aurora.Uix.Templates.Basic.RoutingComponents
  import Phoenix.Component, only: [sigil_H: 2]
  import Phoenix.LiveViewTest

  alias Aurora.Uix.Navigation
  alias Aurora.Uix.Stack
  alias Aurora.Uix.Templates.Basic.Helpers

  @empty "eJyrVipLzClNLVayio6tBQAhgwS%2F"

  test "Navigation builds and resolves paths" do
    nav = Navigation.new(uri_path: "a/products")

    assert Navigation.path(nav, :index) == "/a/products"
    assert Navigation.path(nav, :new) == "/a/products/new"
    assert Navigation.path(nav, :show, 7) == "/a/products/7/show"
    assert Navigation.path(nav, :edit, 7) == "/a/products/7/edit"
    assert Navigation.path(nav, :show_edit, 7) == "/a/products/7/show-edit"

    # An id is one path segment, in the paths the links of the templates build too.
    assert Navigation.path(nav, :show, "x/y?z#w") == "/a/products/x%2Fy%3Fz%23w/show"
    assert Helpers.path_segment("x/y?z#w") == "x%2Fy%3Fz%23w"
    assert Helpers.path_segment(7) == "7"
    assert Helpers.query_value("x&y#z") == "x%26y%23z"

    # The router also serves a trailing `/`; the current path is kept without it.
    assert Navigation.put_current_path(nav, "/a/products/7/show/").current_path ==
             "/a/products/7/show"

    assert Navigation.put_current_path(nav, "/").current_path == "/"

    # So does it a path with empty segments, which LiveView refuses to navigate to.
    assert Navigation.put_current_path(nav, "http://localhost//a//products/7/show/").current_path ==
             "/a/products/7/show"

    for {path, live_action, expected} <- [
          {"/a/products", :index, "a/products"},
          {"/a/products/7/edit", :edit, "a/products"},
          {"/a/products/7/show", :show, "a/products"},
          {"/a/products/7/show-edit", :show_edit, "a/products"},
          {"/a/products/new", :new, "a/products"},
          # An id that reads as an action suffix is still the id.
          {"/a/products/show/show", :show, "a/products"},
          {"/a/products/edit/edit", :edit, "a/products"},
          {"/a/products/new/show-edit", :show_edit, "a/products"}
        ] do
      resolved =
        [current_path: path]
        |> Navigation.new()
        |> Navigation.resolve_uri_path(live_action)

      assert resolved.uri_path == expected
      assert resolved.uri_path_id == String.replace(expected, "/", "--")
    end

    based = Navigation.new(base_path: "/shop/products", current_path: "/elsewhere/9/edit")

    assert Navigation.resolve_uri_path(based, :edit).uri_path == "shop/products"
    assert Navigation.resolve_uri_path(based, :index).uri_path == "shop/products"
  end

  test "Navigation moves the routing stack" do
    stack =
      Stack.new([
        %{type: :patch, path: "/a/products"},
        %{type: :navigate, path: "/a/products/7/show"}
      ])

    assert Navigation.encode_stack(Stack.new()) == @empty

    assert stack
           |> Navigation.encode_stack()
           |> URI.decode_www_form()
           |> Navigation.decode_stack() == stack

    # A stack comes from the client: an entry whose path leaves the site is dropped.
    foreign =
      Stack.new([
        %{type: :patch, path: "/a/products"},
        %{type: :navigate, path: "//elsewhere.example/x"},
        %{type: :navigate, path: "/\\elsewhere.example/x"},
        %{type: :navigate, path: "https://elsewhere.example/x"}
      ])

    assert foreign
           |> Navigation.encode_stack()
           |> URI.decode_www_form()
           |> Navigation.decode_stack() == Stack.new([%{type: :patch, path: "/a/products"}])

    # Entries that are not objects with a text path and type are dropped too.
    for values <- [[1], ["x"], [[1]], [%{"path" => 1, "type" => "patch"}], [%{"type" => "patch"}]] do
      assert %{values: values}
             |> Jason.encode!()
             |> :zlib.compress()
             |> Base.encode64()
             |> Navigation.decode_stack() == Stack.new([])
    end

    assert Navigation.local_path?("/a/products/7/show")
    assert Navigation.local_path?("/a/products?page=2&name=caf%C3%A9")
    refute Navigation.local_path?("//elsewhere.example")
    refute Navigation.local_path?(nil)

    # A path LiveView cannot decode: an escape that is malformed or not UTF-8.
    refute Navigation.local_path?("/a/products?x=%FF")
    refute Navigation.local_path?("/a/%FF/show")
    # LiveView decodes what follows a `#` as the query, so it must decode; a fragment that does is
    # kept, after the routing stack.
    refute Navigation.local_path?("/a/products#x=%FF")
    assert Navigation.local_path?("/a/products/7/show#comments")

    assert {_nav, %{path: "/a/products/7/show?routing_stack=" <> rest}} =
             [current_path: "/a/products"]
             |> Navigation.new()
             |> Navigation.forward(to: "/a/products/7/show#comments")

    assert String.ends_with?(rest, "#comments")

    # With no current path and an empty stack, going back falls back to the index.
    assert {_nav, %{path: "/a/products?routing_stack=" <> _stack}} =
             [uri_path: "a/products", current_path: ""] |> Navigation.new() |> Navigation.back()

    assert_raise KeyError, fn -> Navigation.new(mode: :local) end

    assert_forward()
    assert_back()
    assert_back_to_edit()
    assert_puts()
    assert_missing_origin()
  end

  test "the Basic helpers store and start the navigation of a socket" do
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, auix: %{}}}

    auix =
      socket
      |> Helpers.assign_auix_current_path("/a/b?x=1")
      |> Helpers.assign_auix_uri_path()
      |> Helpers.assign_auix_routing_stack(%{})
      |> then(& &1.assigns.auix)

    assert auix.navigation ==
             Navigation.new(current_path: "/a/b", uri_path: "a/b", uri_path_id: "a--b")

    assert auix._current_path == "/a/b"
    assert auix.uri_path == "a/b"
    assert auix.uri_path_id == "a--b"
    assert auix.routing_stack == Stack.new()
    refute Map.has_key?(auix, :_last_route_path)

    Code.ensure_loaded!(Helpers)

    for {name, arity} <- [
          assign_auix_current_path: 2,
          assign_auix_uri_path: 1,
          assign_auix_index_new_link: 1,
          assign_auix_routing_stack: 2,
          assign_auix_routing_stack: 3,
          auix_route_forward: 2,
          auix_route_back: 1,
          assign_auix_navigation: 2,
          auix_route_back_from: 2,
          auix_route_back_to_edit: 2
        ] do
      assert function_exported?(Helpers, name, arity)
    end

    component_socket = %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, auix: %{uri_path: "a/b"}}
    }

    started = Stack.new([%{type: :patch, path: "/a/b"}])

    component_auix = Helpers.assign_auix_navigation(component_socket, nil).assigns.auix

    assert component_auix.navigation == Navigation.new(uri_path: "a/b")
    assert component_auix.routing_stack == Stack.new()
    refute Map.has_key?(component_auix, :_current_path)

    stacked_auix = Helpers.assign_auix_navigation(component_socket, started).assigns.auix

    assert stacked_auix.navigation.stack == started
    assert stacked_auix.routing_stack == started
  end

  test "routing links pass phx-target through" do
    forward = query(&targeted_link/1, "a[phx-click='auix_route_forward'][phx-target='#c']")
    link_back = query(&targeted_link_back/1, "a[phx-click='auix_route_back'][phx-target='#c']")
    back = query(&targeted_back/1, "a[phx-click='auix_route_back'][phx-target='#c']")
    plain = query(&plain_link/1, "a[phx-target]")

    assert Enum.count(forward) == 1
    assert Enum.count(link_back) == 1
    assert Enum.count(back) == 1
    assert Enum.empty?(plain)
  end

  @spec assert_forward() :: term()
  defp assert_forward do
    nav = Navigation.new(current_path: "/a/products", uri_path: "a/products")

    {nav2, route} = Navigation.forward(nav, patch: "/a/products/7/show")

    assert nav2.stack == Stack.new([%{type: :patch, path: "/a/products"}])
    assert nav2.last_route_path == "/a/products"

    assert route == %{
             type: :patch,
             path: "/a/products/7/show?routing_stack=" <> Navigation.encode_stack(nav2.stack)
           }

    {nav3, route3} = Navigation.forward(nav, to: "/a/products?page=2")

    assert nav3.stack == Stack.new([%{type: :navigate, path: "/a/products"}])

    assert route3 == %{
             type: :navigate,
             path: "/a/products?page=2&routing_stack=" <> Navigation.encode_stack(nav3.stack)
           }
  end

  @spec assert_back() :: term()
  defp assert_back do
    {nav2, route} =
      [
        current_path: "/a/products/7/show",
        stack: Stack.new([%{type: :patch, path: "/a/products"}])
      ]
      |> Navigation.new()
      |> Navigation.back()

    assert route == %{type: :patch, path: "/a/products?routing_stack=" <> @empty}
    assert nav2.stack == Stack.new()

    {_nav, fallback_route} =
      [current_path: "/a/products/7/edit"]
      |> Navigation.new()
      |> Navigation.back()

    assert fallback_route == %{type: :navigate, path: "/a/products?routing_stack=" <> @empty}

    {nav3, same_path_route} =
      [
        current_path: "/a/products/new",
        stack: Stack.new([%{type: :patch, path: "/a/products/new"}])
      ]
      |> Navigation.new()
      |> Navigation.back()

    assert same_path_route == %{type: :navigate, path: "/a/products?routing_stack=" <> @empty}
    assert nav3.stack == Stack.new()
  end

  @spec assert_back_to_edit() :: term()
  defp assert_back_to_edit do
    nav = Navigation.new(stack: Stack.new([%{type: :patch, path: "/a/products?page=2"}]))

    {nav2, route} = Navigation.back_to_edit(nav, 7)

    assert route == %{type: :navigate, path: "/a/products/7/edit?routing_stack=" <> @empty}
    assert nav2.stack == Stack.new()

    # A view that knows its own path goes to its record's edit path, whatever the stack holds. Its
    # own index is dropped from the stack; any other origin stays the way back.
    for {origin, kept} <- [{"/a/products?page=2", []}, {"/a/parents/1/edit", :origin}, {nil, []}] do
      stack = if origin, do: Stack.new([%{type: :navigate, path: origin}]), else: Stack.new()
      own = Navigation.new(uri_path: "a/products", stack: stack)
      expected = if kept == :origin, do: stack, else: Stack.new()

      assert {%{stack: ^expected},
              %{type: :navigate, path: "/a/products/7/edit?routing_stack=" <> _}} =
               Navigation.back_to_edit(own, 7)
    end
  end

  @spec assert_puts() :: term()
  defp assert_puts do
    assert Navigation.put_current_path(
             Navigation.new(),
             "http://localhost:4001/a/products/7/edit?x=1"
           ).current_path == "/a/products/7/edit"

    stack = Stack.new([%{type: :patch, path: "/a"}])

    assert Navigation.put_stack(Navigation.new(), stack).stack == stack
  end

  @spec assert_missing_origin() :: term()
  defp assert_missing_origin do
    assert_raise FunctionClauseError, fn -> Navigation.forward(Navigation.new(), patch: "/x") end

    # An empty stack, which a crafted URL can leave, goes back as `back/1` does.
    assert Navigation.back_to_edit(Navigation.new(), 7) == Navigation.back(Navigation.new())
  end

  @spec targeted_link(map()) :: Phoenix.LiveView.Rendered.t()
  defp targeted_link(assigns), do: ~H|<.auix_link patch="/x" phx-target="#c">x</.auix_link>|

  @spec targeted_link_back(map()) :: Phoenix.LiveView.Rendered.t()
  defp targeted_link_back(assigns),
    do: ~H|<.auix_link_back phx-target="#c">x</.auix_link_back>|

  @spec targeted_back(map()) :: Phoenix.LiveView.Rendered.t()
  defp targeted_back(assigns), do: ~H|<.auix_back phx-target="#c">x</.auix_back>|

  @spec plain_link(map()) :: Phoenix.LiveView.Rendered.t()
  defp plain_link(assigns), do: ~H|<.auix_link patch="/x">x</.auix_link>|

  @spec query(function(), binary()) :: LazyHTML.t()
  defp query(component, selector) do
    component
    |> render_component(%{})
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
  end
end
