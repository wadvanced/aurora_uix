<!-- enriched-spec:start v2 -->
## Enriched Spec

**Complexity:** normal

### Overview
An `embeds_many` field inside an `embeds_one`, inside an `embeds_many` entry, or inside a one-to-one form adds and removes its entries at its own path, and opens with any number of outer entries. Both backends, through the shared component; the Ash backend also pairs nested list entries by primary key.

### Section Map
| ID | Type | Scope | Depends on | Branch | PR title |
|---|---|---|---|---|---|
| DOC-1 | Documentation | CHANGELOG.md § [0.2.2] › Fixed · guides/core/resource_metadata.md § Embedded Resources | none | federico/744-doc-1-nested-embeds-many | docs: nested embeds-many entries (#744 · DOC-1) |
| SCH-1 | Schema | mirror fixture (both sides) · nested `inserts`, `phones`, `scans` | DOC-1 | federico/744-sch-1-nested-embeds-fixture | test: nested embeds in the mirror fixture (#744 · SCH-1) |
| PAR-1 | Parser | ash · nested entries paired by primary key in `change/5` | SCH-1 | federico/744-par-1-ash-nested-pairing | fix: pair nested Ash entries by primary key (#744 · PAR-1) |
| UI-1 | UI | embed path in `auix`; unique embeds-many ids per path | SCH-1 | federico/744-ui-1-nested-embeds-ids | fix: unique ids for nested embeds-many (#744 · UI-1) |
| UI-2 | UI | embeds-many add / remove / validate at the embed path | UI-1, PAR-1 | federico/744-ui-2-nested-embeds-add-remove | fix: add and remove nested embeds-many entries (#744 · UI-2) |

A section starts only when every dependency is **merged**. Independent
sections may run in parallel. Status is derived from GitHub, never recorded
here.

<!-- section:DOC-1:start -->
### DOC-1 — Documentation
Depends on: none

#### Documentation references
- `CHANGELOG.md § [0.2.2] › Fixed`
- `guides/core/resource_metadata.md § Embedded Resources`

#### Implementation details

##### CHANGELOG.md
1. § `## [0.2.2]` › `### Fixed` — append after the **Controls overflowing index cards** entry, verbatim:
   ```
   - **Nested embeds-many entries**: an embeds-many inside an embeds-one, inside an embeds-many entry or inside a one-to-one form adds and removes its entries in place, keeps the ids and values of the entries it leaves, and opens with any number of outer entries.
   ```

##### guides/core/resource_metadata.md
1. § Embedded Resources — replace
   ```
   resource) is rendered with a resource that describes the embedded schema. The library creates one
   for every embedded field, named `<parent>__<field>`:
   ```
   with
   ```
   resource) is rendered with a resource that describes the embedded schema. The library creates one
   for every embedded field of a resource the module declares, named `<parent>__<field>`:
   ```
   Reason: the library creates the resources one level deep only; an embed inside a created resource gets none.
2. § Embedded Resources — after the paragraph that ends `else the one the library creates.`, insert verbatim:
   ````
   The library creates no resource for an embed inside an embed whose resource it created. Declare
   that resource under the name `<parent>__<field>__<nested field>`, on the nested schema. The inline
   schema of an Ecto embed nested in another inline embed is a module inside the outer one's, such as
   `Post.Comment.Like`:

   ```elixir
   auix_resource_metadata :post__comment__likes, schema: Post.Comment.Like
   ```
   ````

##### Acceptance criteria
- [x] AC-1: the CHANGELOG entry sits under the current unreleased version and carries no
      issue-link suffix (mechanical — no red test; verified by
      `git diff origin/main...HEAD -- CHANGELOG.md | grep -E '^\+.*\[#[0-9]+\]'` returning nothing)
- [x] AC-2: no file outside the documentation set modified, apart from this issue's spec file
      (its AC ticks) (mechanical — no red test; verified by
      `git diff --name-only origin/main...HEAD` listing only `CHANGELOG.md`, `README.md`,
      `CONTRIBUTING.md`, `ROADMAP.md`, `guides/**/*.md` and `specs/issue-744-enriched-spec.md`)
- [x] AC-3: `guides/core/resource_metadata.md § Embedded Resources` reads as prescribed (mechanical — no red test;
      verified by `grep -n "of a resource the module declares, named" guides/core/resource_metadata.md` and
      `grep -n "auix_resource_metadata :post__comment__likes, schema: Post.Comment.Like" guides/core/resource_metadata.md`
      each returning one line)

##### Green checks
1. `mix consistency` clean (code-issue); `mix test` — full suite green
   (review-issue runs the suite)
<!-- section:DOC-1:end -->

<!-- section:SCH-1:start -->
### SCH-1 — Schema · mirror fixture · nested embeds
Depends on: DOC-1

#### Documentation references
- `guides/core/resource_metadata.md § Embedded Resources`
- `AGENTS.md § Testing` (mirror fixture, one seed serves both backends)

#### Implementation details

The mirror fixture is one set of tables read by both backends: every change below is made on the Ecto side (`test/support/mirror/ctx/`) and the Ash side (`test/support/mirror/ash/`) in this one section. The nested lists live in the existing `jsonb` columns `packaging` and `contacts`; only `scans` needs a column.

##### Schemas
1. `Aurora.Uix.Test.MirrorCtx.Product` at `test/support/mirror/ctx/product.ex` — modified
   - Inside `embeds_one :packaging, Packaging, primary_key: false, on_replace: :update do`, after `field(:notes, :string)`, add:
     ```elixir
     embeds_many :inserts, Insert, on_replace: :delete do
       field(:name, :string)
       field(:note, :string)
     end
     ```
     The module is `Aurora.Uix.Test.MirrorCtx.Product.Packaging.Insert`.
   - Inside `embeds_many :contacts, Contact, on_replace: :delete do`, after `field(:name, :string)`, add:
     ```elixir
     embeds_many :phones, Phone, on_replace: :delete do
       field(:number, :string)
       field(:kind, :string)
     end
     ```
     The module is `Aurora.Uix.Test.MirrorCtx.Product.Contact.Phone`.
   - `packaging_changeset/2` body becomes
     `packaging |> cast(attrs, [:material, :fragile, :notes]) |> cast_embed(:inserts, with: &insert_changeset/2)`.
   - `contact_changeset/2`: append `|> cast_embed(:phones, with: &phone_changeset/2)` after the `validate_format/4` line.
   - New public `insert_changeset/2` (`@doc` + `@spec (Ecto.Schema.t(), map()) :: Ecto.Changeset.t()`, in the style of `packaging_changeset/2`):
     `insert |> cast(attrs, [:name, :note]) |> validate_required([:name])`.
   - New public `phone_changeset/2`, same shape: `phone |> cast(attrs, [:number, :kind]) |> validate_required([:number])`.
2. `Aurora.Uix.Test.MirrorCtx.ProductBarcode` at `test/support/mirror/ctx/product_barcode.ex` — modified
   - After `field(:registered_at, :date)` add:
     ```elixir
     embeds_many :scans, Scan, on_replace: :delete do
       field(:location, :string)
       field(:note, :string)
     end
     ```
   - `@type t`: add `scans: [map()]`.
   - `changeset/2`: append `|> cast_embed(:scans, with: &scan_changeset/2)` after `unique_constraint(:product_id)`.
   - New public `scan_changeset/2` (`@doc` + `@spec`): `scan |> cast(attrs, [:location, :note]) |> validate_required([:location])`.
3. New Ash embedded resources (new files; searched `rg -n "PackagingInsert|ContactPhone|BarcodeScan" test lib` — no hit). Each copies the header of `test/support/mirror/ash/contact.ex` (`@moduledoc false`, `use Ash.Resource, data_layer: :embedded`) and has:
   | Module | File | Attributes |
   |---|---|---|
   | `Aurora.Uix.Test.MirrorAsh.PackagingInsert` | `test/support/mirror/ash/packaging_insert.ex` | `uuid_primary_key :id`; `attribute :name, :string, allow_nil?: false, public?: true`; `attribute :note, :string, public?: true` |
   | `Aurora.Uix.Test.MirrorAsh.ContactPhone` | `test/support/mirror/ash/contact_phone.ex` | `uuid_primary_key :id`; `attribute :number, :string, allow_nil?: false, public?: true`; `attribute :kind, :string, public?: true` |
   | `Aurora.Uix.Test.MirrorAsh.BarcodeScan` | `test/support/mirror/ash/barcode_scan.ex` | `uuid_primary_key :id`; `attribute :location, :string, allow_nil?: false, public?: true`; `attribute :note, :string, public?: true` |
4. `Aurora.Uix.Test.MirrorAsh.Packaging` (`test/support/mirror/ash/packaging.ex`): add `attribute :inserts, {:array, Aurora.Uix.Test.MirrorAsh.PackagingInsert}, public?: true` after `:notes`.
5. `Aurora.Uix.Test.MirrorAsh.Contact` (`test/support/mirror/ash/contact.ex`): add `attribute :phones, {:array, Aurora.Uix.Test.MirrorAsh.ContactPhone}, public?: true` after `:name`.
6. `Aurora.Uix.Test.MirrorAsh.ProductBarcode` (`test/support/mirror/ash/product_barcode.ex`): add `attribute :scans, {:array, Aurora.Uix.Test.MirrorAsh.BarcodeScan}, public?: true` after `:registered_at`; `default_accept [:code, :symbology, :registered_at, :product_id]` becomes `default_accept [:code, :symbology, :registered_at, :product_id, :scans]`. The product's `manage_relationship(:product_barcode, :product_barcode, type: :direct_control)` writes `scans` through this accept list.

##### Migration
1. New `priv/repo/migrations/20261203120000_add_scans_to_mirror_product_barcodes.exs` (hand-written; `MirrorAsh.ProductBarcode` has `migrate?(false)`, so no Ash snapshot):
   ```elixir
   defmodule Aurora.Uix.Repo.Migrations.AddScansToMirrorProductBarcodes do
     use Ecto.Migration

     def change do
       alter table(:product_barcodes, prefix: "mirror") do
         add(:scans, {:array, :map})
       end
     end
   end
   ```

##### Nested resource declarations
The library creates `:product__packaging` and `:product__contacts`, but not the resources of the embeds inside them (DOC-1). Every product form whose default embed layouts render `inserts` or `phones` needs them declared.
1. `test/support/mirror_web/mirror.ex` `mirror_resource/3`: when `name == :product`, the quote also emits, after the product's `auix_resource_metadata`, one declaration per nested resource, from a new private `nested_resources/1` (`@spec nested_resources(:ash | :ctx) :: [Macro.t()]`, literal names, no atom built at runtime):
   | Resource | `:ctx` declaration | `:ash` declaration |
   |---|---|---|
   | `:product__packaging__inserts` | `auix_resource_metadata(:product__packaging__inserts, schema: Aurora.Uix.Test.MirrorCtx.Product.Packaging.Insert)` | `auix_resource_metadata(:product__packaging__inserts, ash_resource: Aurora.Uix.Test.MirrorAsh.PackagingInsert)` |
   | `:product__contacts__phones` | `auix_resource_metadata(:product__contacts__phones, schema: Aurora.Uix.Test.MirrorCtx.Product.Contact.Phone)` | `auix_resource_metadata(:product__contacts__phones, ash_resource: Aurora.Uix.Test.MirrorAsh.ContactPhone)` |

   Any other `name` emits none. Update the `mirror_resource/3` `@doc` to say so.
2. `test/support/mirror_web/variants/context_functions.ex`: after `auix_resource_metadata(:product, …)` add the two `:ctx` declarations of the table above.
3. `:product_barcode__scans` needs no declaration: `:product_barcode` is a declared resource, so the library creates it.

##### Variant layouts that keep the existing embeds tests unchanged
The `embeds` and `embeds-expanded` tests target `.auix-embeds-many-container` and `div[name='auix-embeds_many-header_actions']` with `with_target/2` and `element/2`, which need one match. Their nested layouts leave the new lists out:
1. `test/support/mirror_web/variants/embeds.ex`, inside `auix_create_ui`, after the `edit_layout :product`:
   ```elixir
   edit_layout :product__packaging do
     stacked([:material, :fragile, :notes])
   end

   show_layout :product__packaging do
     stacked([:material, :fragile, :notes])
   end

   edit_layout :product__contacts do
     stacked([:email, :name])
   end

   show_layout :product__contacts do
     stacked([:email, :name])
   end
   ```
2. `test/support/mirror_web/variants/embeds_expanded.ex`, after its `edit_layout :product__contacts`: add
   ```elixir
   show_layout :product__contacts do
     inline([:email, :name])
   end
   ```
   Its `edit_layout :product__packaging` and `edit_layout :product__contacts` already leave `inserts` and `phones` out.

##### Fixtures
`test/support/mirror/seeds.ex` (both backends read the rows):
1. `create_sample_products_with_embeds/1` — unchanged. Its contacts hold no phones: until UI-2, removing a stored contact that holds phones raises (`UndefinedFunctionError` for `MirrorAsh.ContactPhone.fetch/2` on Ash, `Ecto.CastError` on Ecto), and the existing `embeds` scenarios remove stored contacts.
2. New public `create_sample_products_with_nested_embeds/1` (searched `rg -n "create_sample_products_with_nested_embeds" test lib` — no hit), placed after `create_sample_products_with_embeds/1`, with `@doc` (in the style of `create_sample_products_with_embeds/1`: "Creates sample products, each with a packaging holding two inserts and two contacts holding two phones each.", `## Parameters`, `## Returns`) and `@spec create_sample_products_with_nested_embeds(integer()) :: [Product.t()]`. Its body is the body of `create_sample_products_with_embeds/1` with these values:
   - `reference: "item_nested-#{index}"`, `name: "Item nested-#{index}"`;
   - `packaging: %{material: :box, fragile: true, notes: "note #{index}", inserts: [%{name: "Foam", note: "base"}, %{name: "Divider", note: "middle"}]}`;
   - `contacts: [%{email: "work#{index}@test.com", name: "Work", phones: [%{number: "555-01#{index}", kind: "desk"}, %{number: "555-02#{index}", kind: "mobile"}]}, %{email: "home#{index}@test.com", name: "Home", phones: [%{number: "555-03#{index}", kind: "desk"}, %{number: "555-04#{index}", kind: "mobile"}]}]`.
3. `create_sample_products_with_barcodes/1` — modified: `product_barcode` gains
   `scans: [%{location: "Dock", note: "inbound"}, %{location: "Shelf", note: "stored"}]`. Update its `@doc`.

##### Tests whose expectations change
1. `test/cases/generation_test.exs` `assert_resource_only_views/0`: the `SeparatedResources` `resources:` list becomes
   `[:product, :product__contacts, :product__contacts__phones, :product__packaging, :product__packaging__inserts, :product_transaction]`
   (`signature/1` sorts the keys).

##### Acceptance criteria
- [x] AC-1: table and columns exist exactly as prescribed (mechanical — no red test; verified by
      `MIX_ENV=test mix ecto.migrate` followed by
      `MIX_ENV=test mix run -e 'IO.inspect(Aurora.Uix.Repo.query!("SELECT data_type FROM information_schema.columns WHERE table_schema = $$mirror$$ AND table_name = $$product_barcodes$$ AND column_name = $$scans$$").rows)'`
      printing `[["ARRAY"]]`)
- [x] AC-2: `mix compile --warnings-as-errors` clean; `mix test` green. No Ash snapshot is owed: `MirrorAsh.ProductBarcode` has `migrate?(false)` (mechanical — no red test; verified by
      `git diff --name-only origin/main...HEAD` listing the migration and no `priv/resource_snapshots/` file)
- [x] AC-3: a product seeded by `create_sample_products_with_nested_embeds/1` reads its inserts and phones, with their ids, on both backends (mechanical — no red test; verified by
      `MIX_ENV=test mix run -e '[p] = Aurora.Uix.Test.Mirror.Seeds.create_sample_products_with_nested_embeds(1); a = Ash.get!(Aurora.Uix.Test.MirrorAsh.Product, p.id); IO.inspect({Enum.map(p.packaging.inserts, & &1.id) == Enum.map(a.packaging.inserts, & &1.id), Enum.map(hd(p.contacts).phones, & &1.number), Enum.map(hd(a.contacts).phones, & &1.number)}); Aurora.Uix.Test.Mirror.Seeds.delete_all_mirror_data()'`
      printing `{true, ["555-011", "555-021"], ["555-011", "555-021"]}`)

##### Green checks
1. `MIX_ENV=test mix ecto.migrate`; `mix consistency` clean (code-issue); `mix test` — full suite green
   (review-issue runs the suite)
<!-- section:SCH-1:end -->

<!-- section:PAR-1:start -->
### PAR-1 — Parser · ash · nested entries paired by primary key
Depends on: SCH-1

#### Documentation references
- `guides/core/resource_metadata.md § Embedded Resources`
- `guides/core/ash_integration.md` (embeds_many as a list of nested forms)

#### Implementation details

`AshPhoenix.Form.for_update/3` pairs the submitted entries of a nested list with the stored ones by position. `Aurora.Uix.Integration.Ash.Crud` `change/5` reorders a stored list by primary key first (`pair_entries_by_key/2`), but only for lists at the top of the record. A list inside a single nested record (an embed, a loaded has-one) or inside a list entry stays paired by position: after a remove and an add, the new entry takes the stored id of another one, and the save fails with `items must be unique on primary key`. The `ctx` backend needs no change: `Ecto.Changeset.cast_embed/3` and `cast_assoc/3` match nested entries by primary key at every level. `Ecto.Association.*` and `Ash.Resource.*` stay inside their integration folders.

##### Acceptance criteria
- [x] AC-1: Given a product whose one-to-one barcode holds the scans `Dock` / `inbound` and `Shelf` / `stored`, when the `one-to-one` edit form validates with `Shelf` (by its id) at position 0 and a new `Gate` with no id at position 1, then position 0 renders the hidden id and the note of `Shelf` and not the id of `Dock`, position 1 renders the id of neither stored scan, and the save stores `[Shelf (same id, note "stored"), Gate (new id)]`, on `:ash` and on `:ctx`
- [x] AC-2: Given the same form, when position 0 submits an id that names no stored scan, then the form validates and renders again, with no raise (error path: a submitted list that pairs with nothing keeps the position pairing)
- [x] AC-3: A nested value that is not a loaded record of an Ash resource (`nil`, a not-loaded marker, a date) is left as it is (mechanical — no red test; verified by the `ResourceInfo.resource?/1` guard of `pair_record/3` in the diff, and by the suite: products whose barcode is not loaded keep opening)

##### Test ports
- `Aurora.Uix.Integration.Ash.Crud.change/5` · in: `(%CrudSpec{action: %{name: action}}, entity, form_name, attrs, opts)` · out: `AshPhoenix.Form.t()` — existing (`lib/aurora_uix/integration/ash/crud.ex`, `change/5`), reached through the form's validate on the `one-to-one` route.

##### Red tests (write first; each must fail before implementation)
| AC | Placement | Setup | Test file | Test name | Assertion sketch |
|---|---|---|---|---|---|
| AC-1, AC-2 | amend `test/cases_live/association_scenarios_test.exs` "a one-to-one child is created and updated with its parent" | inside `each_backend/2`, after the existing `assert updated.code == "9781234567897"`: `%{id: barcode_id, scans: [s1, s2]} = updated`; `{:ok, view, _html} = live(conn, edit_path)` | test/cases_live/association_scenarios_test.exs | "a one-to-one child is created and updated with its parent" | `view \|> with_target("#auix-product-edit-modal [data-phx-component]:has(> #auix-product-form)") \|> render_change("validate", %{"product" => %{"product_barcode" => %{"id" => barcode_id, "scans" => %{"0" => %{"id" => s2.id, "location" => "Shelf"}, "1" => %{"location" => "Gate"}}}}})`; `assert has_element?(view, "input[name='product[product_barcode][scans][0][id]'][value='#{s2.id}']")`; `refute has_element?(view, "input[name='product[product_barcode][scans][0][id]'][value='#{s1.id}']")`; `assert has_element?(view, "input[name='product[product_barcode][scans][0][note]'][value='stored']")`; `for id <- [s1.id, s2.id], do: refute has_element?(view, "input[name='product[product_barcode][scans][1][id]'][value='#{id}']")`; `view \|> form("#auix-product-form") \|> render_submit()`; `assert [%{id: kept, location: "Shelf", note: "stored"}, %{id: added, location: "Gate"}] = Repo.get_by!(MirrorCtx.ProductBarcode, product_id: product.id).scans`; `assert kept == s2.id`; `assert added not in [s1.id, s2.id]`. AC-2: a fresh `live(conn, edit_path)`, the same `with_target/2` \|> `render_change/3` with `%{"product" => %{"product_barcode" => %{"id" => barcode_id, "scans" => %{"0" => %{"id" => Ecto.UUID.generate(), "location" => "Ghost"}}}}}`, `assert has_element?(view, "#auix-product-form")`. Red: on `:ash` the `refute` on position 0's id of `s1` fails with `Expected false or nil, got true` (position 0 renders `Dock`'s id and note, position 1 renders `Dock`'s id) |

Test setup:
1. `test/support/mirror_web/variants/one_to_one.ex`: `edit_layout :product_barcode` becomes `stacked([:code, :symbology, :registered_at, :product_id, :scans])`.
2. The barcode of `create_sample_products_with_barcodes/1` carries the scans `Dock` / `inbound` and `Shelf` / `stored` (SCH-1).
3. Both `validate` events of the row go to the form component through `with_target/2` and `render_change/3`, with the selector the test "the discard guard holds navigation until the change is discarded" in `test/cases_live/navigation_scenarios_test.exs` uses. `form/3` is not used for them: a `form/3` change deep-merges the page's hidden inputs into the params, and the hidden `product[product_barcode][scans][1][id]` holds `Shelf`'s id. The params carry `"id" => barcode_id` in place of the hidden `product[product_barcode][id]` the form renders.

##### Parser changes
1. `lib/aurora_uix/integration/ash/crud.ex` `pair_entries_by_key/2` (clause `defp pair_entries_by_key(%_{} = entity, attrs) when is_non_struct_map(attrs) do`): the reducer becomes
   `Enum.reduce(attrs, entity, fn {name, submitted}, acc -> acc |> pair_list(name, submitted) |> pair_record(name, submitted) end)`.
   The catch-all `defp pair_entries_by_key(entity, _attrs), do: entity` stays.
2. New `defp pair_list(entity, name, submitted)` (`@spec pair_list(struct(), term(), term()) :: struct()`): the current `with` body of the reducer, unchanged in its steps (`nested_list_key/2`, the resource and primary-key checks, `pair_entries/3`, `paired != [] or ResourceInfo.embedded?(resource)`). On success it puts
   `paired |> Enum.zip(submitted_entries(submitted)) |> Enum.map(fn {stored, entry} -> pair_entries_by_key(stored, entry) end)`
   under the key, instead of `paired`. `pair_entries/3` returns the stored entries in the order of the keyed submitted ones, so the zip pairs each stored entry with the entry that names it. Every other outcome returns `entity` unchanged.
3. New `defp pair_record(entity, name, submitted)` (`@spec pair_record(struct(), term(), term()) :: struct()`):
   ```elixir
   with true <- is_non_struct_map(submitted),
        {:ok, key} <- nested_record_key(entity, name),
        %resource{} = record <- Map.get(entity, key),
        true <- ResourceInfo.resource?(resource) do
     Map.put(entity, key, pair_entries_by_key(record, submitted))
   else
     _single -> entity
   end
   ```
4. New `defp nested_record_key(entity, name)` (`@spec nested_record_key(struct(), term()) :: {:ok, atom()} | :error`): `nested_list_key/2` with `is_list(Map.get(entity, &1))` replaced by `is_struct(Map.get(entity, &1))`. The name comes from the client and is compared as text with the record's keys.
5. The comment above `pair_entries_by_key/2` gains one sentence: `The pairing goes into the lists of a nested record and of each paired entry.`

##### Green tests
1. The red tests above pass, unmodified (code-issue runs these, targeted)
2. `mix test` — full suite green (review-issue runs this; code-issue runs
   only this section's test files)
3. `mix compile --warnings-as-errors` clean
<!-- section:PAR-1:end -->

<!-- section:UI-1:start -->
### UI-1 — UI · embed path and unique embeds-many ids
Depends on: SCH-1

#### Documentation references
- `guides/core/resource_metadata.md § Embeds (embeds_one, embeds_many)`
- `guides/core/resource_metadata.md § Embedded Resources`

#### Implementation details

Every `embeds_many` component builds its LiveComponent id, `details` name, portal, modal, form and hidden-input ids from `field.html_id`, which is one value per layout field. An `embeds_many` inside each entry of another `embeds_many` therefore renders the same component id once per outer entry, and LiveView raises on the duplicate. This section records in `auix` the path from the record to the nested form or entity (`:embed_path`), and suffixes the ids with it. UI-2 reads the same path to build its changes. Layout types: `:form` and `:show`; `:index` renders no embed and is left alone. Backend-agnostic: no backend struct is named.

##### Acceptance criteria
- [x] AC-1: Given a product with two contacts that each hold phones, visiting the `default` edit route opens the form, on `:ash` and on `:ctx`. Every phone renders under `product[contacts][<i>][phones][<j>][number]`, and the phones of contact `i` sit in `details[name$='--contacts-<i>']`
- [x] AC-2: Given the same product, the `default` show route opens, and each contact's phones render in `details[name$='--contacts-<i>']`
- [x] AC-3: Given the same product, the packaging inserts render in the edit form under `product[packaging][inserts][<j>][name]`, inside `details[name$='--packaging']`
- [x] AC-4: Given a product with no contacts, the `default` edit route opens and renders no `details[name$='--contacts-0']` (empty path)
- [x] AC-5: A top-level `embeds_many` keeps its ids unchanged: the suffix is empty for an empty path (mechanical — no red test; verified by the unchanged existing selectors `#auix-remove-button-product_contacts-0` in `association_scenarios_test.exs` and `details[name^='auix-details-auix-field-product-contacts-']` in `test/browser_cases/browser_scenarios_test.exs`, which the suite keeps passing)

##### Test ports
- Route `mirror_path(backend, "default", "products", "/<id>/edit")` and `"/<id>/show"` — existing (`test/support/app_web/routes.ex`, `RoutesHelper.register_mirror(Default, "default", [...])`); variant `test/support/mirror_web/variants/default.ex`, whose default layouts place `packaging`, `contacts` and, through SCH-1's declarations, `inserts` and `phones` · layout types `:form`, `:show` · observable: `has_element?/2` on the selectors in the ACs.

##### Red tests
| AC | Placement | Setup | Test file | Test name | Assertion sketch |
|---|---|---|---|---|---|
| AC-1, AC-2, AC-3, AC-4 | amend `test/cases_live/association_scenarios_test.exs` "an embeds-many lists its entries and opens expanded" | inside the existing `each_backend/2`, after the `embeds-expanded` loop: `[nested] = create_sample_products_with_nested_embeds(1)` (SCH-1); reuses its `bare` | test/cases_live/association_scenarios_test.exs | "an embeds-many lists its entries and opens expanded" | `{:ok, view, _html} = live(conn, mirror_path(backend, "default", "products", "/#{nested.id}/edit"))`; `for {contact, i} <- Enum.with_index(nested.contacts), {phone, j} <- Enum.with_index(contact.phones), do: assert has_element?(view, "details[name$='--contacts-#{i}'] input[name='product[contacts][#{i}][phones][#{j}][number]'][value='#{phone.number}']")`; `assert has_element?(view, "details[name$='--packaging'] input[name='product[packaging][inserts][0][name]'][value='Foam']")`; show: `{:ok, view, _html} = live(conn, mirror_path(backend, "default", "products", "/#{nested.id}/show"))`, `for {contact, i} <- Enum.with_index(nested.contacts), phone <- contact.phones, do: assert has_element?(view, "details[name$='--contacts-#{i}'] input[name='number'][value='#{phone.number}']")`; AC-4: `{:ok, view, _html} = live(conn, mirror_path(backend, "default", "products", "/#{bare.id}/edit"))`, `refute has_element?(view, "details[name$='--contacts-0']")` |

Before this section, the edit and show routes raise `Duplicate id found while testing LiveView` (`live/2` defaults to `on_error: :raise`).

##### Modules & components
1. `Aurora.Uix.Templates.Basic.Helpers` at `lib/aurora_uix/templates/basic/helpers.ex` — modified; two new public functions (searched `rg -n "embed_path|embed_dom_suffix|put_embed_step" lib test` — no hit), each with `@doc` and `@spec`:
   - `put_embed_step(auix, field, index)` · `@spec put_embed_step(map(), map(), non_neg_integer() | nil) :: map()`: appends the step `%{key: field.key, index: index, resource: field.data.resource}` to `auix.embed_path` (`Map.update(auix, :embed_path, [step], &(&1 ++ [step]))`). `index` is `nil` for a single nested record (an embed, a one-to-one child) and the entry position for an `embeds_many` entry.
   - `embed_dom_suffix(auix)` · `@spec embed_dom_suffix(map()) :: binary()`: `auix |> Map.get(:embed_path, []) |> Enum.map_join(fn %{key: key, index: nil} -> "--#{key}"; %{key: key, index: index} -> "--#{key}-#{index}" end)`. Returns `""` for an empty path. The double dash keeps the suffix distinct from an `html_id`, which uses single dashes.
2. `Aurora.Uix.Templates.Basic.Renderers.EmbedsOneRenderer` at `lib/aurora_uix/templates/basic/renderers/embeds_one_renderer.ex` — modified:
   - `:form` clause: `<Renderer.render_inner_elements auix={Map.put(@auix, :form, embed_form)} />` becomes `<Renderer.render_inner_elements auix={@auix |> Map.put(:form, embed_form) |> BasicHelpers.put_embed_step(@field, nil)} />`.
   - `:show` clause: bind the field in the head (`field: %{key: key, data: %{resource: embed_resource_name}} = field`) and append `|> Map.update!(:auix, &BasicHelpers.put_embed_step(&1, field, nil))` to the `assigns` pipeline.
3. `Aurora.Uix.Templates.Basic.Renderers.OneToOne` at `lib/aurora_uix/templates/basic/renderers/fields/one_to_one.ex` — modified:
   - `:form` clause: `Map.merge(@auix, %{form: child_form, fields_to_reject: [@field.data.related_key]})` becomes `@auix |> Map.merge(%{form: child_form, fields_to_reject: [@field.data.related_key]}) |> BasicHelpers.put_embed_step(@field, nil)`.
   - `:show` clause: append `|> Map.update!(:auix, &BasicHelpers.put_embed_step(&1, field, nil))` to the `assigns` pipeline.
4. `Aurora.Uix.Templates.Basic.EmbedsManyComponent` at `lib/aurora_uix/templates/basic/components/embeds_many_component.ex` — modified:
   - The `import Aurora.Uix.Templates.Basic.Helpers, only: [...]` list adds `embed_dom_suffix: 1` and `put_embed_step: 3`, alphabetically.
   - `update/2`: add `|> assign(:dom_id, assigns.field.html_id <> embed_dom_suffix(assigns.auix))` after `|> assign(:field, assigns.field)`.
   - `render/1`: every `@field.html_id` becomes `@dom_id`: `details` `name`, the `.portal` id, the `.modal` id, the `.simple_form` id and the `form_id:` passed to the new-entry actions.
   - `render/1`: `<.embedded_entries auix={@auix} field={@field} target={@myself}/>` becomes `<.embedded_entries auix={@auix} field={@field} target={@myself} dom_id={@dom_id}/>`; add `attr(:dom_id, :string)` to `embedded_entries/1`.
   - `embedded_entries/1` `:form` clause: the hidden input id `"#{@field.html_id}-#{@auix.layout_type}"` becomes `"#{@dom_id}-#{@auix.layout_type}"`; `<Renderer.render_inner_elements auix={Map.put(@auix, :form, embed_form)} />` becomes `<Renderer.render_inner_elements auix={@auix |> Map.put(:form, embed_form) |> put_embed_step(@field, embed_form.index)} />`.
   - `embedded_entries/1` `:show` clause: `<Renderer.render_inner_elements auix={Map.put(@auix, :entity, embed_entry)} />` becomes `<Renderer.render_inner_elements auix={@auix |> Map.put(:entity, embed_entry) |> put_embed_step(@field, entry_index)} />`.
5. `Aurora.Uix.Templates.Basic.Renderers.EmbedsManyRenderer` at `lib/aurora_uix/templates/basic/renderers/embeds_many_renderer.ex` — modified: `id={"#{@field.html_id}-#{@auix.layout_type}"}` becomes `id={"#{@field.html_id}#{BasicHelpers.embed_dom_suffix(@auix)}-#{@auix.layout_type}"}`.
6. Markup changes: ids and names change only when the path is not empty. `rg -n "auix-embeds-many-add-|auix-details-|auix-embeds-many-.*-add-form" test/` hits only `test/browser_cases/browser_scenarios_test.exs`, on the top-level contacts field (empty path): its selectors stay as they are.
7. Theme: none. `dt/1` strings: none.

##### Green tests
1. The red tests above pass, unmodified (code-issue runs these, targeted)
2. `mix test` — full suite green (review-issue runs this; code-issue runs
   only this section's test files)
3. `mix compile --warnings-as-errors` clean
<!-- section:UI-1:end -->

<!-- section:UI-2:start -->
### UI-2 — UI · embeds-many add, remove and validate at the embed path
Depends on: UI-1, PAR-1

#### Documentation references
- `guides/core/resource_metadata.md § Embeds (embeds_one, embeds_many)`

#### Implementation details

The component's `"add-embeds-many"` and `"remove-entry"` handlers apply `%{field.key => entries}` to the parent record (`auix.entity`, `auix.module`). Inside an embed, a list entry and a one-to-one form, `field.key` is not a field of that record. Ecto raises `could not generate inputs for :<key>` and Ash raises `AshPhoenix.Form.NoFormConfigured`. The entries also carry `Map.from_struct/1` values, which keep a nested list as structs, at the top level too: Ecto refuses a nested struct as params (`expected params to be a :map`) and Ash reads it with `Access` (`UndefinedFunctionError`, `fetch/2`). This section records the record's form in `auix` (`:root_form`) at the first step of the `:embed_path` (UI-1), builds the params from that form down the path, applies them to the record, and gives the component the nested form at its path. The library stays transport-only: it builds params and calls the host's change function, never a changeset. No backend struct is named; Ecto and Ash both serve nested forms through `form.impl.to_form/4`. Layout type: `:form` (the `:show` clause of `handle_event/3` already ignores these events).

##### Acceptance criteria
- [ ] AC-1: Given the `default-inline` edit form of a product whose packaging holds the inserts `Foam` and `Divider`, removing insert 0 and adding `Tray` renders `Divider` at 0 and `Tray` at 1. The save stores `[Divider (same id, note "middle"), Tray (new id)]`, on `:ash` and on `:ctx`
- [ ] AC-2: Given the same form, removing phone 0 of contact 1 and adding `555-09` to it renders the change inside `details[name$='--contacts-1']` only. The save stores contact 1's phones as `[its second phone (same id and kind), 555-09 (new id)]` and leaves contact 0's phones as they were (ids and kinds)
- [ ] AC-3: Given the `one-to-one` edit form of a product whose barcode holds the scans `Dock` / `inbound` and `Shelf` / `stored`, removing scan 0 and adding `Gate` saves `[Shelf (same id, note "stored"), Gate (new id)]`
- [ ] AC-4: Removing both packaging inserts renders the hidden input `input[type='hidden'][name='product[packaging][inserts]']`, and the save stores an empty list (empty path)
- [ ] AC-5: Given the `embeds` edit form of a product whose two contacts hold phones that its contact layout does not place, removing the contacts one by one leaves the contact not removed yet, a contact added afterwards saves as a new one, and removing that one saves an empty list, on `:ash` and on `:ctx` (error path: a stored entry that holds a nested list reaches the backend as params, never as a struct; before this section the first remove raises `UndefinedFunctionError` for `Aurora.Uix.Test.MirrorAsh.ContactPhone.fetch/2` on `:ash` and `Ecto.CastError` "expected params to be a :map" on `:ctx`)
- [ ] AC-6: Given the same `embeds` edit form, removing contact 0 alone saves contact 1 with its phones unchanged (same ids, numbers and kinds): a value the entry layout does not place is kept
- [ ] AC-7: A nested component keeps its form id after each add and each remove: the remove buttons of the packaging inserts are `#auix-remove-button-product_packaging_0_inserts-<i>` before and after a remove (covered by AC-4's second remove, which targets that id)

##### Test ports
- Route `mirror_path(backend, "default-inline", "products", "/<id>/edit")` — existing (`RoutesHelper.register_mirror(DefaultInline, "default-inline", ["products"])` in `test/support/app_web/routes.ex`). Variant `test/support/mirror_web/variants/default_inline.ex`: `mirror_resource(:product)` alone, which also declares `:product__packaging__inserts` and `:product__contacts__phones` (`mirror_resource/3` in `test/support/mirror_web/mirror.ex`), with default layouts. The `default` variant is not used: it also places `product_barcode`, and its edit form of a product with no barcode does not save on either backend (`attribute code is required`) · layout type `:form`.
- Route `mirror_path(backend, "one-to-one", "products", "/<id>/edit")` — existing (`RoutesHelper.register_mirror(OneToOne, "one-to-one", ["products", "product_barcodes"])`); variant `test/support/mirror_web/variants/one_to_one.ex`, unchanged · layout type `:form`.
- Route `mirror_path(backend, "embeds", "products", "/<id>/edit")` — existing (`RoutesHelper.register_mirror(Embeds, "embeds", ["products"])`); variant `test/support/mirror_web/variants/embeds.ex`, whose `edit_layout :product__contacts` places `[:email, :name]` · layout type `:form`.
- Remove drive: `view |> element("#auix-remove-button-<form field id>-<index> button") |> render_click()`, then `view |> element("#auix-remove-button-<form field id>-<index> .auix-confirm-button--actions button:first-of-type") |> render_click()`, as the existing #634 block does. `remove_entry/1` in `lib/aurora_uix/templates/basic/actions/embeds_many.ex` builds the id from `@auix.form[@field.key].id`. The form field ids are `product_packaging_0_inserts`, `product_contacts_1_phones`, `product_product_barcode_0_scans` and `product_contacts`: `Phoenix.Component.inputs_for/1` gives each nested form the id `<parent id>_<key>_<n>` (`apply_persistent_id/4` in `deps/phoenix_live_view/lib/phoenix_component.ex`), with `n` = 0 for a single nested record.
- Add drive, with `<suffix>` one of `--packaging`, `--contacts-1`, `--product_barcode`:
  1. `view |> element("details[name$='<suffix>'] div[name='auix-embeds_many-header_actions'] > button[phx-click='toggle-add-embeds']") |> render_click()`
  2. `target = with_target(view, ".auix-embeds-many-container:has(> details[name$='<suffix>'])")` — the component root of that list
  3. `render_hook(target, "validate", entry)`, then `render_hook(target, "add-embeds-many", entry)`
  4. `render_click(target, "toggle-add-embeds", %{})` closes the add modal. Two open add modals render the flash id `flash-info` twice, and LiveViewTest raises on the duplicate id.

##### Red tests
| AC | Placement | Setup | Test file | Test name | Assertion sketch |
|---|---|---|---|---|---|
| AC-1, AC-2, AC-4, AC-6, AC-7 | amend `test/cases_live/association_scenarios_test.exs` "two embeds on one schema save in one submit" | inside the existing `each_backend/2`, after the block that opens with the comment `# A validation error on a nested record keeps the form open with the error.`: `[nested] = create_sample_products_with_nested_embeds(1)` (SCH-1); `nested_path = mirror_path(backend, "default-inline", "products", "/#{nested.id}/edit")`; `{:ok, view, _html} = live(conn, nested_path)` | test/cases_live/association_scenarios_test.exs | "two embeds on one schema save in one submit" | `remove_embeds_entry(view, "product_packaging_0_inserts", 0)`; `assert has_element?(view, "input[name='product[packaging][inserts][0][name]'][value='Divider']")`; `add_embeds_entry(view, "--packaging", %{"name" => "Tray"})`; `assert has_element?(view, "input[name='product[packaging][inserts][1][name]'][value='Tray']")`; `remove_embeds_entry(view, "product_contacts_1_phones", 0)`; `add_embeds_entry(view, "--contacts-1", %{"number" => "555-09"})`; `[_first, second] = Enum.at(nested.contacts, 1).phones`; `assert has_element?(view, "details[name$='--contacts-1'] input[name='product[contacts][1][phones][0][number]'][value='#{second.number}']")`; `assert has_element?(view, "details[name$='--contacts-1'] input[name='product[contacts][1][phones][1][number]'][value='555-09']")`; `for {phone, j} <- Enum.with_index(Enum.at(nested.contacts, 0).phones), do: assert has_element?(view, "details[name$='--contacts-0'] input[name='product[contacts][0][phones][#{j}][number]'][value='#{phone.number}']")`; `view \|> form("#auix-product-form") \|> render_submit()`; `saved = Repo.get!(MirrorCtx.Product, nested.id)`; `[foam, divider] = nested.packaging.inserts`; `assert [%{id: kept, name: "Divider", note: "middle"}, %{name: "Tray", id: tray}] = saved.packaging.inserts`, `assert kept == divider.id`, `assert tray not in [foam.id, divider.id]`; `assert [%{id: second_id, kind: "mobile"}, %{number: "555-09", id: added}] = Enum.at(saved.contacts, 1).phones`, `assert second_id == second.id`, `assert added not in Enum.map(Enum.at(nested.contacts, 1).phones, & &1.id)`; `assert Enum.map(Enum.at(saved.contacts, 0).phones, &{&1.id, &1.kind}) == Enum.map(Enum.at(nested.contacts, 0).phones, &{&1.id, &1.kind})`. AC-4 and AC-7: a fresh `{:ok, view, _html} = live(conn, nested_path)`, `remove_embeds_entry(view, "product_packaging_0_inserts", 0)` twice, `assert has_element?(view, "input[type='hidden'][name='product[packaging][inserts]']")`, `view \|> form("#auix-product-form") \|> render_submit()`, `assert Repo.get!(MirrorCtx.Product, nested.id).packaging.inserts == []`. AC-6: `home = Enum.at(Repo.get!(MirrorCtx.Product, nested.id).contacts, 1)`; `{:ok, view, _html} = live(conn, mirror_path(backend, "embeds", "products", "/#{nested.id}/edit"))`; `remove_embeds_entry(view, "product_contacts", 0)`; `view \|> form("#auix-product-form") \|> render_submit()`; `assert [%{id: home_id, phones: phones}] = Repo.get!(MirrorCtx.Product, nested.id).contacts`, `assert home_id == home.id`, `assert Enum.map(phones, &{&1.id, &1.number, &1.kind}) == Enum.map(home.phones, &{&1.id, &1.number, &1.kind})`. Red: the first remove raises `AshPhoenix.Form.NoFormConfigured` (`inserts at path []`) on `:ash` and `ArgumentError` (`could not generate inputs for :inserts`) on `:ctx` |
| AC-3 | amend `test/cases_live/association_scenarios_test.exs` "a one-to-one child is created and updated with its parent" | the binding `[product \| _rest] = create_sample_products_with_barcodes(2)` becomes `[product, second \| _rest] = create_sample_products_with_barcodes(2)`; after PAR-1's last block (the `"Ghost"` validate and its `assert has_element?(view, "#auix-product-form")`): `[_dock, shelf] = Repo.get_by!(MirrorCtx.ProductBarcode, product_id: second.id).scans`; `{:ok, view, _html} = live(conn, mirror_path(backend, "one-to-one", "products", "/#{second.id}/edit"))` | test/cases_live/association_scenarios_test.exs | "a one-to-one child is created and updated with its parent" | `remove_embeds_entry(view, "product_product_barcode_0_scans", 0)`; `add_embeds_entry(view, "--product_barcode", %{"location" => "Gate"})`; `view \|> form("#auix-product-form") \|> render_submit()`; `assert [%{id: kept, location: "Shelf", note: "stored"}, %{location: "Gate", id: added}] = Repo.get_by!(MirrorCtx.ProductBarcode, product_id: second.id).scans`, `assert kept == shelf.id`, `assert added != shelf.id`. Red: the remove raises `AshPhoenix.Form.NoFormConfigured` (`scans at path []`) on `:ash` and `ArgumentError` (`could not generate inputs for :scans`) on `:ctx` |
| AC-5 | amend `test/cases_live/association_scenarios_test.exs` "two embeds on one schema save in one submit" (its helper `check_removing_the_last_embeds_many_entry_then_changing_and_s/1`) | in `check_removing_the_last_embeds_many_entry_then_changing_and_s/1`, `[product] = create_sample_products_with_embeds(1)` becomes `[product] = create_sample_products_with_nested_embeds(1)` (SCH-1); nothing else in the helper changes | test/cases_live/association_scenarios_test.exs | "two embeds on one schema save in one submit" | the helper's existing assertions, unmodified: per removal `assert has_element?(view, "input[name='product[contacts][0][email]']") == (remaining == 1)`; `assert has_element?(view, "input[type='hidden'][name='product[contacts]']")`; `assert [%{email: "n@test.com", id: added_id}] = Repo.get!(MirrorCtx.Product, product.id).contacts`, `added_id not in Enum.map(product.contacts, & &1.id)`; `assert Repo.get!(MirrorCtx.Product, product.id).contacts == []`. Red: the first `remove-entry` click raises `UndefinedFunctionError` (`MirrorAsh.ContactPhone.fetch/2`) on `:ash` and `Ecto.CastError` on `:ctx` |

The test file gains two private helpers, each with `@spec`, used by the rows above (searched `rg -n "defp remove_embeds_entry|defp add_embeds_entry" test/` — no hit):
- `remove_embeds_entry(view, form_field_id, index)` · `@spec remove_embeds_entry(View.t(), binary(), non_neg_integer()) :: binary()`: the remove drive of the Test ports.
- `add_embeds_entry(view, suffix, entry)` · `@spec add_embeds_entry(View.t(), binary(), map()) :: binary()`: the four add-drive steps of the Test ports, returning the last `render_click/3`.

##### Modules & components
1. `Aurora.Uix.Templates.Basic.Helpers` `put_embed_step/3` (`lib/aurora_uix/templates/basic/helpers.ex`, UI-1) — modified: the body `Map.update(auix, :embed_path, [step], &Enum.concat(&1, [step]))` becomes
   ```elixir
   auix
   |> Map.put_new(:root_form, Map.get(auix, :form))
   |> Map.update(:embed_path, [step], &Enum.concat(&1, [step]))
   ```
   Its `@doc` adds: the first step also records the form of the record in `:root_form`; a caller puts the step before it replaces `:form` with the nested form.
2. The three `:form` callers of `put_embed_step/3` put the step before they replace `:form`, so the first step records the record's form and a deeper step keeps it:
   - `Aurora.Uix.Templates.Basic.Renderers.EmbedsOneRenderer` (`lib/aurora_uix/templates/basic/renderers/embeds_one_renderer.ex`, `render/1` `:form` clause): `auix={@auix |> Map.put(:form, embed_form) |> BasicHelpers.put_embed_step(@field, nil)}` becomes `auix={@auix |> BasicHelpers.put_embed_step(@field, nil) |> Map.put(:form, embed_form)}`.
   - `Aurora.Uix.Templates.Basic.Renderers.OneToOne` (`lib/aurora_uix/templates/basic/renderers/fields/one_to_one.ex`, `render/1` `:form` clause): the pipeline `@auix |> Map.merge(%{form: child_form, fields_to_reject: [@field.data.related_key]}) |> BasicHelpers.put_embed_step(@field, nil)` becomes `@auix |> BasicHelpers.put_embed_step(@field, nil) |> Map.merge(%{form: child_form, fields_to_reject: [@field.data.related_key]})`.
   - `Aurora.Uix.Templates.Basic.EmbedsManyComponent` (`lib/aurora_uix/templates/basic/components/embeds_many_component.ex`, `embedded_entries/1` `:form` clause): `auix={@auix |> Map.put(:form, embed_form) |> put_embed_step(@field, embed_form.index)}` becomes `auix={@auix |> put_embed_step(@field, embed_form.index) |> Map.put(:form, embed_form)}`.
   The `:show` callers (the `:show` clauses of the same three modules) stay as they are.
3. `Aurora.Uix.Templates.Basic.EmbedsManyComponent` — modified. New private functions, each with `@spec` (searched `rg -n "path_params|form_at_path|record_key_params|entry_params|struct_params|apply_entries|changes_at|put_changed_form|nested_forms|step_changes" lib` — no hit):
   - `apply_entries(socket, entries)` · `@spec apply_entries(Socket.t(), list()) :: Socket.t()`:
     ```elixir
     %{auix: auix, field: field} = socket.assigns
     path = Map.get(auix, :embed_path, [])
     root_form = Map.get(auix, :root_form) || auix.form
     change_opts = backend_socket_opts(socket, auix.change_function)

     auix.change_function
     |> apply_change_function(auix.entity, auix.module, path_params(root_form, path, field.key, entries, auix), change_opts)
     |> to_form()
     |> then(&put_changed_form(socket, &1, path))
     ```
   - `put_changed_form(socket, form, path)` · `@spec put_changed_form(Socket.t(), Phoenix.HTML.Form.t(), list()) :: Socket.t()`, two clauses: `[]` → `assign_auix(socket, :form, form)`; otherwise `socket |> assign_auix(:root_form, form) |> assign_auix(:form, %{form_at_path(form, path) | id: socket.assigns.auix.form.id})`. The nested form keeps the id `inputs_for` gave it (AC-7): `form_at_path/2` builds it without that id, and the entry and remove-button ids derive from it.
   - `path_params(form, path, key, entries, auix)` · `@spec path_params(Phoenix.HTML.Form.t(), [map()], atom(), list(), map()) :: map()`, three clauses:
     1. `[]` → `%{Atom.to_string(key) => entries}`
     2. `[%{key: step_key, index: nil, resource: resource} | rest]` → `nested = form |> nested_forms(step_key) |> List.first()`; `%{Atom.to_string(step_key) => nested |> record_key_params(resource, auix) |> Map.merge(path_params(nested, rest, key, entries, auix))}`
     3. `[%{key: step_key, index: index, resource: resource} | rest]` → `nested = form |> nested_forms(step_key) |> Enum.at(index)`; `step_entries = form |> current_entries(step_key) |> Enum.map(&entry_params(&1, resource, auix))`; `%{Atom.to_string(step_key) => List.update_at(step_entries, index, &Map.merge(&1, path_params(nested, rest, key, entries, auix)))}`
   - `nested_forms(form, key)` · `@spec nested_forms(Phoenix.HTML.Form.t(), atom()) :: [Phoenix.HTML.Form.t()]`: `form.impl.to_form(form.source, form, key, [])`. This is the call `Phoenix.Component.inputs_for/1` makes (`deps/phoenix_live_view/lib/phoenix_component.ex`).
   - `form_at_path(form, path)` · `@spec form_at_path(Phoenix.HTML.Form.t(), [map()]) :: Phoenix.HTML.Form.t()`: `Enum.reduce(path, form, fn %{key: key, index: index}, acc -> acc |> nested_forms(key) |> Enum.at(index || 0) end)`.
   - `record_key_params(nested_form, resource, auix)` · `@spec record_key_params(Phoenix.HTML.Form.t() | nil, atom(), map()) :: map()`: the primary key of the record a single nested form edits, which a backend matches the record by. Keys: `get_resource(auix, resource, [:parsed_opts, :primary_key])` when it is a list, else `[]`. Values: `Map.get(nested_form.data, key)` for a non-`nil` `data`, keeping non-`nil` values only. Result: `%{"<key>" => value}`; `%{}` for a `nil` form, for a schema without a primary key, and for a new record.
   - `entry_params(entry, resource, auix)` · `@spec entry_params(term(), atom(), map()) :: map() | nil`: `entry |> extract_changes()` then: a struct → `struct_params(struct, resource, auix)`; a non-struct map → its keys as text (`Map.new(map, fn {k, v} -> {to_string(k), v} end)`); `nil` → `nil`.
   - `struct_params(struct, resource, auix)` · `@spec struct_params(struct(), atom(), map()) :: map()`: one entry per field of `get_resource(auix, resource, [:resource_config, :fields])` (`{_key, %{key: key, type: type, data: data}}`), under `Atom.to_string(key)`:
     | Field type | Value |
     |---|---|
     | `:one_to_many_association`, `:many_to_one_association`, `:one_to_one_association`, `:many_to_many_association` | left out |
     | `:embeds_one` | a struct value → `struct_params(value, data.resource, auix)`; any other value → left out |
     | `:embeds_many` | a list → `Enum.map(list, &struct_params(&1, data.resource, auix))`; any other value → left out |
     | any other type | `Map.get(struct, key)`. Left out in two cases: the struct has no such key; the value is a struct other than `Date`, `Time`, `NaiveDateTime`, `DateTime` and `Decimal` |

     A field left out keeps its stored value: the backend updates the entry it matches by primary key.
   - `changes_at(source, path, key)` · `@spec changes_at(term(), [map()], atom()) :: term()`: `path |> Enum.concat([%{key: key, index: nil}]) |> Enum.reduce(source, &step_changes/2)`, with `step_changes/2` (`@spec step_changes(map(), term()) :: term()`), three clauses:
     `step_changes(%{key: key, index: nil}, %{changes: %{} = changes})` → `Map.get(changes, key)`;
     `step_changes(%{key: key, index: index}, %{changes: %{} = changes})` → `changes |> Map.get(key) |> then(&if(is_list(&1), do: Enum.at(&1, index)))`;
     `step_changes(_step, _source)` → `nil`.
4. Handlers in the same module:
   - `"validate"`: bind `path = Map.get(auix, :embed_path, [])`; `apply_change_function(auix.entity, field.key, %{field.key => [params]}, change_opts) |> get_in([Access.key(:changes), field.key])` becomes `apply_change_function(auix.entity, field.key, path_params(Map.get(auix, :root_form) || auix.form, path, field.key, [params], auix), change_opts) |> changes_at(path, field.key)`. The rest of the pipeline (`Kernel.||(%{})`, the `:insert` filter, `List.first(%{})`, `Map.get(:errors, [])`) stays.
   - `"add-embeds-many"` (the `new_entry_form: %{errors: []}` clause): `changes = add_embed_entry_changes(auix, field, params)`; the `change_opts`/`apply_change_function`/`to_form` lines and `assign_auix(:form, form)` become `apply_entries(changes)` in the socket pipeline; `assign_new_embeds_many_form()` and the `put_flash(:info, dt("Entry added successfully"))` stay.
   - `"remove-entry"`: the same replacement; `changes = auix.form |> get_entries(field, auix) |> List.delete_at(entry_index)`.
5. Contract changes (private): `get_entries/2` becomes `get_entries(form, field, auix)` (`@spec get_entries(map(), map(), map()) :: list()`), mapping `&entry_params(&1, field.data.resource, auix)` and rejecting `nil`. Callers: the `"remove-entry"` handler and `add_embed_entry_changes/3` (its `field_key` argument becomes the field: `add_embed_entry_changes(auix, field, params)`, `@spec add_embed_entry_changes(map(), map(), map()) :: list()`). `convert_to_map/1` has no caller left and is removed.
6. Markup changes: none at an empty path. `rg -n "auix-remove-button-" test/` hits only `product_contacts` (empty path) in `test/cases_live/association_scenarios_test.exs` and `test/browser_cases/browser_scenarios_test.exs`: those selectors stay as they are.
7. Theme: none. `dt/1` strings: none new.

##### Green tests
1. The red tests above pass, unmodified (code-issue runs these, targeted)
2. `mix test` — full suite green (review-issue runs this; code-issue runs
   only this section's test files)
3. `mix compile --warnings-as-errors` clean
<!-- section:UI-2:end -->

---

### Out of Scope
- Creating the resource of an embed nested in another embed: the host declares it (DOC-1 documents the name and the declaration).
- An outer embeds-many add or remove made before the form validates takes the inner lists as the outer component last rendered them; an inner add or remove made since is not carried over.
- Inline errors of a new entry in the add modal on the Ash backend, which reports none at the top level either.
- `test/browser_cases/` (Wallaby): every behaviour here is observable with LiveViewTest.
<!-- enriched-spec:end -->
