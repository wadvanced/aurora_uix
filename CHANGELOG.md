# Changelog for Aurora UIX

## [0.1.8]

**Maintenance release**

Upgrading from 0.1.7 needs no code changes, unless a link opens a record that an index's `where`
leaves out, a custom action sends the delete event of a default action the layout removed, your own
controls send filter events for a field the index does not offer as a filter, a form submits a
field its layout does not offer for editing, a select, a many-to-many or a one-to-many list must show records the
`where` of their own resource leaves out, a custom input writes an association the form layout
does not place, a stored `:color` value is not a colour, a test reads the flash of a nested
validation error, code reads `uri_path` while a form opened at `/new` is shown, a link passes
`related_key` and `parent_id` to a route
whose views module does not register the parent resource, a custom action sends the old
one-to-many child `"delete"` event, a selector or a test of your own names the remove button of an
`embeds_many` entry by `auix-remove-button-<index>`, a `renderer:` the layouts share writes the form inputs of an
association, an embed or a list, or the application uses a dependency the package no longer
brings.

**Check the controls of your own under a form's name before upgrading.** A save drops every
submitted key that is not a field the form layout offers for editing. A control of your own named
under the form, such as a second submit button `name="announcement[send_now]"`, an extra hidden
input, a confirmation checkbox or the inputs a custom renderer adds, no longer reaches
`save_entity/2` or your changeset: the record saves without it and the page shows no error. The
save logs a warning that names the keys it drops at the top level of the form. Name the control with a leading `_`
(`announcement[_send_now]`) and read that key; see "A save writes only what the form offers" in
What's New in 0.1.8.

### Security

