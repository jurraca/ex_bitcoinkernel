defmodule BitcoinKernel.BlockTreeEntry do
  @moduledoc """
  Block tree entry resource.

  A block tree entry is an opaque native handle for a block index entry in the
  active chain/block tree. It can be queried for its height and block hash.
  """

  alias BitcoinKernel.Block.Hash
  alias BitcoinKernel.Nif

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Get this entry's block height."
  @spec height(t()) :: {:ok, integer()} | {:error, atom()}
  def height(%__MODULE__{ref: ref}), do: Nif.nif_block_tree_entry_get_height(ref)
  def height(_), do: {:error, :invalid_block_tree_entry}

  @doc "Get this entry's block hash."
  @spec hash(t()) :: {:ok, Hash.t()} | {:error, atom()}
  def hash(%__MODULE__{ref: ref}) do
    case Nif.nif_block_tree_entry_get_block_hash(ref) do
      {:ok, hash_ref} -> {:ok, Hash.wrap(hash_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def hash(_), do: {:error, :invalid_block_tree_entry}

  @doc "Get this entry's block hash as a 32-byte binary."
  @spec hash_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def hash_bytes(entry) do
    case hash(entry) do
      {:ok, hash} -> Hash.to_bytes(hash)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Get this entry's block hash as user-facing Bitcoin display hex."
  @spec hash_hex(t()) :: {:ok, String.t()} | {:error, atom()}
  def hash_hex(entry) do
    case hash(entry) do
      {:ok, hash} -> Hash.to_hex(hash)
      {:error, reason} -> {:error, reason}
    end
  end
end
