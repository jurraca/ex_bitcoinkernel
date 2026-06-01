defmodule BitcoinKernel.Block.Hash do
  @moduledoc """
  Block hash resource.
  """

  alias BitcoinKernel.Nif

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create a block hash from its 32-byte representation."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  def new(raw_bytes) when is_binary(raw_bytes) do
    case Nif.nif_block_hash_create(raw_bytes) do
      {:ok, ref} -> {:ok, wrap(ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def new(_), do: {:error, :invalid_block_hash_bytes}

  @doc "Serialize a block hash to its 32-byte representation."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def to_bytes(%__MODULE__{ref: ref}), do: Nif.nif_block_hash_to_bytes(ref)
  def to_bytes(_), do: {:error, :invalid_block_hash}

  @doc "Compare two block hashes."
  @spec equals?(t(), t()) :: boolean() | {:error, atom()}
  def equals?(%__MODULE__{ref: ref1}, %__MODULE__{ref: ref2}) do
    Nif.nif_block_hash_equals(ref1, ref2)
  end

  def equals?(_, _), do: {:error, :invalid_block_hash}
end