Advisory [GHSA-527q-522x-79x4](https://github.com/wadvanced/aurora_uix/security/advisories/GHSA-527q-522x-79x4).
Every release from 0.1.0 through 0.1.7, and 0.2.0, with their release candidates, has every flaw
below; 0.1.8 and 0.2.1 each fix all of them.

- **Code evaluated from the client**: the Index LiveView (and, in 0.1.0, the Show LiveView) passed the
  `get_function` and `delete_function` strings of a one-to-many child `"delete"` event to
  `Code.eval_string/1`, so any client could run code on the server. The child delete resolves its
  context and CRUD functions from the server's configuration, and deletes a child only when the
  list shows it: the form layout holds the list, the child belongs to the parent being edited, and
  it matches the list's `where`. The library evaluates nothing from the client.
- **Hidden fields read through the index filter**: the filter applied any field and any operator
  the client sent, including `ilike` with its own pattern, so a user could read fields the index
  does not show. The filter applies only the index's `filterable?` fields and the conditions each
  one lists; anything else the client sends is ignored.
- **Removed delete actions still deleted**: removing `:default_row_delete` or
  `:default_selected_delete_all` from an index, or `:default_row_delete` from a one-to-many field,
  only hid the button, and a client could still send the event. The event is refused.
- **Records outside a `where` opened and deleted by id**: a record that the `where` of a resource
  or an `index_columns` layout leaves out opened by URL and deleted from its row or through the
  selection. Show, edit and show-edit return to the index with "Item not found", as for any id the
  get function does not return, and the delete does nothing. The record is read by the get function
  with the `where` added, so a list function or action that filters more does not stop it from
  opening. A custom `get_function` receives the `where` in its options. An open edit form closes
  when an update moves its record out.
- **Records outside a `where` listed as options**: the options of a many-to-one select, the
  candidates of a many-to-many and the rows of a one-to-many list were read without the `where` of
  the related resource, so a form showed the label and id of records that resource's own views
  refuse to open. They are read with that `where` added to the field's own `query_opts`. A select
  or a many-to-many still lists the records the field already holds, so a form keeps the value it
  opened with. The `where` bounds what is listed, not what is saved: refusing a submitted id stays
  with the host's changeset or action.
- **Unbounded routing-stack decompression**: the routing-stack query parameter was decompressed
  without a limit; it is bounded at 64 KiB, and a malformed value yields an empty stack.
- **A record outside a `where` saved through the URL**: `related_key` and `parent_id` in the URL of
  an edit, show or show-edit route replaced any field of the record read, its primary key included,
  so saving the form updated another record. They apply only to a new record, only as the key a
  one-to-many field of another resource keeps on it, and only for a parent the parent resource
  returns within its `where`, read by the key the association keeps on it; a record that was read
  keeps its values. The parent resource, with its one-to-many field, must be registered in the
  module that serves the child's route: otherwise the keys are ignored, and the log says so.
- **Fields the form does not offer saved**: a save wrote every key the client sent, including
  fields the form layout leaves out or marks read-only, disabled or omitted, fields of embeds and
  one-to-one forms, and the stored value of an upload field. A save keeps only the fields the form
  offers for editing, plus the form's own keys that start with `_`, and applies the same rule
  inside embeds and one-to-one forms with their own layouts; an upload field's value comes only
  from its `consume`, and a new child's one-to-many parent key comes from the server. A control of
  your own named under the form is dropped too, with no error on the page: the save logs a warning that names the keys it drops at the top level of the form, and a name that starts with `_` keeps it. A renderer of your own
  writes a field in its own shape when it is declared for the form, with `edit_renderer:`, with
  `renderer:` on the field in the form layout, or in the form layout's `renderers:` table. A `renderer:` the layouts share does so for a field of one
  input only: an association, an embed and a list the default renderer only shows keep the default
  rules, since such a renderer may leave the form to the default one. The renderers of the
  library's catalog, such as `:badge` or `:toggle_switch`, take the single value their input
  submits.
- **Withheld files downloaded**: the download event served the file of any upload field of the open
  record, even when `downloadable?` hid its button, the layout left the field out, or the handler
  hid it with `:fields_to_reject`. It serves only a field the layout renders, the handler does not
  hide and `downloadable?` allows.

### Fixed

- **Malformed client input**: a malformed or out-of-range page number, page size, filter value,
  filter condition, section tab, upload or download field, upload reference, toggle-all field,
  record-navigator entry, record id, routing-stack entry or route path is ignored instead of
  stopping the LiveView, and so is an event value that is not a map, or a map where a form field
  takes a single value. A routing stack keeps only local paths that LiveView can decode, query
  and fragment included, and the stack goes before a fragment. A patch to a path another view serves, or no route serves, navigates instead; a
  record URL with a trailing `/` moves to the next record by a valid path, and a save with nothing
  to go back to returns to the index. An event a view or component does not handle, or one whose
  parameters do not match, changes nothing; before, the form and the show view raised. A value
  that does not fit its column, from a filter or a configured `where`, matches no record and logs a
  warning that names the value and its field when the backend names it; on the Ecto backend this
  covers a number beyond the column's range and text with a NUL byte or a character the database's encoding lacks, and a `nil` or unfit id
  reads as no record. Filter text with a NUL or invalid UTF-8 is ignored. The infinite-scroll page
  size comes from the layout, never from the client, and a toggle-all is not started again while
  one runs. An open show whose record an update moves out of the `where` closes with "Item not found", and one whose record is deleted closes with "Item deleted successfully". Toggle-all lists candidates only for a many-to-many or multiple select of the
  form. A form that submits nothing under its own name saves with empty params. An embed submitted
  with no value is left as it is, an `embeds_one` or one-to-one form validated without its primary
  key takes it from the record, as a save does, and one that offers nothing for editing writes
  nothing to a record without it. A list where an input takes one value is ignored, and so are,
  inside an embed or a one-to-one form, a form-library key that is not text, and a form type; entries of a list
  that do not come under their position leave the list as it is. While a form validates, an association or an embed its layout does not place is dropped, and a toggle-all for a field the form does not toggle changes
  nothing. A date with a signed year or the year 0000 is not applied by a filter nor taken by a date input of the default renderer, and a number with more than three hundred digits in a row is not applied by a filter nor taken by a form; a filter also leaves out a year that is not four digits, and a stored date-time outside the years 0000 to 9999 shows as its text instead of stopping the page; a text condition on a column PostgreSQL cannot match as text, such as a native enum or binary data, matches no record on the Ecto backend; and after a read that finds nothing, selecting
  the page or changing page reads nothing more. A path with an empty segment or with an id that
  reads as `show` or `edit` resolves to its index, and any path LiveView would refuse goes to the
  index instead of raising. In a show view, the events of an embeds-many entry list change
  nothing. A changeset message with a `%{...}` that names none of its options is shown as it is.
- **Ash index pages**: on Ash, changing page, the infinite scroll, the record navigator across a
  page, "select page" and "select all" read the resource without the index's `where`, filter and
  order, so page 2 listed records the `where` leaves out and a selection took records the filter
  did not list. A page change keeps the index's query options, as on Ecto.
- **Nested validation errors**: on the Ecto backend, a save refused for an error in an embed, a
  one-to-one child or an embeds-many entry, or for two errors on one field, stopped the LiveView.
  The form stays open and the flash lists each error with its path, such as `emails.email`.
- **`:color` and `:url` renderers**: the `:color` renderer wrote the stored value into an inline
  style, so a stored text could add its own CSS to the page, and the `:url` renderer raised on a
  stored value with a scheme a link refuses, such as `javascript:`, which stopped the show view
  for every user. A value that is not a colour is shown without a style, and a value with such a
  scheme is shown as text.
- **Ash embedded entries with a primary key**: on an Ash form, an entry submitted after another
  one was removed took the id, and the attributes the form does not show, of the removed one,
  because the entries were paired with the stored ones by position. They are paired by their
  primary key, and an entry added in the same edit is a new one.
- **Two `embeds_many` fields in one form**: a form whose record held an entry in each of two
  `embeds_many` fields did not open, because the remove buttons of both lists shared their ids.
  The id now carries the field: `auix-remove-button-<form field id>-<index>`, for example
  `auix-remove-button-product_contacts-0`. A host selector on `auix-remove-button-<index>` must
  follow.
- **Row and child links**: the show, edit and child links of the index and of a one-to-many list
  escape the record id and the parent key, so an id holding `#`, `?`, `/` or `&` opens its own
  record.
- **Adding an embeds-many entry before changing it**: submitting the add-entry form of an
  embeds-many field before changing any of its inputs stopped the LiveView; the form stays open.
- **Removing embeds-many entries**: once its last entry was removed, an embeds-many field stopped
  the LiveView on the next change or save, so the removal was never saved. The form submits the
  emptied field and the save removes the entries. On an Ash form, removing an entry renamed the
  form after the field and emptied the entries left, so they were lost on save; the form keeps its
  name and the entry removed is the one that goes.
- **A new form opened by its URL**: a form opened at `/new` directly, with no page to go back to,
  stayed open after a save. The save returns to the index, and closing the form patches to the
  index instead of mounting it again. The view's `uri_path` no longer ends in `/new` while that
  form is open, so the index behind it keeps its links and its DOM ids. A new record whose form lists its children opened a path no
  route serves, or stopped the LiveView when the link's stack held nothing to go back to, after
  the record was created; it opens its own edit path.
- **Clear filters**: a text column returns to its default `contains` condition instead of `equals`.
- **Refused row delete**: a row delete the backend refuses, such as one an Ash policy forbids, keeps
  the row and shows "Item could not be deleted" instead of stopping the LiveView.
- **One-to-many list keys**: the list matches its children by the association's own keys instead of
  the parent's primary key, which differ when the association does not use the primary key.

### Changed

- **Package dependencies**: `ash_postgres`, `bandit`, `esbuild`, `phoenix_live_dashboard`,
  `telemetry_metrics` and `telemetry_poller` serve only the library's own demo and test app, and are
  no longer required by the package; `ecto_sql` and `postgrex` come through `aurora_ctx`. The
  package starts no application of its own and ships no demo assets.

## [0.1.7] - 2026-10-12

**Card View Sorting & Safer Dynamic Ids**

This release adds a sort control to the mobile card view and a `sort_disabled?` index option, fixes
invalid CSS id selectors for ids starting with a digit (e.g. UUIDv7), stops accepting the
never-working `:or_where` and `:select` index options, and updates Ash and AshPostgres.

### Fixed

- **Invalid CSS id selectors on ids starting with a digit**: the delete row actions (index and one-to-many) hid the row with an invalid `#<id>` selector when the id started with a digit (e.g. UUIDv7), throwing in the browser console. All dynamic id selectors (row actions, modals, flash, form targets) now go through the new `uix_id_selector/2` helper, which builds an attribute selector valid for any id. The index delete action derives it from the `:row_id` layout option.

### Added

- **Sort control in the mobile card view**
  - The card view, which has no column headers, gets a select of "Default order" (the backend
    order, no user sort) and the sortable fields, with a switch button beside it that reverses
    the direction, on both backends. The switch is disabled while the default order is shown.
    It is the new `:default_sort` header action, hidden from the `md` breakpoint up, and has
    the same height as the other header buttons. New class `auix-index-sort-action`.
  - The select emits `"index-sort"` with `"sort"` set to the field key (or `""` to clear the
    sort); the switch emits the new `"index-sort-direction"` event.
  - Sortable column headers cycle through three states: a click sorts ascending, a second click
    descending and a third returns to the backend order.
  - New index layout option `sort_disabled?: true` turns user sorting off: no sortable column
    headers, no card sort control, and the `"index-sort"` event is ignored. `order_by` still
    applies.

### Changed

- **`:or_where` and `:select` are no longer accepted as index layout options**
  - Neither was documented, and neither ever reached the list query on either backend. An OR
    condition goes inside `:where`: a `dynamic/2` expression on Ecto resources, a custom read
    action on Ash resources.

- **Updated Dependencies**
  - ash: 3.33.11 -> 3.34.6
  - ash_postgres: 2.13.1 -> 2.14.5

## [0.1.6] - 2026-10-02

**Sortable Columns, Named Renderers & Live Updates**

This release adds click-to-sort index headers, predefined and per-HTML-type field renderers, live
updates across sessions through Phoenix PubSub, an unsaved-changes guard on the form modal, and a
`contains` filter. Multi-value enums (atom or `Ecto.Enum` arrays with a fixed option set) are now
multi-selects on both backends, scalar arrays without an option set render as a read-only list, and
Ash enum modules and `NewType`-wrapped `one_of` constraints are detected as selects. It also fixes
several Ash and filter-bar defects and documents bulk actions on selected rows.

Requires:
- Elixir `1.17+`
- Phoenix `1.8+`
- Phoenix LiveView `1.2+`
- Ecto `3.14+`

### Fixes

- **A layout `where` was lost as soon as the filter bar was submitted**
  - A layout `where` now stays in force when the filter bar is submitted, on both backends, and
    submitted filters survive closing a modal.

- **The filter bar's "in list" condition was ignored on Ecto resources**
  - The comma-separated values typed into the filter bar now filter Ecto resources too. On Ecto,
    an unsupported condition now raises `ArgumentError` instead of matching every row.

- **Ash rejected the direction-first `order_by`**
  - `order_by: [desc: :published_at]` now works on Ash, including the `*_nulls_first` and
    `*_nulls_last` directions, as does a single-tuple `where`.

- **Ash one-to-many tables rendered no rows**
  - A one-to-many table over an Ash resource now lists its rows.

- **Ash silently collapsed `:like` and `:ilike` where-clauses into `:eq`**
  - A `:like` or `:ilike` condition on an Ash resource now matches by pattern instead of returning
    only exact matches.
  - Both operators need AshPostgres: on another Ash data layer the filter raises.

- **Ash aggregates of kind `:first`, `:list` and `:custom` had no type, and `sum`/`max`/`min` were always `:float`**
  - Every Ash aggregate kind now gets a type, so the field renders and can be placed in
    `index_columns`. `sum`, `max` and `min` take the type of the aggregated attribute, and a
    `:list` aggregate renders read-only, like any other scalar array.
  - A `custom` aggregate that declares its type by short name (`custom :joined, :rel, :string`) no
    longer raises `ArgumentError`, and an aggregate over an Ash enum attribute takes the type the
    enum stores.

- **Aggregate, calculation and association columns rendered an empty cell in the index**
  - The index now loads the aggregates, calculations and associations its columns show, as show
    and form already did.

- **The multi-select toggle-all checkbox stayed clickable on a disabled or read-only field**
  - The toggle-all checkbox now follows its field's disabled and read-only state.

- **Every `--auix-opacity-*` variable was undeclared, so nothing dimmed**
  - The modal close button renders at 20% opacity (40% on hover) instead of fully opaque, and
    loading and disabled states dim again.

- **Multi-word checkbox-group and selected-list labels broke mid-word**
  - An option label and a read-only selected-list item now stay on one line; a long label scrolls
    horizontally instead of breaking the row.

- **Title and subtitle layout options are plain strings**
  - A binary `edit_title`, `edit_subtitle`, `new_title`, `new_subtitle`, `page_title` or
    `page_subtitle` is used as written, like any other string option, instead of being evaluated
    as a template.
  - The index renders no blank subtitle line when `page_subtitle` is not set.
  - The default form subtitles quote the resource name
    (`"Creates a new 'Product' record in your database"`) instead of wrapping it in `<strong>`,
    and the `edit_subtitle` default is now translated through Gettext.

- **Multi-value atom and enum attributes not detected as multiple selects**
  - An Ash `{:array, :atom}` with an `items: [one_of: ...]` constraint and an Ecto
    `{:array, Ecto.Enum}` now render as multi-value selects.
  - Multi-value selects are excluded from filtering.
  - An index cell shows the selected option labels joined, instead of raising.

### Added

- **Live updates across sessions through Phoenix PubSub**
  - With `config :aurora_uix, pubsub_server: MyApp.PubSub`, a save or delete made in one session
    updates every open index over the same data, on Ash and Ecto alike. An open show follows the
    change, and an open form keeps what the user typed and shows a notice.
  - Host code publishes its own changes and refreshes an index through the new
    `Aurora.Uix.Events` module.

- **Sortable index column headers**
  - Click a column header to sort the index by it; click again to reverse. The sort replaces the
    layout `order_by` on both backends. Unorderable columns (associations, embeds, arrays, maps,
    uploads) are skipped; opt any other out with `sortable?: false`. New class `auix-items-table-header-sort`.

- **Unsaved-changes guard on the form modal**
  - Closing the new/edit form modal (the × button, `Esc`, a click outside it) with unsaved changes
    now opens a confirmation dialog ("Keep editing" / "Discard changes") instead of discarding
    them. A form without changes closes as before, and the show modal is unchanged. Ash and Ecto
    resources behave the same.
  - Opt out per resource with the new `edit_layout` option
    `unsaved_changes_guard_disabled?: true`.
  - `modal/1` gains a `hide_on_cancel?` attribute (default `true`). A host override of `modal/1`
    must honour it, otherwise the modal hides before the dialog appears.
  - New theme classes `auix-discard-confirm`, `auix-discard-confirm-message` and
    `auix-discard-confirm-actions`: re-run `mix auix.gen.stylesheet` after upgrading.

- **`contains` filter condition for text fields**
  - The index filter bar offers a new condition, `contains (~)`, on text fields: a
    case-insensitive substring search on both backends.
  - Backslash, `%` and `_` in the typed value match literally, and a blank value applies no filter.

- **Separate font-size variables for group titles and index empty states**
  - `--auix-font-size-group-title` and `--auix-font-size-empty-state` now size group headings and
    the index empty-state message, which `--auix-font-size-title` used to size together with the
    page title. Both default to `1.125rem`, so default rendering is unchanged, and an override of
    `--auix-font-size-title` no longer changes them.

- **Multi-value selects render as a checkbox group**
  - A form renders one checkbox per option instead of a `<select multiple>`, and a show renders
    the selected options as a read-only list with a `No options to show` empty state. Index cells
    are unchanged.
  - The `:default_toggle_all` action, a tri-state checkbox beside the label, selects or clears
    every option. Label, header and footer actions are registered under the new `:multi_select`
    action group, so hosts add, replace or remove them from the layout DSL field options.
  - **Host contract:** the group submits a blank value so that unchecking the last box clears the
    field. The host must reject that blank — see `Blog.Post.reject_blank_labels/2` (Ash, which
    also needs `constraints: [nil_items?: true]` on the attribute) and `Inventory.Product` (Ecto)
    for the two reference implementations.

- **Read-only rendering for scalar arrays**
  - A scalar array attribute with no option set (no `one_of`, no enum) renders as a read-only list
    on both backends, and an index cell shows its values joined.

- **Ash enum modules and `NewType`-wrapped constraints detected as selects**
  - An attribute typed by a `use Ash.Type.Enum` module renders as a select.
  - A `NewType` over `Ash.Type.Atom` or over an `Ash.Type.Enum` module renders as a select with
    the subtype's options, instead of a text input.

- **New action-label layout options and arity-0 name/title functions**
  - `:new_action_label` (`:index`), `:save_action_label` (`:form`), and `:edit_action_label` /
    `:back_action_label` (`:show`) set the labels of the corresponding action buttons.
  - A resource's `:name` and `:title` (set via `auix_resource_metadata/3`) can be a captured
    0-arity function returning a binary. It is called wherever the name or title appears in a
    default title, subtitle or action label.

- **Predefined field renderers**
  - A field renderer slot (`renderer`, `index_renderer`, `edit_renderer`, `show_renderer`)
    accepts an atom naming a ready-made widget: `:toggle_switch`, `:color`, `:badge`,
    `:progress_bar`, `:url` and `:rating`.
  - Hosts add their own atoms, or replace a built-in, through a registrar module configured with
    `config :aurora_uix, :renderers, MyApp.Renderers` (see `Aurora.Uix.RendererRegistrar`).
  - The widgets bring new theme classes: re-run `mix auix.gen.stylesheet` after upgrading.

- **Renderers by HTML type**
  - A `renderers:` map from `html_type` to renderer (`%{checkbox: :toggle_switch}`) sets the
    renderer of every field of that HTML type. It is accepted by the application config
    (`config :aurora_uix, :html_type_renderers, %{...}`), `use Aurora.Uix`,
    `auix_resource_metadata`, `auix_create_ui`, and the `index_columns`, `edit_layout` and
    `show_layout` macros, and applies to Ash and Ecto resources alike.
  - Precedence, highest first: the field's own renderer slot, the layout macro,
    `auix_create_ui`, `auix_resource_metadata`, `use Aurora.Uix`, the application config, the
    default rendering.
  - Association, embed, upload and hidden fields keep their own rendering.
  - New named defaults `:default_checkbox`, `:default_date`, `:default_datetime_local`,
    `:default_number`, `:default_select`, `:default_text`, `:default_textarea` and
    `:default_time` restore the default rendering of one HTML type over a lower level's entry.

### Changed

- **A save or delete updates every open index over the same schema** (behaviour change)
  - With `pubsub_server` configured, every connected index over that schema re-reads its current
    page; before, only the session that made the change refreshed. Without the key nothing
    changes.

- **`:in` conditions take a list of values only**
  - A comma-separated string is no longer split: `{:status, :in, "a,b"}` now yields an invalid
    query on Ash and raises `ArgumentError` on Ecto. Write `{:status, :in, ["a", "b"]}`.

- **`Aurora.Uix.Gettext` renamed to `Aurora.Uix.GettextResolver`**
  - The old name shadowed the `Gettext` library module. Host apps that `use Aurora.Uix.Gettext`
    must update to the new name.
  - The helper the macro injects is now the private `gettext_backend/0`, no longer the public
    `backend/0`.

- **Group containers are now flat by default** (visual change)
  - A group no longer paints a card inside the card of its container:
    `--auix-color-group-container-bg` and `--auix-color-group-container-border` now default to
    `transparent`. Spacing is unchanged.
  - To keep the previous look, restore the two variables in your own stylesheet:
    ```css
    :root {
      --auix-color-group-container-bg: var(--auix-color-bg-light);
      --auix-color-group-container-border: var(--auix-color-border-primary);
    }
    ```

- **`Templates.Basic.Helpers.many_to_many_candidate_ids/2` renamed to `select_candidate_ids/2`**
  - It now serves any multi-value select, not only a many-to-many membership. Its behaviour is
    unchanged.

- **Ash 3.33 requires an explicit string-length counting mode**
  - Host applications on Ash 3.33+ must set
    `config :ash, default_string_length_count: :codepoints`, which Ash demands at compile time for
    resources with string constraints.

- **Updated Dependencies**
  - ash: 3.30.1 -> 3.33.11
  - ash_phoenix: 2.3.24 -> 2.3.25
  - ash_postgres: 2.11.0 -> 2.13.1
  - aurora_ctx: 0.1.10 -> 0.1.11
  - bandit: 1.12.4 -> 1.12.5
  - dialyxir: 1.4.7 -> 1.4.8
  - ex_doc: 0.40.3 -> 0.40.4
  - lazy_html: 0.1.12 -> 0.1.13
  - phoenix: 1.8.9 -> 1.8.15
  - phoenix_live_dashboard: 0.8.7 -> 0.9.1
  - phoenix_live_reload: 1.6.2 -> 1.7.0
  - phoenix_live_view: 1.2.8 -> 1.2.12
  - postgrex: 0.22.3 -> 0.22.4
  - telemetry_metrics: 1.1.0 -> 1.2.0

### Documentation

- **What's New guide**
  - `guides/whats_new/0.1.6.md`, right after Getting Started, walks through the headline
    changes of the release with copy-pasteable examples and an upgrade checklist. Each release
    adds its own file and `mix.exs` points to the current one, so earlier pages are preserved;
    the CHANGELOG stays the complete history.

- **Bulk actions on selected rows**
  - `guides/customization/custom_actions.md` gains a worked recipe for a host's own action over
    the rows selected in the index: the control in the selected-actions strip, the
    `add_selected_action` option, and the handler clause that reads the selection, writes the
    records and refreshes the index.

## [0.1.5] - 2026-07-28

**Runtime Component Overrides & Guide Reorganization**

Aurora UIX has grown significantly across recent releases, and this version takes the opportunity to realign the documentation with the current feature set. 
A dedicated **Customization & Extension** section has been introduced, consolidating related guides into a single, navigable reference area.

This release also delivers a runtime mechanism for overriding individual UI components without requiring to fork the library.

Requires:
- Elixir `1.17+`
- Phoenix `1.8+`
- Phoenix LiveView `1.1+`
- Ecto `3.13+`

### Added

- **`has_one` association support** [#311](https://github.com/wadvanced/aurora_uix/pull/311)
  - Both parsers now normalize `has_one` to the `:one_to_one_association` field type, reusing the
    existing one-to-one machinery instead of adding a new atom. Ecto's `has_one` and Ash's `has_one`
    previously fell through to no matching clause and raised `FunctionClauseError`.
  - New `Aurora.Uix.Templates.Basic.Renderers.OneToOne` renders the association as an inline nested
    form: `:form` uses `inputs_for` so the child submits in the same POST as the parent (the library
    stays transport-only — the host's `cast_assoc`/`manage_relationship` still owns persistence);
    `:show` renders the child's fields read-only, or an empty-state message when the association is
    unloaded/nil.
  - Guide schemas added for both backends: `Product has_one ProductBarcode` (Ecto) and
    `Author has_one AuthorProfile` (Ash).

- **`many_to_many` association support**
  - Both parsers now parse `many_to_many` as `:many_to_many_association` on the Ash and Ecto
    backends, and the layout layer routes the new type through the existing association consumers
    (preloads, layout defaults).
  - `:form` renders the related records as checkboxes for toggling membership, with bulk actions
    (a tri-state toggle-all/none control, replacing an earlier separate check-all/uncheck-all pair)
    and an action-group label.
  - `:show` renders only the current membership as a plain read-only list, with an empty state when
    no related records are attached.
  - Guide schemas added for both backends to exercise many-to-many membership end-to-end.

- **Per-layout custom field renderers**
  - `Aurora.Uix.Field` gains three per-layout renderer options — `index_renderer`, `edit_renderer`,
    and `show_renderer` — alongside the existing generic `renderer`.
  - The form (edit) and show layouts use `edit_renderer`/`show_renderer` when set and otherwise fall
    back to `renderer`, preserving existing behavior. Index columns, which previously had no custom
    renderer, honor `index_renderer` with no fallback to `renderer`.
  - Configurable via `field/2` options or index column keyword lists, e.g.
    `index_columns :product, [name: [index_renderer: &upcase_name/1]]`.

- **Ash calculations and aggregates support in `FieldsParser`**
  - `FieldsParser` now discovers and includes Ash calculations and aggregates alongside
    attributes when building the field map for a resource, so computed and aggregated
    fields are automatically available in generated UIs without manual configuration on
    ash backend.
  - `field_type/2` clauses added for all `Ash.Resource.Aggregate` kinds:
    `count` -> `:integer`, `exists` -> `:boolean`, `sum / max / min / avg` -> `:float`.

- **Runtime component override mechanism**
  - `Aurora.Uix.ComponentsResolver` and `Aurora.Uix.ComponentsResolverHelper` — macro-based system enabling per-function component overrides resolved at call time
  - Each component module (`CoreComponents`, `Components`, `FilteringComponents`, `RoutingComponents`) registers with a unique `Application` env key
  - Hosts configure overrides via `config :aurora_uix, :core_components, MyApp.MyCoreComponents` (and analogous keys for the other component groups)
  - Partial overrides: missing functions fall back to Aurora UIX defaults automatically via `function_exported?/3` — override modules only need to define what they want to replace
  - See `guides/customization/overriding_components.md`

- **New guides supporting existing documentation**
  - `guides/customization/custom_actions.md` — UI action operations guide (extracted from `layouts.md`)
  - `guides/customization/theming.md` — registered theme module creation guide (extracted from `advanced_usage.md`)

- **Central customization hub** — `guides/customization/customization.md` with an at-a-glance decision table linking all seven customization mechanisms

- **Copyable inputs**
  - The `<.input>` component (text and textarea variants) now accepts a `copyable` attribute. When `true`, a copy-to-clipboard button is rendered next to the field via the `AuixCopyToClipboard` JS hook.
  - Requires a valid, non-empty `id` (or a `field`); a `Logger.warning` is emitted at render time when missing, suppressible via `config :aurora_uix, :copyable_show_warnings?, false`.
  - Custom `renderer:` functions must render through Aurora UIX core components (or `use Aurora.Uix.CoreComponentsImporter`) so the hook and markup are available.
  - Copy confirmation surfaces as a toast notification.

### Changed

- **Guide reorganization moved styling content into a dedicated section**
  - `guides/core/styling.md` -> `guides/customization/styling.md`
  - `guides/advanced/writing_a_style_bridge.md` -> `guides/customization/writing_a_style_bridge.md`
  - Updated all cross-references across guides, README, CONTRIBUTING, `mix.exs` extras configuration, and docstrings

- **Updated `mix.exs` extras grouping** — added a new `"Customization & Extension"` section group; renamed the former `Core` group to `"Core Concepts"`; expanded the `Introduction` group to include `guides/overview/` entries

- **Simplified `CoreComponentsImporter`** — removed the deprecated `core_components_module` option, now superseded by the new runtime component resolver

- **Updated Dependencies**
  - ash: 3.27.8 -> 3.30.1
  - ash_phoenix: 2.3.23 -> 2.3.24
  - ash_postgres: 2.9.1 -> 2.11.0
  - bandit: 1.12.0 -> 1.12.4
  - image: 0.68.0 -> 0.72.0
  - lazy_html: 0.1.11 -> 0.1.12
  - phoenix: 1.8.7 -> 1.8.9
  - phoenix_live_view: 1.1.31 -> 1.2.8
  - postgrex: 0.22.2 -> 0.22.3
  - wallaby: 0.30.12 -> 0.31.0
  
### Fixes

- **Many-to-one select on Ecto integer foreign keys** — `field_placeholder/2` crashed (`FunctionClauseError`) when a `belongs_to` pointed at an integer (`:id`) primary key,
    because only UUID/`:binary_id` foreign keys had a clause. Added a fallback so default Phoenix schemas (integer ids) render the picker.
- **Many-to-one select on Ash resources** — building dropdown options raised `Protocol.Enumerable not implemented for Aurora.Ctx.Pagination`. `get_select_options/1` 
    now normalises the paginated Ash result (and the plain Ecto list) to a list of entries before mapping.
- **Update of index list upon creating/adding records** - After a record is created or updated, the index of records was not properly updated. Added missing tests to ensure no regressions.

### Documentation

- `guides/tutorial/build_your_first_app.md` — new **Tutorial** section: a zero-background, end-to-end walkthrough (install toolchain -> Phoenix app -> Ecto *or* Ash data layer -> Aurora UIX -> running CRUD app), linked prominently from the README and Getting Started.
- `guides/customization/overriding_components.md` — full reference with per-override-key function tables and configuration examples
- `guides/customization/customization.md` — hub page linking all customization mechanisms
- `guides/customization/custom_actions.md` — comprehensive guide on adding, replacing, inserting, and removing UI action buttons
- `guides/customization/theming.md` — guide for authoring custom registered themes
- Updated internal references across all existing core and advanced guides to point to the new customization paths

- **Ash generated fields (calculations/aggregates) auto-loaded in generated layouts**
  - Fields tagged as generated (`field.data == %{generated: true}`, i.e. Ash calculations/aggregates) referenced in
    index/form/show layouts are now automatically added to the resource's Ash `load` list, alongside association preloads.
    Resources no longer need `prepare build(load: :summary)` (or similar) on their read action purely to display a
    calculation/aggregate that is only referenced through a layout.
  - `auix_preloads/0` now returns a mixed list per resource (bare atoms for generated fields, `{name, nested}` tuples
    for associations), e.g. `%{post: [:summary, comment: [], author: [...]]}`.
  - `Aurora.Uix.Templates.Basic.Helpers.extract_association_preload/1` updated to tolerate bare-atom preload entries.
  - **Limitation**: only argument-less calculations/aggregates are auto-loaded (`[:summary]`). Calculations that take
    arguments still require an explicit `prepare build(load: [summary: %{arg: ...}])` on the resource's read action —
    this feature composes with (does not replace) that mechanism.

## [0.1.4] - 2026-06-07

**Ash Framework improved support** - Changes in this release comes from the experience of adopting aurora_uix on real applications

Requires:
- Elixir `1.17+`
- Phoenix `1.8+`
- Phoenix LiveView `1.1+`
- Ecto `3.13+`

### Added

- **File-upload support via `data.upload` field config** [#251](https://github.com/wadvanced/aurora_uix/issues/251)
  - A resource field can now carry a LiveView upload by setting `data: %{upload: %{allow: [...], consume: &fun/1}}`.
  - The library registers uploads via `allow_upload/3`, renders `live_file_input` with entry progress and cancel buttons, and invokes the `:consume` callback on save.
  - Purely additive — fields without `data.upload` are unaffected.
  - **Download support**: add a `:download` producer callback (arity 1–3) to show a Download button on show and edit views. The callback receives the stored field value and returns `{:ok, %{name: filename, content: binary}}`, `:no_download`, or `{:error, reason}`. An optional `:downloadable?` gate callback (same arities) controls whether the button renders at all.
  - See `guides/core/resource_metadata.md` for the `data.upload` configuration reference.

- **Actor threading for policy-protected Ash resources** [#253](https://github.com/wadvanced/aurora_uix/issues/253)
  - `auix_resource_metadata` accepts `ash_actor_assign: :current_user` (or any other socket-assigns key). The named actor is forwarded as `actor:` to every generated Ash call: `Ash.read/2`, `Ash.get/3`, `Ash.create/3`, `Ash.update/3`, `Ash.destroy/2`, `Ash.load/3`, and `AshPhoenix.Form.for_update/3`.
  - Backward-compatible: omitting `ash_actor_assign` keeps the previous behaviour. A `nil` actor (assign missing or unset) is also a no-op — no `actor:` is added.
  - `authorize?:` is **never** set explicitly; the host domain's `authorize` config (`:by_default` / `:when_requested` / `:always`) continues to decide whether policies run.
  - Forbidden reads on policy-protected resources now render an empty index (instead of crashing) — `Ash.Error.Forbidden` is translated to an empty list for `list/2`, `list_function_paginated/2`, and `to_page/4`. Writes still propagate the error so the form handler can flash it.
  - Adds a new `socket_opts/2` callback to the `Aurora.Uix.Integration.Crud` behaviour; the Ash backend resolves the actor from `socket.assigns`, the Ctx backend ignores it. `Connector` stays neutral — the new `actor_assign` field lives on the Ash `CrudSpec`.
  - See `guides/core/ash_integration.md#authorization--policies`.

- **Styling guide and customization scaffold** — new [Styling](./guides/core/styling.md) guide; `mix auix.gen.stylesheet --custom` seeds an opt-in `auix-custom.css` stub for token-level overrides (add `--force` to refresh an existing stub).

- **Non-Tailwind baseline stylesheet (opt-in)** — `mix auix.gen.stylesheet --baseline` scaffolds `assets/css/auix-baseline.css`, a tag-selector reset (`html`, `body`, `a`) for hosts without a CSS preflight. Host-owned once created; refresh with `--baseline --force`. Tailwind hosts skip the flag and the file. See [Hosts without Tailwind](./guides/core/styling.md#hosts-without-tailwind).

- **New `mix auix.gen.tailwind_classes` task** — scans Aurora UIX source files for Heroicon class names and writes a minimal JS safelist to `priv/static/classes.js`. Host Tailwind configs can reference this file with `@source "../deps/aurora_uix/priv/static/classes.js"` instead of scanning the entire dependency tree.

- **New introspection functions on UI modules**
  - `auix_layout_trees/0` — returns the layout trees as defined (excluding auto-generated defaults).
  - `auix_configurations/0` — returns the full configuration map from which all UI is generated; useful for debugging and tooling.

- **Complete Gettext backend with automatic POT generation**
  - `Aurora.Uix.GettextBackend` now implements all three `Gettext.Backend` callbacks:
    `handle_missing_translation/5`, `handle_missing_plural_translation/7`, and
    `handle_missing_bindings/2`.
  - Missing singular and plural translations are appended as stubs to the matching `.pot`
    file when `gettext_pot_path` is configured, keeping translation templates in sync with
    the UI without manual editing.
  - New `gettext_show_warnings?` config key (default `false`) opts in to `Logger.warning`
    emission for missing translations during development. Configure in `config/dev.exs`.
  - New `gettext_domain` config key (compile-time) isolates Aurora UIX strings in their own
    Gettext domain, preventing `mix gettext.merge` from intermixing them with host strings.
  - See the new [Internationalization guide](./guides/core/internationalization.md).

### Changed

- **Stylesheet split for host-theme inheritance** [#259](https://github.com/wadvanced/aurora_uix/issues/259)
  - `mix auix.gen.stylesheet` now writes three files instead of one:
    - `auix-variables.css` — all `:root` / `--auix-*` custom-property declarations (sizes, colors, shadows, palette variants).
    - `auix-rules.css` — all `.auix-*` component rules that consume those variables.
    - `auix-stylesheet.css` — back-compat shim that re-imports the two files above. Existing hosts importing only this file continue to work unchanged.
  - On first run the task also copies `assets/css/auix-bridge-daisyui.css` into the host project — a small CSS file that maps daisyUI v5 tokens (`--color-primary`, `--color-base-100`, `--radius-field`, …) onto `--auix-*` variables so Aurora UIX components follow the host theme automatically. The file is treated as user-editable and is not overwritten on subsequent runs; pass `--force` to refresh it from the library version.
  - Hosts using Tailwind v4 + daisyUI import the files in this order in `app.css`:
    ```css
    @import "auix-variables.css";
    @import "auix-bridge-daisyui.css";
    :root { /* optional per-host overrides */ }
    @import "auix-rules.css";
    ```
  - Added `guides/advanced/writing_a_style_bridge.md` — a guide for authoring a custom bridge for any design system other than daisyUI.
  - `ThemeHelper` gained two new public functions: `generate_variables_stylesheet/0` and `generate_rules_stylesheet/0`.

- **Updated Dependencies**
  - `ash`: `3.16.0` -> `3.27.8`
  - `ash_phoenix`: `2.3.19` -> `2.3.23` 
  - `ash_postgres`: `2.6.31` -> `2.9.1`
  - `bandit`: `1.10.2` -> `1.12.0`
  - `credo`: `1.7.16` -> `1.7.19`
  - `doctor`: `0.22.0` -> `0.23.0`
  - `ecto_sql`: `3.13.4` -> `3.14.0`
  - `ex_doc`: `0.40.1` -> `0.40.3`
  - `image`: `0.63.0` -> `0.68.0`
  - `phoenix`: `1.8.3` -> `1.8.7`
  - `phoenix_live_view`: `1.1.22` -> `1.1.31`
  - `postgrex`: `0.22.0` -> `0.22.2`


### Fixes

- **`auix_resource/1` returned a map instead of a struct** — calling `auix_resource(:name)` on a metadata module previously returned a single-key map wrapping the resource. It now returns the `Aurora.Uix.Resource` struct directly.

### CSS class changes

- **`.auix-button` no longer carries structural rules** (`display`, `border-*`, `padding`, `font-*`).
  Structure has moved to `.auix-button-default`, which is now auto-applied by the `<.button>`
  component. Hosts that selected `.auix-button` to override padding or borders should switch
  their selector to `.auix-button-default`.
- **`.auix-button-default` is now a public/semi-public class.** Hosts that previously applied
  `.auix-button` directly (without going through `<.button>`) will now receive only the color
  rules. Add `.auix-button-default` explicitly to restore the structural styles.
- **`.auix-index-all-action-button` lost its structural declarations** (previously duplicated
  from `.auix-button`). Visible behaviour is identical when the button is rendered through
  `<.button>` as intended, because `.auix-button-default` is auto-applied.


## [0.1.3] - 2026-02-15

**Ash Framework Integration & Improvements** - This release adds full support for Ash Framework as a backend alternative to Phoenix Contexts, along with custom action support and various improvements.

Requires:
- Elixir `1.17+`
- Phoenix `1.8+`
- Phoenix LiveView `1.1+`
- Ecto `3.13+`


### Added

- **Ash Framework Integration** [#208](https://github.com/wadvanced/aurora_uix/pull/208)
  - Full support for Ash Framework as a backend alternative to Phoenix Contexts
  - Automatic field parsing, pagination, and embeds support
  - Support for custom Ash actions (read, create, update, destroy)
  - See `guides/core/ash_integration.md` for details

- **Custom Action Support** [#214](https://github.com/wadvanced/aurora_uix/pull/214)
  - Support for custom backend actions via resource metadata options
  - Custom Ash actions: `:ash_read_action`, `:ash_create_action`, `:ash_update_action`, etc.
  - Custom Context functions: `:ctx_list_function`, `:ctx_create_function`, etc.
  - See resource metadata guide for configuration options

- **Integration Architecture**
  - New connector behaviour for backend abstraction
  - Unified CRUD and field parser interfaces
  - Automatic backend type detection (`:ctx` or `:ash`)


### Changed

- **Refactored Integration Layer**
  - Improved separation of concerns between parsers and CRUD operations
  - Enhanced support for custom functions in Context-based backends
  
- **Enhanced Parser Module**
  - Extended to support both Context and Ash backends
  - Improved error handling and validation

- **Unified Handler Callback Pattern**
  - All handler implementations now follow a consistent `auix_*` callback pattern
  - Added `auix_mount/3`, `auix_handle_params/3`, `auix_handle_event/3`, `auix_handle_info/2`, `auix_handle_async/3` to IndexImpl
  - Added `auix_update/2` to FormImpl and ShowComponentImpl
  - All callbacks properly marked as `@callback` and `defoverridable`
  - Phoenix callbacks remain overridable for advanced use cases
  - See `guides/core/liveview.md` for comprehensive callback documentation
  
- **Updated Dependencies**
  - `ash`: `3.12.0` -> `3.16.0`
  - `ash_postgres`: `2.6.27` -> `2.6.31`
  - `bandit`: `1.10.1` -> `1.10.2`
  - `credo`: `1.7.15` -> `1.7.16`
  - `ex_doc`: `0.39.3` -> `0.40.1`
  - `lazy_html`: `0.1.8` -> `0.1.10`
  - `phoenix_live_view`: `1.1.19` -> `1.1.22`


### Fixed

- Record navigator incorrectly rendered in new entry forms [#213](https://github.com/wadvanced/aurora_uix/pull/223)
- Failure to detect `embeds_one` or `embeds_many` in some cases
- Error resolving default function in `:ctx` type backends
- Missing HTML type assignment for certain field types


### Documentation

- Added comprehensive Ash Framework integration guide (`guides/core/ash_integration.md`)
- Updated resource metadata guide with backend-specific examples
- Updated LiveView integration guide with unified callback pattern documentation (`guides/core/liveview.md`)
  - Callback reference tables for IndexImpl, FormImpl, and ShowComponentImpl
  - Distinction between Aurora UIX callbacks and Phoenix callbacks
  - Examples and guidance for customization
- Corrected QueryBuilder documentation in layouts guide (`guides/core/layouts.md`)


### Build

- Excluded guide modules from Hex package distribution
- Updated test environment for Ash resources
- Added Ash dependencies for development and testing


## [0.1.2] - 2026-01-14

**Record Navigation** - Now users can navigate back and forth while editing or viewing records.

Requires:
- Elixir `1.17+`
- Phoenix `1.7+`
- Phoenix LiveView `1.0+`
- Ecto `3.2+`


### Added

- Record navigation feature for show and edit views that added
  navigation controls to move among records without returning to index
- Option to disable record navigation when needed


### Changed

- Updated dependencies to latest versions


### Fixed

- Navigation issues by implementing fallback URI handling
- Section switching when in show record mode


## [0.1.1] - 2025-01-07

**Show Component Refactor** - In this release, the show live view is no longer generated. Instead, a show component 
(LiveComponent) is now used within the Index LiveView. This is a preparatory step towards implementing record 
navigation in show and edit modals.

Requires:
- Elixir `1.17+`
- Phoenix `1.7+`
- Phoenix LiveView `1.0+`
- Ecto `3.2+`


### Changed

- **Routing architecture**: Show and show_edit actions now route to `.Index` module instead of `.Show` module
  - `GET /path/:id/show` -> `.Index` module with `:show` action (was `GET /path/:id` to `.Show` module)
  - `GET /path/:id/show-edit` -> `.Index` module with `:show_edit` action (was `GET /path/:id/show/edit` to `.Show` module with `:edit` action)
- **Show implementation**: Replaced show LiveView module with ShowComponent (LiveComponent)
- **Handler behavior**: Show handler now uses `ShowComponentImpl` instead of `ShowImpl`


### Added

- `Aurora.Uix.Templates.Basic.Handlers.ShowComponentImpl` - New handler behavior for show LiveComponent
- `ShowComponent` generator for creating show LiveComponents
- Documentation updates reflecting new routing architecture


### Removed

- `ShowGenerator` - No longer generates standalone show LiveView modules
- `Aurora.Uix.Templates.Basic.Handlers.ShowImpl` - Replaced by `ShowComponentImpl`


### Breaking Changes

**If you are using Aurora UIX 0.1.0, review these potential breaking changes:**

1. **Manual Route Definitions**
   
   If you manually defined routes instead of using `auix_live_resources`, update them:
   
   ```elixir
   # OLD (0.1.0) - will break
   live "/:id", MyApp.Product.Show, :show
   live "/:id/show/edit", MyApp.Product.Show, :edit
   
   # NEW (0.1.1) - correct
   live "/:id/show", MyApp.Product.Index, :show
   live "/:id/show-edit", MyApp.Product.Index, :show_edit
   ```
   
   **Note**: If you used `auix_live_resources`, no changes needed - it generates correct routes automatically.

2. **Custom Show Handler Hooks**
   
   If you implemented a custom show handler using the old behavior:
   
   ```elixir
   # OLD (0.1.0) - will break
   defmodule MyApp.ProductShowHandler do
     use Aurora.Uix.Templates.Basic.Handlers.ShowImpl
     # ...custom implementation
   end
   ```
   
   Update to the new behavior:
   
   ```elixir
   # NEW (0.1.1) - correct
   defmodule MyApp.ProductShowHandler do
     use Aurora.Uix.Templates.Basic.Handlers.ShowComponentImpl
     # ...custom implementation
   end
   ```
   
   **Migration steps**:
   - Change `ShowImpl` to `ShowComponentImpl`
   - Update `@impl Phoenix.LiveView` to `@impl Phoenix.LiveComponent` where applicable
   - Replace `mount/3` with `update/2` if you override lifecycle callbacks
   - Handler hooks specified in layout DSL via `show_handler_module` option will continue to work

**Most users will not be affected** as these scenarios only apply if you:
- Manually defined routes (instead of using `auix_live_resources`)
- Created custom show handler implementations



## [0.1.0] - 2024-12-11

**Initial Release** - Aurora UIX 0.1.0 is the first stable release, providing a complete low-code CRUD UI generation framework for Elixir's Phoenix LiveView.

Requires:
- Elixir `1.17+`
- Phoenix `1.7+`
- Phoenix LiveView `1.0+`
- Ecto `3.2+`

### Added

#### Core Features
- **Resource Metadata System** (`auix_resource_metadata/3`)
  - Declarative resource and field configuration
  - Field-level customization: labels, placeholders, validation rules
  - Association support: `belongs_to`, `has_many`, `embeds_one`, `embeds_many`
  - Field attributes: type, precision, scale, required, readonly, hidden, disabled
  - Per-field HTML type overrides and custom rendering options

- **Layout System**
  - Layout macros: `edit_layout/3`, `show_layout/3`, `index_columns/3`
  - Layout containers: `inline/2`, `stacked/2`, `group/3`, `sections/3`, `section/3`
  - Support for complex, nested layouts
  - Flexible field organization and UI composition

- **Compile-Time Code Generation**
  - `use Aurora.Uix` macro for automatic LiveView module generation
  - Generates index, show, and edit views
  - Template generation from layout definitions
  - Zero-runtime-overhead through compile-time processing

- **View Features**
  - **Index Views**: Pagination, sorting, filtering, selection, bulk actions
  - **Show Views**: Display with read-only fields, navigation
  - **Edit Views**: Form handling, validation, error display, real-time updates

- **Association Handling**
  - One-to-many inline tables with edit/delete/add actions
  - Embeds-many collections with dynamic entry management
  - Many-to-one select fields with related data loading

- **Action System**
  - Customizable actions for index, show, form, and association layouts
  - Action groups: header, footer, row, selected, filters
  - Support for add, insert, replace, remove action operations
  - Extensible action component system

#### UI & Theming
- **Built-in Templates**
  - Basic template with Phoenix components
  - Responsive, mobile-first design
  - Light and dark theme variants

- **Core Components**
  - Form inputs with validation feedback
  - Tables with responsive behavior
  - Modals for confirmations
  - Buttons with various styles
  - Navigation components
  - Icon support via Heroicons

#### Developer Experience
- **Internationalization (i18n)**
  - Configurable Gettext backend
  - Automatic translation of UI strings
  - Support for multiple languages

- **Extensibility**
  - Custom template support via `Aurora.Uix.Template` behaviour
  - Customizable core components
  - Field renderer overrides
  - Layout container customization
  - Theme customization

- **Documentation**
  - Comprehensive guides: Overview, Getting Started, Core Concepts
  - Advanced usage documentation
  - Troubleshooting guide
  - Real-world examples

#### Infrastructure
- **Development Tools**
  - Stylesheet generator task (`mix auix.gen.stylesheet`)
  - Icon asset generator task (`mix auix.gen.icons`)
  - Development server with hot reload

- **Testing**
  - UICase test helper
  - WebCase test helper
  - Fixtures and test utilities

#### API Highlights
- **Metadata Module Functions**
  - `auix_resources/0` - Retrieve all configured resources
  - `auix_resource/1` - Get specific resource metadata
  - Metadata export for separation of concerns

- **Template API**
  - Template behavior with required callbacks
  - Module name generation helpers
  - Field omission support

- **Action API**
  - `Aurora.Uix.Action` - Action creation and management
  - `Aurora.Uix.Templates.Basic.Actions` - Action manipulation helpers
  - Helper functions: `add_auix_action`, `insert_auix_action`, `replace_auix_action`, `remove_auix_action`

### Known Limitations

- Templates currently support compile-time generation only (no dynamic template creation at runtime)
- Limited to Ecto-based schemas (other data sources require custom integration)
- CSS themes are basic and designed for light customization
- Some advanced Phoenix features (plugs, channels) require manual setup

### Fixed

- N/A (initial release)

### Security

- Form validations run both client-side and server-side
- CSRF protection via Phoenix's standard mechanisms
- No sensitive data logged or exposed in templates

---

## Future Roadmap

**Future releases may include:**
- Additional rendering components and theme options
- Simplified template creation with better hooks for customization
- Enhanced theme adoption and customization
- Query builder integration for advanced filtering
- Performance optimizations for large datasets
- GraphQL integration support
