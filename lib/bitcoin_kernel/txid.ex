defmodule BitcoinKernel.Txid do
  @moduledoc """
  Transaction identifier resource.
  """

  alias BitcoinKernel.Nif

  @type t :: reference()

  @doc "Serialize a txid to its 32-byte representation."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  defdelegate to_bytes(txid), to: Nif, as: :nif_txid_to_bytes

  @doc "Compare two txids."
  @spec equals?(t(), t()) :: boolean() | {:error, atom()}
  defdelegate equals?(txid1, txid2), to: Nif, as: :nif_txid_equals
end
