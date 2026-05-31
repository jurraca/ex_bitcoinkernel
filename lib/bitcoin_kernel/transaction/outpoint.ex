defmodule BitcoinKernel.Transaction.Outpoint do
  @moduledoc """
  A previous-output reference from a transaction input.

  Bitcoin transaction inputs do not contain the previous transaction itself.
  They contain an outpoint: the txid of the previous transaction and the output
  index within that transaction.
  """

  alias BitcoinKernel.{Nif, Txid}

  @type t :: reference()

  @doc "Get the previous output index referenced by this outpoint."
  @spec index(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  defdelegate index(outpoint), to: Nif, as: :nif_transaction_outpoint_get_index

  @doc "Get the previous transaction txid referenced by this outpoint."
  @spec txid(t()) :: {:ok, Txid.t()} | {:error, atom()}
  defdelegate txid(outpoint), to: Nif, as: :nif_transaction_outpoint_get_txid

  @doc "Get the previous transaction txid bytes referenced by this outpoint."
  @spec txid_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def txid_bytes(outpoint) do
    with {:ok, txid} <- txid(outpoint),
         {:ok, bytes} <- Txid.to_bytes(txid) do
      {:ok, bytes}
    end
  end
end
