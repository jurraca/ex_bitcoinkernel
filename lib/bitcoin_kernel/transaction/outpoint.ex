defmodule BitcoinKernel.Transaction.Outpoint do
  @moduledoc """
  A previous-output reference from a transaction input.

  Bitcoin transaction inputs do not contain the previous transaction itself.
  They contain an outpoint: the txid of the previous transaction and the output
  index within that transaction.
  """

  alias BitcoinKernel.Nif
  alias BitcoinKernel.Transaction.Txid

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Get the previous output index referenced by this outpoint."
  @spec index(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  def index(%__MODULE__{ref: ref}), do: Nif.nif_transaction_outpoint_get_index(ref)
  def index(_), do: {:error, :invalid_transaction_outpoint}

  @doc "Get the previous transaction txid referenced by this outpoint."
  @spec txid(t()) :: {:ok, Txid.t()} | {:error, atom()}
  def txid(%__MODULE__{ref: ref}) do
    with {:ok, txid_ref} <- Nif.nif_transaction_outpoint_get_txid(ref) do
      {:ok, Txid.wrap(txid_ref)}
    end
  end

  def txid(_), do: {:error, :invalid_transaction_outpoint}

  @doc "Get the previous transaction txid bytes referenced by this outpoint."
  @spec txid_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def txid_bytes(outpoint) do
    with {:ok, txid} <- txid(outpoint),
         {:ok, bytes} <- Txid.to_bytes(txid) do
      {:ok, bytes}
    end
  end

  @doc "Get the previous transaction txid as user-facing Bitcoin display hex."
  @spec txid_hex(t()) :: {:ok, String.t()} | {:error, atom()}
  def txid_hex(outpoint) do
    with {:ok, txid} <- txid(outpoint),
         {:ok, hex} <- Txid.to_hex(txid) do
      {:ok, hex}
    end
  end

  @doc "Return this outpoint as `{txid_bytes, vout}`."
  @spec to_tuple(t()) :: {:ok, {binary(), non_neg_integer()}} | {:error, atom()}
  def to_tuple(outpoint) do
    with {:ok, txid_bytes} <- txid_bytes(outpoint),
         {:ok, vout} <- index(outpoint) do
      {:ok, {txid_bytes, vout}}
    end
  end
end
