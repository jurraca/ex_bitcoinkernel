defmodule BitcoinKernel.Block.Hash do
  @moduledoc """
  Block hash resource.

  `to_bytes/1` uses raw 32-byte hash bytes. `to_hex/1` uses Bitcoin display
  order, matching Bitcoin Core RPC and block explorers.
  """

  alias BitcoinKernel.HashUtils
  alias BitcoinKernel.Nif

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create a block hash from its raw 32-byte representation."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  def new(raw_bytes) when is_binary(raw_bytes) do
    case Nif.nif_block_hash_create(raw_bytes) do
      {:ok, ref} -> {:ok, wrap(ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def new(_), do: {:error, :invalid_block_hash_bytes}

  @doc "Create a block hash from user-facing Bitcoin display hex."
  @spec from_hex(String.t()) :: {:ok, t()} | {:error, atom()}
  def from_hex(hex) do
    case HashUtils.from_display_hex(hex) do
      {:ok, raw_bytes} -> new(raw_bytes)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Serialize a block hash to its raw 32-byte representation."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def to_bytes(%__MODULE__{ref: ref}), do: Nif.nif_block_hash_to_bytes(ref)
  def to_bytes(_), do: {:error, :invalid_block_hash}

  @doc "Return the block hash as user-facing Bitcoin display hex."
  @spec to_hex(t()) :: {:ok, String.t()} | {:error, atom()}
  def to_hex(hash) do
    case to_bytes(hash) do
      {:ok, bytes} -> {:ok, HashUtils.to_display_hex(bytes)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Compare two block hashes."
  @spec equals?(t(), t()) :: boolean() | {:error, atom()}
  def equals?(%__MODULE__{ref: ref1}, %__MODULE__{ref: ref2}) do
    Nif.nif_block_hash_equals(ref1, ref2)
  end

  def equals?(_, _), do: {:error, :invalid_block_hash}
end
