defmodule Aurora.Uix.Integration.Ash.Crud do
  @moduledoc """
  Ash Framework implementation of CRUD operations.

  Provides CRUD operations for Ash resources using the Ash Framework API. Supports both
  paginated and non-paginated listing, along with standard create, read, update, delete
  operations.

  ## Key Features

  - Automatic action discovery and execution for Ash resources
  - Support for paginated and non-paginated queries
  - Query parsing with filters, sorting, and preloading
  - Primary action detection with fallback to first available action
  - AshPhoenix form integration for changesets
  - Actor threading for policy-protected resources via `socket_opts/2` (see
    "Authorization" below)

  ## Key Constraints

  - Requires valid Ash resource module with defined actions
  - Pagination requires Ash action configured with `pagination` option
  - Preloading handled differently: via Ash.Query.load for queries, Ecto repo for new structs

  ## Authorization

  Every CRUD call accepts an optional `:actor` keyword in its `opts`. When present
  (and non-nil) the actor is forwarded to the underlying Ash call (`Ash.read/2`,
  `Ash.get/3`, `Ash.create/3`, `Ash.update/3`, `Ash.destroy/2`, `Ash.load/3`,
  `AshPhoenix.Form.for_update/3`). When absent, no `actor:` is added — the host's
  Ash domain `authorize` config (default `:by_default`) decides whether policies run.

  `authorize?:` is **never** set explicitly by this module. The actor is resolved at
  the call site by `socket_opts/2`, which reads `CrudSpec.actor_assign` (the atom
  configured via `auix_resource_metadata ..., backend_opts: [ash_actor_assign: :current_user]`) and
  pulls the actor from `socket.assigns`.

  ### Resolution example

  Given `auix_resource_metadata :template, ash_resource: Tpl, backend_opts: [ash_actor_assign: :current_user]`
  and a LiveView with `socket.assigns.current_user = %User{id: 1}`:

      iex> socket_opts(crud_spec, socket)
      [actor: %User{id: 1}]

  Handlers extending Aurora UIX should not call `socket_opts/2` directly — use
  `Aurora.Uix.Templates.Basic.Helpers.backend_socket_opts/2` instead, which is
  backend-agnostic and accepts both full sockets and bare assigns maps.

  See the [Ash Authorization guide](ash_authorization.html#authorization-and-policies)
  for the end-to-end worked example, alias (`:actor_assign`), behaviour matrix,
  and troubleshooting.
  """
  @behaviour Aurora.Uix.Integration.Crud

  alias Ash.Page.Offset
  alias Ash.Resource.Info, as: ResourceInfo
  alias Aurora.Ctx.Pagination
  alias Aurora.Uix.Integration.Ash.CrudSpec
  alias Aurora.Uix.Integration.Ash.QueryParser
  alias Aurora.Uix.Integration.Crud, as: IntegrationCrud

  require Ash.Query

  @doc """
  Lists resources from an Ash action with optional query parameters.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The CrudSpec containing resource and action configuration.
  - `opts` (keyword()) - Query options:
    * `:actor` (term()) - Actor forwarded to `Ash.Query.for_read/3` and `Ash.read/2`
      for policy-protected resources.
    * `:where` (list()) - Filter clauses.
    * `:order_by` (term()) - Sort specification.
    * `:preload` (term()) - Associations to load.
    * `:paginate` (Pagination.t()) - Pagination configuration (for paginated action).

  ## Returns

  `Pagination.t() | list()` - A `%Pagination{}` with the results and metadata. When the read is
  forbidden, the paginated list returns an empty page and `:list_function` returns `[]`.

  ## Examples

      iex> crud_spec = %CrudSpec{resource: MyApp.User, action: %{name: :read},
      ...>   auix_action_name: :list_function}
      iex> list(crud_spec, where: [{:status, :eq, "active"}])
      %Pagination{entries: [...], page: 1, pages_count: 1} # per_page is the entry count plus one

      iex> crud_spec = %CrudSpec{resource: MyApp.Post, action: %{name: :read, pagination: true},
      ...>   auix_action_name: :list_function_paginated}
      iex> list(crud_spec, paginate: %Pagination{page: 1, per_page: 20})
      %Pagination{entries: [...], page: 1, pages_count: 5, per_page: 20}
  """
  @impl true
  @spec list(CrudSpec.t(), keyword()) :: Pagination.t() | list()
  def list(definition, opts \\ [])

  def list(
        %CrudSpec{action: %{name: action_name}, auix_action_name: :list_function} = crud_spec,
        opts
      ) do
    actor_opt = actor_opt(opts)

    read_result =
      crud_spec.resource
      |> Ash.Query.for_read(action_name, %{}, actor_opt)
      |> QueryParser.parse(opts)
      |> Ash.read(actor_opt)

    case read_result do
      {:ok, results} ->
        %Pagination{
          entries: results,
          entries_count: length(results),
          page: 1,
          pages_count: 1,
          per_page: length(results) + 1,
          opts: page_opts(opts)
        }

      {:error, error} ->
        empty_read!(error, [], opts)
    end
  end

  def list(%CrudSpec{auix_action_name: :list_function_paginated} = crud_spec, opts) do
    paginate = Keyword.get(opts, :paginate, %Pagination{})

    case read_paginated(
           crud_spec.resource,
           crud_spec.action,
           opts,
           paginate.page,
           paginate.per_page,
           true
         ) do
      {:ok, %Offset{} = offset} ->
        pages_count =
          case Integer.mod(offset.count, paginate.per_page) do
            0 -> Integer.floor_div(offset.count, paginate.per_page)
            _ -> Integer.floor_div(offset.count, paginate.per_page) + 1
          end

        %Pagination{
          entries: offset.results,
          entries_count: offset.count,
          page: paginate.page,
          pages_count: pages_count,
          per_page: paginate.per_page,
          opts: page_opts(opts)
        }

      {:error, error} ->
        empty_read!(
          error,
          %Pagination{
            entries: [],
            entries_count: 0,
            page: paginate.page,
            pages_count: 0,
            per_page: paginate.per_page,
            opts: page_opts(opts)
          },
          opts
        )
    end
  end

  # The options a page change reads with again. The page asked for is not one of them: kept, each
  # read would hold the page before it.
  @spec page_opts(keyword()) :: keyword()
  defp page_opts(opts), do: Keyword.delete(opts, :paginate)

  @doc """
  Loads a specific page of results for paginated data.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The CrudSpec (currently unused for page bounds checking).
  - `pagination` (Pagination.t()) - The current pagination structure.
  - `page` (integer()) - The page number to load (must be >= 1 and <= pages_count).
  - `opts` (keyword()) - Additional options. Honours `:actor` for policy-protected reads.

  ## Returns

  Pagination.t() - Updated `%Pagination{}` structure with the requested page data, or
  unchanged pagination if page is out of bounds.

  ## Examples

      iex> crud_spec = %CrudSpec{resource: MyApp.User, action: %{name: :read}}
      iex> to_page(crud_spec, %Pagination{page: 1, pages_count: 5, per_page: 20}, 3)
      %Pagination{entries: [...], page: 3, pages_count: 5, per_page: 20}

      iex> to_page(crud_spec, %Pagination{page: 1, pages_count: 5}, 10)
      %Pagination{page: 1, pages_count: 5}
  """
  @impl true
  @spec to_page(CrudSpec.t(), Pagination.t(), integer(), keyword()) :: Pagination.t()
  def to_page(crud_spec, pagination, page, opts \\ [])

  def to_page(_crud_spec, pagination, page, _opts) when page < 1, do: pagination

  def to_page(_crud_spec, %{pages_count: pages_count} = pagination, page, _opts)
      when page > pages_count,
      do: pagination

  def to_page(%CrudSpec{} = crud_spec, %Pagination{} = pagination, page, opts) do
    merged_opts = Keyword.merge(pagination.opts || [], opts)

    case read_paginated(
           crud_spec.resource,
           crud_spec.action,
           merged_opts,
           page,
           pagination.per_page,
           true
         ) do
      {:ok, %Offset{} = offset} ->
        %Pagination{
          entries: offset.results,
          entries_count: pagination.entries_count,
          page: page,
          pages_count: pagination.pages_count,
          per_page: pagination.per_page,
          opts: page_opts(merged_opts)
        }

      {:error, error} ->
        empty_read!(error, %{pagination | entries: [], page: page}, merged_opts)
    end
  end

  @doc """
  Retrieves a single resource by ID.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The CrudSpec containing resource and action configuration.
  - `id` (term()) - The resource identifier.
  - `opts` (keyword()) - Query options:
    * `:actor` (term()) - Actor forwarded to the read.
    * `:preload` (term()) - Associations to load.
    * `:where` (list()) - Filter clauses the record must also match, applied on the same read
      action.

  ## Returns

  struct() | nil - The matching resource or `nil` if not found, left out by `:where` or an error
  occurs.

  ## Examples

      iex> crud_spec = %CrudSpec{resource: MyApp.User, action: %{name: :read}}
      iex> get(crud_spec, "123", preload: [:posts])
      %MyApp.User{id: "123", ...}

      iex> get(crud_spec, "missing-id", [])
      nil
  """
  @impl true
  @spec get(CrudSpec.t(), term(), keyword()) :: struct() | nil
  def get(%CrudSpec{action: %{name: action_name}} = crud_spec, id, opts) do
    preload = Keyword.get(opts, :preload, [])

    result =
      case Keyword.get(opts, :where, []) do
        [] ->
          Ash.get(
            crud_spec.resource,
            id,
            Keyword.merge([action: action_name, load: preload], actor_opt(opts))
          )

        where ->
          get_where(crud_spec, id, [where: where, preload: preload], actor_opt(opts))
      end

    case result do
      {:ok, item} -> item
      _error -> nil
    end
  end

  @doc """
  Creates an AshPhoenix form for updating an entity.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The CrudSpec containing action configuration.
  - `entity` (struct()) - The Ash resource struct to update.
  - `form_name` (atom() | binary()) - Underlying form name.
  - `attrs` (map()) - Attributes to apply to the form.
  - `opts` (keyword()) - Additional options:
    * `:actor` (term()) - Actor forwarded to `AshPhoenix.Form.for_update/3`.

  ## Returns

  AshPhoenix.Form.t() - The form structure for the update operation. Singular managed
  relationships (`has_one` exposed through `manage_relationship`) always get a nested form, blank
  when there is no child yet, so the child can be created through the parent form.

  ## Examples

      iex> crud_spec = %CrudSpec{action: %{name: :update}}
      iex> change(crud_spec, %MyApp.User{}, "user", %{name: "John"})
      %AshPhoenix.Form{...}
  """
  @impl true
  @spec change(CrudSpec.t(), struct(), atom() | binary(), map(), keyword()) ::
          AshPhoenix.Form.t()
  def change(crud_spec, entity, form_name, attrs, opts \\ [])

  def change(%CrudSpec{action: %{name: action_name}}, entity, form_name, attrs, opts) do
    binary_form_name = to_string(form_name)

    form_opts =
      Keyword.merge(
        [params: attrs, as: binary_form_name],
        actor_opt(opts)
      )

    entity
    |> pair_entries_by_key(attrs)
    |> AshPhoenix.Form.for_update(action_name, form_opts)
    |> add_missing_single_relationship_forms()
    |> validate_submitted(attrs)
  end

  # AshPhoenix pairs the entries a form submits for a list of nested records with the stored ones
  # by position. Entries that carry their primary key are paired by it: the stored list is put in
  # the order of the submitted one, without the entries it leaves out, so a removed entry does
  # not hand its values to another one, nor to one added in the same edit. Embedded entries are
  # paired with none when only new ones are submitted; a relationship keeps its loaded records.
  # The pairing goes into the lists of a nested record and of each paired entry.
  @spec pair_entries_by_key(struct(), term()) :: struct()
  defp pair_entries_by_key(%_{} = entity, attrs) when is_non_struct_map(attrs) do
    Enum.reduce(attrs, entity, fn {name, submitted}, acc ->
      acc |> pair_list(name, submitted) |> pair_record(name, submitted)
    end)
  end

  defp pair_entries_by_key(entity, _attrs), do: entity

  @spec pair_list(struct(), term(), term()) :: struct()
  defp pair_list(entity, name, submitted) do
    with {:ok, key} <- nested_list_key(entity, name),
         [%resource{} | _rest] = stored <- Map.get(entity, key),
         true <- ResourceInfo.resource?(resource),
         [_one | _more] = primary_key <- ResourceInfo.primary_key(resource),
         {:ok, paired} <- pair_entries(stored, submitted_entries(submitted), primary_key),
         true <- paired != [] or ResourceInfo.embedded?(resource) do
      Map.put(
        entity,
        key,
        paired
        |> Enum.zip(submitted_entries(submitted))
        |> Enum.map(fn {stored, entry} -> pair_entries_by_key(stored, entry) end)
      )
    else
      _unpaired -> entity
    end
  end

  @spec pair_record(struct(), term(), term()) :: struct()
  defp pair_record(entity, name, submitted) do
    with true <- is_non_struct_map(submitted),
         {:ok, key} <- nested_record_key(entity, name),
         %resource{} = record <- Map.get(entity, key),
         true <- ResourceInfo.resource?(resource) do
      Map.put(entity, key, pair_entries_by_key(record, submitted))
    else
      _single -> entity
    end
  end

  # The name comes from the client: it is compared as text with the record's own keys.
  @spec nested_list_key(struct(), term()) :: {:ok, atom()} | :error
  defp nested_list_key(entity, name) do
    key =
      entity
      |> Map.keys()
      |> Enum.find(&(to_string(&1) == to_string(name) and is_list(Map.get(entity, &1))))

    if key, do: {:ok, key}, else: :error
  end

  # The name comes from the client and is compared as text with the record's keys.
  @spec nested_record_key(struct(), term()) :: {:ok, atom()} | :error
  defp nested_record_key(entity, name) do
    key =
      entity
      |> Map.keys()
      |> Enum.find(&(to_string(&1) == to_string(name) and is_struct(Map.get(entity, &1))))

    if key, do: {:ok, key}, else: :error
  end

  @spec submitted_entries(term()) :: [map()]
  defp submitted_entries(entries) when is_list(entries), do: Enum.filter(entries, &is_map/1)

  defp submitted_entries(entries) when is_non_struct_map(entries) do
    entries
    |> Enum.filter(fn {index, entry} -> is_binary(index) and is_map(entry) end)
    |> Enum.sort_by(fn {index, _entry} -> {String.length(index), index} end)
    |> Enum.map(&elem(&1, 1))
  end

  defp submitted_entries(_entries), do: []

  # Only a submitted list whose keyed entries come first, each naming a stored one, is paired:
  # a new entry before a stored one would take the place of that stored entry.
  @spec pair_entries([struct()], [map()], [atom()]) :: {:ok, [struct()]} | :error
  defp pair_entries(stored, submitted, primary_key) do
    {keyed, new} = Enum.split_while(submitted, &(entry_key(&1, primary_key) != nil))
    by_key = Map.new(stored, &{entry_key(&1, primary_key), &1})
    matched = Enum.map(keyed, &Map.get(by_key, entry_key(&1, primary_key)))

    if submitted != [] and Enum.all?(matched) and
         Enum.all?(new, &is_nil(entry_key(&1, primary_key))),
       do: {:ok, matched},
       else: :error
  end

  @spec entry_key(map(), [atom()]) :: [binary()] | nil
  defp entry_key(entry, primary_key) do
    values = Enum.map(primary_key, &(Map.get(entry, &1) || Map.get(entry, Atom.to_string(&1))))

    if Enum.all?(values, &(is_binary(&1) or is_number(&1))),
      do: Enum.map(values, &to_string/1)
  end

  # A form built from submitted params reports its errors; the blank initial form stays quiet.
  @spec validate_submitted(AshPhoenix.Form.t(), map()) :: AshPhoenix.Form.t()
  defp validate_submitted(form, attrs) when attrs == %{}, do: form
  defp validate_submitted(form, attrs), do: AshPhoenix.Form.validate(form, attrs, errors: true)

  @doc """
  Creates a new Ash resource struct with optional preloading.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The CrudSpec with the resource and, as its `:action`, the new
    function of arity 2.
  - `attrs` (map()) - Initial attributes for the new resource.
  - `opts` (keyword()) - Options:
    * `:actor` (term()) - Actor forwarded to `Ash.load/3` during preload.
    * `:preload` (list()) - Associations to preload.

  ## Returns

  struct() - A new resource struct with the provided attributes and preloaded associations.

  ## Examples

      iex> crud_spec = %CrudSpec{resource: MyApp.User,
      ...>   action: &Aurora.Uix.Integration.Ash.Crud.default_new_function/2}
      iex> new(crud_spec, %{name: "Jane"}, preload: [:profile])
      %MyApp.User{name: "Jane", profile: %MyApp.Profile{}}

      iex> new(crud_spec, %{name: "John"}, [])
      %MyApp.User{name: "John"}
  """
  @impl true
  @spec new(CrudSpec.t(), map(), keyword()) :: struct()
  def new(%CrudSpec{resource: resource, action: action}, attrs, opts) do
    attrs
    |> action.(opts)
    |> then(&struct(resource, &1))
    |> maybe_apply_preload(opts)
  end

  @doc """
  Creates a new resource in the database.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The CrudSpec containing resource and action configuration.
  - `params` (map()) - Parameters for the new resource.
  - `opts` (keyword()) - Additional options:
    * `:actor` (term()) - Actor forwarded to `Ash.create/3`.

  ## Returns

  tuple() - Result tuple, typically `{:ok, struct()}` or `{:error, struct()}`.

  ## Examples

      iex> crud_spec = %CrudSpec{resource: MyApp.User, action: %{name: :create}}
      iex> create(crud_spec, %{name: "Alice", email: "alice@example.com"})
      {:ok, %MyApp.User{name: "Alice", email: "alice@example.com"}}
  """
  @impl true
  @spec create(CrudSpec.t(), map(), keyword()) :: tuple()
  def create(crud_spec, params, opts \\ [])

  def create(%CrudSpec{resource: resource, action: %{name: action_name}}, params, opts) do
    Ash.create(resource, params, [action: action_name] ++ actor_opt(opts))
  end

  @doc """
  Updates an existing resource in the database.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The CrudSpec containing action configuration.
  - `entity` (struct()) - The resource to update.
  - `params` (map()) - Parameters to update.
  - `opts` (keyword()) - Additional options:
    * `:actor` (term()) - Actor forwarded to `Ash.update/3`.

  ## Returns

  tuple() - Result tuple, typically `{:ok, struct()}` or `{:error, struct()}`.

  ## Examples

      iex> crud_spec = %CrudSpec{action: %{name: :update}}
      iex> update(crud_spec, %MyApp.User{id: 1}, %{name: "Bob"})
      {:ok, %MyApp.User{id: 1, name: "Bob"}}
  """
  @impl true
  @spec update(CrudSpec.t(), struct(), map(), keyword()) :: tuple()
  def update(crud_spec, entity, params, opts \\ [])

  def update(%CrudSpec{action: %{name: action_name}}, entity, params, opts) do
    Ash.update(entity, params, [action: action_name] ++ actor_opt(opts))
  end

  @doc """
  Deletes a resource from the database.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The CrudSpec containing action configuration.
  - `entity` (struct()) - The resource to delete.
  - `opts` (keyword()) - Additional options:
    * `:actor` (term()) - Actor forwarded to `Ash.destroy/2`.

  ## Returns

  tuple() - Result tuple, typically `{:ok, struct()}` or `{:error, struct()}`.

  ## Examples

      iex> crud_spec = %CrudSpec{action: %{name: :destroy}}
      iex> delete(crud_spec, %MyApp.User{id: 1})
      {:ok, %MyApp.User{id: 1}}
  """
  @impl true
  @spec delete(CrudSpec.t(), struct(), keyword()) :: tuple()
  def delete(crud_spec, entity, opts \\ [])

  def delete(%CrudSpec{action: %{name: action_name}}, entity, opts) do
    Ash.destroy(
      entity,
      [action: action_name, return_destroyed?: true] ++ actor_opt(opts)
    )
  end

  @doc """
  Resolves per-call options from a LiveView socket for a given Ash CrudSpec.

  Reads `crud_spec.actor_assign`, looks up that key on `socket.assigns`, and returns
  `[actor: actor]` when the assign holds a non-nil value. Otherwise returns `[]`.

  Safe to merge into any CRUD call's opts via `++`.

  ## Parameters

  - `crud_spec` (CrudSpec.t() | term()) - The CrudSpec carrying `:actor_assign`. Non
    `%CrudSpec{}` values are treated as not-applicable and return `[]`.
  - `socket` (Phoenix.LiveView.Socket.t() | map()) - A LiveView socket or any map with
    an `:assigns` field.

  ## Returns

  keyword() - `[actor: actor]` when configured and resolved, otherwise `[]`.

  ## Examples

      iex> socket_opts(%CrudSpec{actor_assign: nil}, %{assigns: %{current_user: %{id: 1}}})
      []

      iex> socket_opts(%CrudSpec{actor_assign: :current_user},
      ...>   %{assigns: %{current_user: %{id: 1}}})
      [actor: %{id: 1}]

      iex> socket_opts(%CrudSpec{actor_assign: :current_user}, %{assigns: %{}})
      []
  """
  @impl true
  @spec socket_opts(CrudSpec.t() | term(), Phoenix.LiveView.Socket.t() | map()) :: keyword()
  def socket_opts(%CrudSpec{actor_assign: nil}, _socket), do: []

  def socket_opts(%CrudSpec{actor_assign: key}, %{assigns: assigns}) when is_atom(key) do
    case Map.get(assigns, key) do
      nil -> []
      actor -> [actor: actor]
    end
  end

  def socket_opts(_crud_spec, _socket), do: []

  @doc """
  Default new function of an Ash resource.

  Returns the initial attributes as they are. This function serves as the
  default implementation for the `:new_function` operation when no custom function is
  provided via `:ash_new_function` option.

  ## Parameters

  - `attrs` (map()) - The initial attributes of the new record.
  - `opts` (keyword()) - Options (currently unused).

  ## Returns

  map() - The unmodified attributes.

  ## Examples

      iex> Aurora.Uix.Integration.Ash.Crud.default_new_function(%{status: :draft}, [])
      %{status: :draft}
  """
  @spec default_new_function(struct(), keyword()) :: struct()
  def default_new_function(entity, _opts) do
    entity
  end

  ## PRIVATE

  # Materialises the blank nested form for every singular nested form that has no child yet, so a
  # `has_one` or an embeds-one renders its inputs on a new parent exactly as it does on an existing
  # one. `AshPhoenix.Form.Auto` only builds a nested form when data is already there, which would
  # otherwise make the child uncreatable through the parent form.
  @spec add_missing_single_relationship_forms(AshPhoenix.Form.t()) :: AshPhoenix.Form.t()
  defp add_missing_single_relationship_forms(%AshPhoenix.Form{form_keys: form_keys} = form) do
    form_keys
    |> Enum.filter(&missing_single_relationship?(form, &1))
    |> Enum.reduce(form, fn {key, _opts}, acc -> AshPhoenix.Form.add_form(acc, key) end)
  end

  # A singular nested form (managed relationship or embedded attribute) not built from existing data.
  @spec missing_single_relationship?(AshPhoenix.Form.t(), {atom(), keyword()}) :: boolean()
  defp missing_single_relationship?(%AshPhoenix.Form{forms: forms}, {key, opts}) do
    Keyword.get(opts, :type) == :single and is_nil(Map.get(forms, key))
  end

  # Builds `[actor: actor]` when present, otherwise `[]`. Centralised so every Ash call
  # site uses the same shape and the actor never leaks as `nil`.
  @spec actor_opt(keyword()) :: keyword()
  defp actor_opt(opts) do
    case Keyword.get(opts, :actor) do
      nil -> []
      actor -> [actor: actor]
    end
  end

  # A read refused by a policy, or one whose filter value does not fit its attribute (a value the
  # client typed), reads as `empty`, so the index renders empty instead of crashing. Any other error,
  # such as a missing argument or an unknown field, is a configuration bug and raises.
  @spec empty_read!(term(), term(), keyword()) :: term()
  defp empty_read!(%Ash.Error.Forbidden{}, empty, _opts), do: empty

  defp empty_read!(%Ash.Error.Invalid{errors: [_ | _] = errors} = error, empty, opts) do
    if Enum.all?(errors, &match?(%Ash.Error.Query.InvalidFilterValue{}, &1)) do
      errors
      |> Enum.map(&rejected_value(&1.value))
      |> IntegrationCrud.warn_unfit_values(Keyword.get(opts, :where))

      empty
    else
      raise error
    end
  end

  defp empty_read!(error, _empty, _opts) when is_exception(error), do: raise(error)
  defp empty_read!(error, _empty, _opts), do: raise(Ash.Error.to_error_class(error))

  # An operator such as `in` is reported whole; its right side holds the value the `where` gave.
  @spec rejected_value(term()) :: term()
  defp rejected_value(%{operator: _operator, right: right}), do: right
  defp rejected_value(value), do: value

  # `Ash.get/3` takes no filter, so the read runs its key filter and `:where` on one query.
  @spec get_where(CrudSpec.t(), term(), keyword(), keyword()) ::
          {:ok, struct() | nil} | {:error, term()}
  defp get_where(%CrudSpec{resource: resource, action: %{name: action_name}}, id, opts, actor_opt) do
    with {:ok, key_filter} <- Ash.Filter.get_filter(resource, id) do
      resource
      |> Ash.Query.for_read(action_name, %{}, actor_opt)
      |> Ash.Query.filter(^key_filter)
      |> QueryParser.parse(opts)
      |> Ash.read_one(actor_opt)
    end
  end

  # Reads paginated results from an Ash action.
  @spec read_paginated(module(), map(), keyword(), integer(), integer(), boolean()) ::
          {:ok, Ash.Page.Offset.t()} | {:error, term()}
  defp read_paginated(action_module, %{name: action_name}, opts, page, per_page, count?) do
    actor_opt = actor_opt(opts)

    action_module
    |> Ash.Query.for_read(action_name, %{}, actor_opt)
    |> Ash.Query.page(
      limit: per_page,
      offset: per_page * (page - 1),
      count: count?
    )
    |> QueryParser.parse(opts)
    |> Ash.read(actor_opt)
  end

  # Applies Ecto preload to a struct if repository and preload option are present.
  @spec maybe_apply_preload(struct(), keyword()) :: struct()
  defp maybe_apply_preload(entity, opts) do
    case opts[:preload] do
      nil -> entity
      preload -> apply_preload(entity, preload, opts)
    end
  end

  @spec apply_preload(struct(), term(), keyword()) :: struct()
  defp apply_preload(entity, preload, opts) do
    case Ash.load(entity, preload, actor_opt(opts)) do
      {:ok, entity_loaded} -> entity_loaded
      _ -> entity
    end
  end
end
