defmodule BitcoinKernel.Transaction do
  @moduledoc """
  Parse and inspect Bitcoin transactions.

  Transactions are created from raw serialized bytes and provide access
  to inputs, outputs, txid, and locktime.

  This module exposes a typed Elixir wrapper around a native libbitcoinkernel
  transaction resource. The transaction remains owned by the NIF layer; use
  `to_bytes/1` when you need the serialized transaction bytes.

  ## Examples

      {:ok, tx} = BitcoinKernel.Transaction.new(raw_bytes)
      {:ok, 2} = BitcoinKernel.Transaction.count_inputs(tx)
      {:ok, txid_bytes} = BitcoinKernel.Transaction.txid_bytes(tx)
  """

  alias BitcoinKernel.Nif
  alias BitcoinKernel.Transaction.{Input, Output, Outpoint, Txid}

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create a transaction from raw serialized bytes."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  def new(raw_bytes) when is_binary(raw_bytes) do
    with {:ok, ref} <- Nif.nif_transaction_create(raw_bytes) do
      {:ok, wrap(ref)}
    end
  end

  def new(_), do: {:error, :invalid_transaction_bytes}

  @doc "Serialize a transaction to bytes."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def to_bytes(%__MODULE__{ref: ref}), do: Nif.nif_transaction_to_bytes(ref)
  def to_bytes(_), do: {:error, :invalid_transaction}

  @doc "Get the txid as a resource."
  @spec txid(t()) :: {:ok, Txid.t()} | {:error, atom()}
  def txid(%__MODULE__{ref: ref}) do
    with {:ok, txid_ref} <- Nif.nif_transaction_get_txid(ref) do
      {:ok, Txid.wrap(txid_ref)}
    end
  end

  def txid(_), do: {:error, :invalid_transaction}

  @doc "Get the txid as a raw 32-byte binary."
  @spec txid_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def txid_bytes(tx) do
    with {:ok, txid} <- txid(tx),
         {:ok, bytes} <- Txid.to_bytes(txid) do
      {:ok, bytes}
    end
  end

  @doc "Get the txid as user-facing Bitcoin display hex."
  @spec txid_hex(t()) :: {:ok, String.t()} | {:error, atom()}
  def txid_hex(tx) do
    case txid(tx) do
      {:ok, txid} -> Txid.to_hex(txid)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Count the number of inputs."
  @spec count_inputs(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  def count_inputs(%__MODULE__{ref: ref}), do: Nif.nif_transaction_count_inputs(ref)
  def count_inputs(_), do: {:error, :invalid_transaction}

  @doc "Count the number of outputs."
  @spec count_outputs(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  def count_outputs(%__MODULE__{ref: ref}), do: Nif.nif_transaction_count_outputs(ref)
  def count_outputs(_), do: {:error, :invalid_transaction}

  @doc "Get an output at the given index."
  @spec output(t(), non_neg_integer()) :: {:ok, Output.t()} | {:error, atom()}
  def output(%__MODULE__{ref: ref}, index) when is_integer(index) and index >= 0 do
    with {:ok, output_ref} <- Nif.nif_transaction_get_output_at(ref, index) do
      {:ok, Output.wrap(output_ref)}
    end
  end

  def output(%__MODULE__{}, _), do: {:error, :invalid_output_index}
  def output(_, _), do: {:error, :invalid_transaction}

  @doc "Get an input at the given index."
  @spec input(t(), non_neg_integer()) :: {:ok, Input.t()} | {:error, atom()}
  def input(%__MODULE__{ref: ref}, index) when is_integer(index) and index >= 0 do
    with {:ok, input_ref} <- Nif.nif_transaction_get_input_at(ref, index) do
      {:ok, Input.wrap(input_ref)}
    end
  end

  def input(%__MODULE__{}, _), do: {:error, :invalid_input_index}
  def input(_, _), do: {:error, :invalid_transaction}

  @doc """
  Get the previous outpoint for the input at `input_index`.

  Returns `{txid_bytes, vout}` where `txid_bytes` is the 32-byte txid of the
  previous transaction and `vout` is the previous output index.
  """
  @spec previous_outpoint(t(), non_neg_integer()) ::
          {:ok, {binary(), non_neg_integer()}} | {:error, atom()}
  def previous_outpoint(tx, input_index) do
    with {:ok, input} <- input(tx, input_index),
         {:ok, outpoint} <- Input.outpoint(input),
         {:ok, tuple} <- Outpoint.to_tuple(outpoint) do
      {:ok, tuple}
    end
  end

  @doc "Get the locktime."
  @spec locktime(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  def locktime(%__MODULE__{ref: ref}), do: Nif.nif_transaction_get_locktime(ref)
  def locktime(_), do: {:error, :invalid_transaction}
end
