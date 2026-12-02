# Reusable Components

Aurora UIX generates a routed LiveView for each resource: it lists, shows, creates and edits records
on pages of its own. The same views come as LiveComponents too, so you can put a product list, a
record form or a detail view on any page you write: a dashboard that shows the low-stock products
beside the open orders, a tab of an admin page, a form inside your own modal. A component brings its
filters, sort, pagination, selection and live updates with it. It never navigates: it tells the page
that hosts it what the user asked for, such as opening a record or finishing a save, and that page
decides what happens next. You can generate the components alone, or together with the routed
LiveView.

`auix_create_ui` generates three LiveComponents for each resource, and one LiveView:

| Module | Kind | Role |
|---|---|---|
| `.IndexComponent` | LiveComponent | The list: streams, filters, sort, pagination and selection |
| `.FormComponent` | LiveComponent | The create and edit form |
| `.ShowComponent` | LiveComponent | The read-only detail view |
| `.Index` | LiveView | Lists the records, owns the routes and opens the form and the show view in a modal |

This guide shows how to embed the components in a LiveView you write.

## Embedding a component

```elixir
defmodule MyAppWeb.DashboardLive do
  use MyAppWeb, :live_view

  on_mount Aurora.Uix.Live.ComponentHooks

  def render(assigns) do
    ~H"""
    <.live_component
      module={MyAppWeb.ProductViews.Product.IndexComponent}
      id="low-stock"
      where={[{:quantity_at_hand, :lt, 10}]}
    />
    """
  end

  def handle_info({Aurora.Uix, "low-stock", {:open, :show, id}}, socket) do
    {:noreply, assign(socket, :selected_id, id)}
  end

  def handle_info({Aurora.Uix, _component_id, _intent}, socket), do: {:noreply, socket}
end
```

<div align="center">
    <img src="./images/features/components_host-desktop.png" width="600" alt="A host page titled My own dashboard page with a product list component and a location list component side by side"/>
</div>

The page above embeds the index components of two resources side by side.

## Inputs

