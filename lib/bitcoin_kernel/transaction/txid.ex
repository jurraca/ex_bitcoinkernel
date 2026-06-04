defmodule BitcoinKernel.Transaction.Txid do
  @moduledoc """
  Transaction identifier resource.

  `to_bytes/1` returns the raw 32-byte hash bytes. `to_hex/1` returns the
  user-facing Bitcoin display hex used by Bitcoin Core RPC and block explorers.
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

  @doc "Serialize a txid to its raw 32-byte representation."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def to_bytes(%__MODULE__{ref: ref}), do: Nif.nif_txid_to_bytes(ref)
  def to_bytes(_), do: {:error, :invalid_txid}

  @doc "Return the txid as user-facing Bitcoin display hex."
  @spec to_hex(t()) :: {:ok, String.t()} | {:error, atom()}
  def to_hex(txid) do
    case to_bytes(txid) do
      {:ok, bytes} -> {:ok, HashUtils.to_display_hex(bytes)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Compare two txids."
  @spec equals?(t(), t()) :: boolean() | {:error, atom()}
  def equals?(%__MODULE__{ref: ref1}, %__MODULE__{ref: ref2}) do
    Nif.nif_txid_equals(ref1, ref2)
  end

  def equals?(_, _), do: {:error, :invalid_txid}
end
