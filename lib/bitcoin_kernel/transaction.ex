defmodule BitcoinKernel.Transaction do
  @moduledoc """
  Parse and inspect Bitcoin transactions.

  Transactions are created from raw serialized bytes and provide access
  to inputs, outputs, txid, and locktime.

  ## Examples

      {:ok, tx} = BitcoinKernel.Transaction.new(raw_bytes)
      {:ok, 2} = BitcoinKernel.Transaction.count_inputs(tx)
      {:ok, txid_bytes} = BitcoinKernel.Transaction.txid_bytes(tx)
  """

  alias BitcoinKernel.{Nif, Txid}
  alias BitcoinKernel.Transaction.Outpoint

  @type t :: reference()

  @doc "Create a transaction from raw serialized bytes."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  defdelegate new(raw_bytes), to: Nif, as: :nif_transaction_create

  @doc "Serialize a transaction to bytes."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  defdelegate to_bytes(tx), to: Nif, as: :nif_transaction_to_bytes

  @doc "Get the txid as a resource reference."
  @spec get_txid(t()) :: {:ok, reference()} | {:error, atom()}
  defdelegate get_txid(tx), to: Nif, as: :nif_transaction_get_txid

  @doc "Get the txid as a 32-byte binary."
  @spec txid_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def txid_bytes(tx) do
    with {:ok, txid_ref} <- get_txid(tx),
         {:ok, bytes} <- Txid.to_bytes(txid_ref) do
      {:ok, bytes}
    end
  end

  @doc "Count the number of inputs."
  @spec count_inputs(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  defdelegate count_inputs(tx), to: Nif, as: :nif_transaction_count_inputs

  @doc "Count the number of outputs."
  @spec count_outputs(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  defdelegate count_outputs(tx), to: Nif, as: :nif_transaction_count_outputs

  @doc "Get an output at the given index."
  @spec get_output(t(), non_neg_integer()) :: {:ok, reference()} | {:error, atom()}
  defdelegate get_output(tx, index), to: Nif, as: :nif_transaction_get_output_at

  @doc "Get an input at the given index."
  @spec get_input(t(), non_neg_integer()) :: {:ok, reference()} | {:error, atom()}
  defdelegate get_input(tx, index), to: Nif, as: :nif_transaction_get_input_at

  @doc "Get the previous outpoint referenced by a transaction input."
  @spec input_outpoint(reference()) :: {:ok, Outpoint.t()} | {:error, atom()}
  defdelegate input_outpoint(input), to: Nif, as: :nif_transaction_input_get_outpoint

  @doc "Get the sequence number from a transaction input."
  @spec input_sequence(reference()) :: {:ok, non_neg_integer()} | {:error, atom()}
  defdelegate input_sequence(input), to: Nif, as: :nif_transaction_input_get_sequence

  @doc """
  Get the previous outpoint for the input at `input_index`.

  Returns `{txid_bytes, vout}` where `txid_bytes` is the 32-byte txid of the
  previous transaction and `vout` is the previous output index.
  """
  @spec previous_outpoint(t(), non_neg_integer()) ::
          {:ok, {binary(), non_neg_integer()}} | {:error, atom()}
  def previous_outpoint(tx, input_index) when is_integer(input_index) and input_index >= 0 do
    with {:ok, input} <- get_input(tx, input_index),
         {:ok, outpoint} <- input_outpoint(input),
         {:ok, txid_bytes} <- Outpoint.txid_bytes(outpoint),
         {:ok, vout} <- Outpoint.index(outpoint) do
      {:ok, {txid_bytes, vout}}
    end
  end

  def previous_outpoint(_tx, _input_index), do: {:error, :invalid_input_index}

  @doc "Get the locktime."
  @spec locktime(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  defdelegate locktime(tx), to: Nif, as: :nif_transaction_get_locktime

  @doc "Get the value (amount in satoshis) of a transaction output."
  @spec output_value(reference()) :: {:ok, integer()} | {:error, atom()}
  defdelegate output_value(output), to: Nif, as: :nif_transaction_output_get_amount

  @doc "Get the script pubkey resource from a transaction output."
  @spec output_script_pubkey(reference()) :: {:ok, reference()} | {:error, atom()}
  defdelegate output_script_pubkey(output), to: Nif, as: :nif_transaction_output_get_script_pubkey
end