| Input | Applies to | Meaning |
|---|---|---|
| `id` | all | Required. DOM ids, stream names, form ids and event targets derive from it |
| `resource` | all | A resource of the LiveView that renders the component, an atom. Defaults to the resource the module was generated for; see [Naming and reusing generated modules](organizing_modules.md#naming-and-reusing-generated-modules) |
| `entity` | form, show | The record to render |
| `entity_id` | form, show | The id of the record; the component loads it within the `where` its index lists with (the index layout's, or else the resource's), and raises when it finds none. Use it instead of `entity` |
| `action` | form, show | `:new`, `:edit`, `:show` or `:show_edit` |
| `where`, `order_by` | index | The scope of the list |
| `page` | index | The page to display. Defaults to the first |
| `options` | index | A keyword list of index layout options for this instance |
| `parent` | index | `{key, value}`: the owner key and its value, for a list of children |
| `notify` | all | Who receives the outputs: a pid or `{module, id}`. Defaults to `self()` |
| actor assign | all | The assign named by `ash_actor_assign`, as in the generated LiveView |

`options` overrides the index layout options (pagination, filters, selection, sort) for one instance. An
option it leaves out takes the value the layout declares.

## Outputs

A component reports to its parent with a message `{Aurora.Uix, component_id, intent}`:

| Intent | Sent when |
|---|---|
| `{:saved, entity}` | The form saved a record |
| `{:closed}` | The form or the show view closed. A form also reports it, after `{:saved, entity}`, when the record it saved no longer matches the `where` its index lists with |
| `{:open, action, id}` | The user asked to open a record; `action` is `:show`, `:edit` or `:new`. The index reports only a record its list can reach, and the show view reports the record it shows |
| `{:page, page}` | The index moved to another page |
| `{:deleted, ids}` | The index deleted records. A refused row delete sends nothing and shows the flash "Item could not be deleted" |

A component never patches, navigates or reads the URL. The form sends these in every host. The show view
and the index component send them when you embed them. In the generated `.Index` LiveView, the back and
edit actions of the show view are events of that LiveView.

## Events

Every event of an embedded component carries `phx-target`, so it never reaches the host LiveView.
`@auix._myself` holds the target in the index component, the form and the show view. It is `nil` in the
generated `.Index` LiveView. There the list events, the back and edit actions of the show view, the record
navigator and the actions of a one-to-many list carry no target and reach the LiveView.
A custom action sends its event to the component with it:

```heex
<.auix_link phx-click="archive" phx-target={@auix._myself}>Archive</.auix_link>
```

`auix_link`, `auix_link_back` and `auix_back` pass `phx-target` through; without it they behave as before.

## Navigation

A component does not know how it is used. It reports what the user asked for, and its parent decides what
that means: render a form, assign a selected record, change the URL, or nothing.

The generated `.Index` LiveView is one such parent. It answers `{:saved, entity}` and `{:closed}` from its
form with a patch or a navigate under its routes, with the routing stack in `?routing_stack=`. Its list, the
back and edit actions of its show view, the record navigator and the actions of a one-to-many list are its
own events, and it navigates on them as before. Its URLs are the ones it always had.
`Aurora.Uix.Navigation` computes each path, and the LiveView applies it.

In the generated LiveView, `@auix.navigation` holds the `%Aurora.Uix.Navigation{}`: the base path, the
current path and the routing stack. `@auix.uri_path`, `@auix.uri_path_id`, `@auix.routing_stack` and
`@auix[:index_new_link]` remain readable there. They mirror `@auix.navigation`. Change navigation with
`auix_route_forward/2` and `auix_route_back/1`, not by assigning those keys.

## Live updates

A component takes data changes through its own `update/2`:

```elixir
send_update(MyAppWeb.ProductViews.Product.IndexComponent, id: "low-stock", auix_event: event)
```

`on_mount Aurora.Uix.Live.ComponentHooks` does this for a whole LiveView: it subscribes to the topics of the
resources its components display and forwards each `%Aurora.Uix.Event{}` to every component instance.
Without the hook the components work, and update only when the host calls `send_update/2` itself. The
generated `.Index` LiveView subscribes on its own and does not use the hook.

## Several instances on one page

Components of the same resource can share a page, each with its own `id`, scope and options. Selection,
filters, sort, pagination and the open record are per instance. A data change reaches every instance, and
each one re-reads with its own scope.

## Generating the components alone

```elixir
auix_create_ui generate: [:index_component, :form_component, :show_component] do
  index_columns :product, [:reference, :name]
end
```

`generate:` lists the modules to generate. It defaults to
`[:index_live, :index_component, :form_component, :show_component]`.

To name a generated module, or to use it from another views module or in a LiveView you write, see
[Naming and reusing generated modules](organizing_modules.md#naming-and-reusing-generated-modules).

## One-to-many lists

A one-to-many field renders an `IndexComponent` scoped to the parent record. In the generated LiveView it
looks and acts as before: its new, show and edit actions navigate to the child resource's routes. The list
has no filters, selection, sort and paging.

The list takes its columns from the index layout of the resource the field shows. When two resources
describe the schema of the children, `resource:` on the field says which one; see
[Two resources on one schema](organizing_modules.md#two-resources-on-one-schema).

## Design decisions

1. **Compatibility.** The generated `.Index` LiveView keeps the full `IndexImpl` contract: its callbacks, the
   delivery of `send(self(), msg)` to `auix_handle_info/2`, and the `@auix` keys. A separate
   `IndexComponentImpl` behaviour covers the component.
2. **Presentation.** The form and the show view render without modal chrome. The generated `.Index` LiveView
   wraps them in a modal.
3. **Components report, parents decide.** A component never navigates. It tells its parent what the user
   asked for, and the parent decides. The generated `.Index` LiveView is one such parent: it turns the
   intents of its form into patches and navigations.
4. **One-to-many keeps its behaviour.** The child list is an embedded `IndexComponent` with the same
   columns, actions and `name` attributes. Editing children in place is opt-in and comes later.
5. **Live updates go through `update/2`.** The `on_mount` hook is wiring, not contract.
6. **The LiveView owns the URL.** No component reads or writes it, so any number of instances share a page.
