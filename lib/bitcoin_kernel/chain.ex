defmodule BitcoinKernel.Chain do
  @moduledoc """
  Active chain resource.

  A chain is an opaque native view used for height queries and block tree entry
  lookup.
  """

  alias BitcoinKernel.{BlockTreeEntry, Nif}

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Get the current chain height."
  @spec height(t()) :: {:ok, integer()} | {:error, atom()}
  def height(%__MODULE__{ref: ref}), do: Nif.nif_chain_get_height(ref)
  def height(_), do: {:error, :invalid_chain}

  @doc "Get the block tree entry at the given height."
  @spec entry_at(t(), non_neg_integer()) :: {:ok, BlockTreeEntry.t()} | {:error, atom()}
  def entry_at(%__MODULE__{ref: ref}, height) when is_integer(height) and height >= 0 do
    case Nif.nif_chain_get_by_height(ref, height) do
      {:ok, entry_ref} -> {:ok, BlockTreeEntry.wrap(entry_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def entry_at(%__MODULE__{}, _), do: {:error, :invalid_block_height}
  def entry_at(_, _), do: {:error, :invalid_chain}
end
