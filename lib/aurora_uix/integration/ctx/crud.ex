defmodule Aurora.Uix.Integration.Ctx.Crud do
  @moduledoc """
  Context-based implementation of CRUD operations.

  Provides wrapper functions that delegate to Context-based function references stored
  in CrudSpec structures. Enables consistent CRUD interface across different backend
  implementations by invoking the appropriate function with the provided arguments.

  ## Key Features

  - Delegates CRUD operations to Context function references
  - Supports all operations: list, get, create, update, delete, change, new
  - Pagination integration via `Aurora.Ctx.Core`
  - Consistent interface matching Ash CRUD operations
  - Compatible with Ecto-based contexts
  - Implements `socket_opts/2` as a no-op — Ecto contexts have no concept of an Ash
    actor, so socket-derived options are not forwarded

  ## Key Constraints

  - Requires valid CrudSpec with function_spec field populated
  - Function arities must match the operation requirements
  - Pagination relies on `Aurora.Ctx.Core.to_page/2`
  - The trailing `opts` argument on `create`, `update`, `delete`, `change`, `to_page`
    is accepted to satisfy the `Aurora.Uix.Integration.Crud` behaviour but is ignored
  """
  @behaviour Aurora.Uix.Integration.Crud

  alias Aurora.Ctx.Core, as: CtxCore
  alias Aurora.Ctx.Pagination
  alias Aurora.Uix.Integration.Crud, as: IntegrationCrud
  alias Aurora.Uix.Integration.Ctx.CrudSpec

  require Logger

  @doc """
  Lists resources using the provided CrudSpec function.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The spec containing the list function reference.
  - `opts` (keyword()) - Query options passed to the function.

  ## Returns

  term() - The result from the function invocation (typically a pagination structure).

  ## Examples

      iex> crud_spec = %CrudSpec{function_spec: &MyContext.list_users_paginated/1}
      iex> list(crud_spec, where: [{:active, true}])
      %Pagination{entries: [...]} # what the context function returns
  """
  @impl true
  @spec list(CrudSpec.t(), keyword()) :: term()
  def list(%CrudSpec{function_spec: function_spec}, opts) do
    function_spec.(opts)
  rescue
    # A value that does not fit its column, from a configured `where` or the filter bar; the read
    # returns no records instead of crashing.
    error ->
      if unfit_value_error?(error, Keyword.get(opts, :where)) do
        warn_unfit_value(error, Keyword.get(opts, :where))
        empty_list(opts)
      else
        reraise error, __STACKTRACE__
      end
  end

  @doc """
  Navigates to a specific page in paginated results.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The spec (currently unused).
  - `pagination` (Pagination.t()) - The current pagination structure.
  - `page` (integer()) - The target page number.
  - `opts` (keyword()) - Ignored. Present to satisfy the behaviour contract.

  ## Returns

  Pagination.t() - Updated `%Pagination{}` structure with the requested page data.

  ## Examples

      iex> to_page(crud_spec, %Pagination{page: 1, pages_count: 5}, 3)
      %Pagination{page: 3, entries: [...]}
  """
  @impl true
  @spec to_page(CrudSpec.t(), Pagination.t(), integer(), keyword()) :: Pagination.t()
  def to_page(crud_spec, pagination, page, opts \\ [])

  # A read that came back empty holds no query to read another page with.
  def to_page(_crud_spec, %{repo_module: nil} = pagination, _page, _opts),
    do: %{pagination | entries: []}

  def to_page(_crud_spec, pagination, page, _opts) do
    CtxCore.to_page(pagination, page)
  rescue
    error ->
      if unfit_value_error?(error, Keyword.get(pagination.opts, :where)) do
        warn_unfit_value(error, Keyword.get(pagination.opts, :where))
        %{pagination | entries: [], page: page}
      else
        reraise error, __STACKTRACE__
      end
  end

  @doc """
  Retrieves a single resource by ID.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The spec containing the get function reference.
  - `id` (term()) - The resource identifier.
  - `opts` (keyword()) - Additional options passed to the function.

  ## Returns

  struct() | nil - The retrieved resource, or `nil` when it is not found, the id is `nil`, or the id
  does not fit the key (it does not cast, is out of the column's range, or holds a character the
  database refuses).

  ## Examples

      iex> crud_spec = %CrudSpec{function_spec: &MyContext.get_user/2}
      iex> get(crud_spec, 123, [])
      %User{id: 123}
  """
  @impl true
  @spec get(CrudSpec.t(), term(), keyword()) :: struct() | nil
  def get(_crud_spec, nil, _opts), do: nil

  def get(%CrudSpec{function_spec: function_spec}, id, opts) do
    function_spec.(id, opts)
  rescue
    # An id from the URL or an event that does not fit the key, such as "abc" or a number beyond
    # the column's range for an integer key, names no record.
    error ->
      if unfit_value_error?(error, nil), do: nil, else: reraise(error, __STACKTRACE__)
  end

  @doc """
  Creates a changeset for updating a resource.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The spec containing the change function reference.
  - `entity` (struct()) - The resource to create a changeset for.
  - `form_name` (atom() | binary()) - Unused for the ctx backend.
  - `attrs` (map()) - Attributes to apply to the changeset.
  - `opts` (keyword()) - Ignored. Present to satisfy the behaviour contract.

  ## Returns

  Ecto.Changeset.t() - An `%Ecto.Changeset{}` structure.

  ## Examples

      iex> crud_spec = %CrudSpec{function_spec: &MyContext.change_user/2}
      iex> change(crud_spec, %User{}, "user", %{name: "John"})
      %Ecto.Changeset{...}
  """
  @impl true
  @spec change(CrudSpec.t(), struct(), atom() | binary(), map(), keyword()) ::
          Ecto.Changeset.t()
  def change(crud_spec, entity, form_name, attrs, opts \\ [])

  def change(%CrudSpec{function_spec: function_spec}, entity, _form_name, attrs, _opts),
    do: function_spec.(entity, attrs)

  @doc """
  Creates a new resource struct with optional preloading.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The spec containing the new function reference.
  - `attrs` (map()) - Initial attributes for the new resource.
  - `opts` (keyword()) - Options passed to the function.

  ## Returns

  struct() - A new resource struct.

  ## Examples

      iex> crud_spec = %CrudSpec{function_spec: &MyContext.new_user/2}
      iex> new(crud_spec, %{name: "Jane"}, [])
      %User{name: "Jane"}
  """
  @impl true
  @spec new(CrudSpec.t(), map(), keyword()) :: struct()
  def new(%CrudSpec{function_spec: function_spec}, attrs, opts), do: function_spec.(attrs, opts)

  @doc """
  Creates a new resource in the database.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The spec containing the create function reference.
  - `params` (map()) - Parameters for the new resource.
  - `opts` (keyword()) - Ignored. Present to satisfy the behaviour contract.

  ## Returns

  tuple() - Result tuple, typically `{:ok, struct()}` or `{:error, struct()}`.

  ## Examples

      iex> crud_spec = %CrudSpec{function_spec: &MyContext.create_user/1}
      iex> create(crud_spec, %{name: "Alice", email: "alice@example.com"})
      {:ok, %User{name: "Alice"}}
  """
  @impl true
  @spec create(CrudSpec.t(), map(), keyword()) :: tuple()
  def create(crud_spec, params, opts \\ [])

  def create(%CrudSpec{function_spec: function_spec}, params, _opts),
    do: function_spec.(params)

  @doc """
  Updates an existing resource in the database.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The spec containing the update function reference.
  - `entity` (struct()) - The resource to update.
  - `params` (map()) - Parameters to update.
  - `opts` (keyword()) - Ignored. Present to satisfy the behaviour contract.

  ## Returns

  tuple() - Result tuple, typically `{:ok, struct()}` or `{:error, struct()}`.

  ## Examples

      iex> crud_spec = %CrudSpec{function_spec: &MyContext.update_user/2}
      iex> update(crud_spec, %User{id: 1}, %{name: "Bob"})
      {:ok, %User{id: 1, name: "Bob"}}
  """
  @impl true
  @spec update(CrudSpec.t(), struct(), map(), keyword()) :: tuple()
  def update(crud_spec, entity, params, opts \\ [])

  def update(%CrudSpec{function_spec: function_spec}, entity, params, _opts),
    do: function_spec.(entity, params)

  @doc """
  Deletes a resource from the database.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - The spec containing the delete function reference.
  - `entity` (struct()) - The resource to delete.
  - `opts` (keyword()) - Ignored. Present to satisfy the behaviour contract.

  ## Returns

  tuple() - Result tuple, `{:ok, struct()}` or `{:error, term()}`. A bang function such as
  `delete_user!/1` returns the deleted record itself, which is wrapped as `{:ok, struct()}`.

  ## Examples

      iex> crud_spec = %CrudSpec{function_spec: &MyContext.delete_user/1}
      iex> delete(crud_spec, %User{id: 1})
      {:ok, %User{id: 1}}
  """
  @impl true
  @spec delete(CrudSpec.t(), struct(), keyword()) :: tuple()
  def delete(crud_spec, entity, opts \\ [])

  def delete(%CrudSpec{function_spec: function_spec}, entity, _opts) do
    entity
    |> function_spec.()
    |> delete_result()
  end

  @spec delete_result(tuple() | struct()) :: tuple()
  defp delete_result({:ok, _deleted} = result), do: result
  defp delete_result({:error, _reason} = result), do: result
  defp delete_result(%_{} = deleted), do: {:ok, deleted}

  @doc """
  Returns `[]` — Ecto contexts have no concept of an Ash actor.

  Present to satisfy the `Aurora.Uix.Integration.Crud` behaviour. Handlers that call
  `Aurora.Uix.Integration.Crud.apply_socket_opts/2` on a ctx connector get back an
  empty keyword list and merge nothing into subsequent calls.

  ## Parameters

  - `crud_spec` (CrudSpec.t()) - Ignored.
  - `socket` (Phoenix.LiveView.Socket.t() | map()) - Ignored.

  ## Returns

  keyword() - Always `[]`.
  """
  @impl true
  @spec socket_opts(CrudSpec.t(), Phoenix.LiveView.Socket.t() | map()) :: keyword()
  def socket_opts(_crud_spec, _socket), do: []

  @spec empty_list(keyword()) :: Pagination.t() | list()
  defp empty_list(opts) do
    case Keyword.get(opts, :paginate) do
      nil ->
        []

      paginate ->
        %Pagination{
          entries: [],
          entries_count: 0,
          page: Map.get(paginate, :page, 1),
          pages_count: 0,
          per_page: Map.get(paginate, :per_page)
        }
    end
  end

  # Errors of a value that does not fit its column: Ecto's cast, the driver's encoding (a number
  # beyond the column's range) and text PostgreSQL refuses (a NUL, or a character its encoding
  # lacks). A text condition on a column whose type has no operator for it, such as the filter
  # bar's `contains` on a native enum or on binary data, is read the same way. Any other database
  # error, such as a division by zero or a missing function in the query itself, still raises.
  @unfit_value_codes ["22021", "22P05"]
  @no_operator_code "42883"
  @text_conditions [:ilike, :like]

  @spec unfit_value_error?(Exception.t(), term()) :: boolean()
  defp unfit_value_error?(%Ecto.Query.CastError{}, _where), do: true
  defp unfit_value_error?(%DBConnection.EncodeError{}, _where), do: true

  defp unfit_value_error?(%{__struct__: Postgrex.Error, postgres: %{pg_code: code}}, where),
    do: code in @unfit_value_codes or (code == @no_operator_code and text_condition?(where))

  defp unfit_value_error?(_error, _where), do: false

  # The read holds a text condition, as the filter bar's `contains` builds it. Without one, a
  # missing operator is an error of the query itself.
  @spec text_condition?(term()) :: boolean()
  defp text_condition?(where) when is_list(where),
    do:
      Enum.any?(
        where,
        &match?({_field, condition, _value} when condition in @text_conditions, &1)
      )

  defp text_condition?(_where), do: false

  # Only Ecto's cast error names the value; the others are logged without it.
  @spec warn_unfit_value(Exception.t(), list() | nil) :: :ok
  defp warn_unfit_value(%Ecto.Query.CastError{value: value}, where),
    do: IntegrationCrud.warn_unfit_values([value], where)

  defp warn_unfit_value(error, _where) do
    Logger.warning(
      "aurora_uix: a read returned no records because a value or a condition does not fit its " <>
        "column. " <>
        "The value comes from a `where` the layout or resource configures, or from the filter " <>
        "bar." <> database_message(error)
    )
  end

  # What the database said, which names the column type and the operator; never the value.
  @spec database_message(Exception.t()) :: binary()
  defp database_message(%{__struct__: Postgrex.Error, postgres: %{code: code, pg_code: pg_code}}),
    do: " The database reports #{code} (#{pg_code})."

  defp database_message(_error), do: ""
end
