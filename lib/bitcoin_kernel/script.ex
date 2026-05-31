defmodule BitcoinKernel.Script do
  @moduledoc """
  Script verification using Bitcoin Core's consensus engine.

  This module provides the core script verification functionality — the same
  logic Bitcoin Core uses to validate that a transaction input satisfies
  the spending conditions of its referenced output.

  ## Examples

      alias BitcoinKernel.{Script, Transaction, ScriptFlags}

      # Parse the spending transaction
      {:ok, tx} = Transaction.new(spending_tx_bytes)

      # Get the output being spent
      {:ok, prev_tx} = Transaction.new(prev_tx_bytes)
      {:ok, output} = Transaction.get_output(prev_tx, 0)

      # Verify the script
      {:ok, script} = Script.new(script_pubkey_bytes)
      :ok = Script.verify(script, amount, tx, [output], 0)
  """

  alias BitcoinKernel.Nif
  alias BitcoinKernel.ScriptFlags

  @type t :: reference()

  @doc "Create a script pubkey from raw bytes."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  defdelegate new(raw_bytes), to: Nif, as: :nif_script_pubkey_create

  @doc "Serialize a script pubkey to bytes."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  defdelegate to_bytes(script), to: Nif, as: :nif_script_pubkey_to_bytes

  @doc """
  Verify a script against a spending transaction.

  ## Parameters

  - `script` — The script pubkey resource (locking script)
  - `amount` — The amount in satoshis of the output being spent
  - `tx` — The spending transaction resource
  - `spent_outputs` — List of transaction output resources for all inputs
  - `input_index` — Which input of the transaction to verify
  - `flags` — Verification flags (default: all current consensus rules)

  ## Returns

  - `:ok` — Script verification passed
  - `{:error, :invalid_script}` — Script verification failed
  - `{:error, :invalid_flags_combination}` — Invalid flag combination
  - `{:error, :spent_outputs_required}` — Taproot requires spent outputs
  """
  @spec verify(t(), integer(), reference(), [reference()], non_neg_integer(), non_neg_integer()) ::
          :ok | {:error, atom()}
  def verify(script, amount, tx, spent_outputs, input_index, flags \\ nil) do
    flags = flags || ScriptFlags.all()

    with {:ok, precomputed} <- Nif.nif_precomputed_transaction_data_create(tx, spent_outputs) do
      Nif.nif_script_pubkey_verify(script, amount, tx, precomputed, input_index, flags)
    end
  end

  @doc """
  Create precomputed transaction data for verifying multiple inputs.

  When verifying multiple inputs of the same transaction, create the
  precomputed data once and reuse it for each input verification.
  """
  @spec precompute(reference(), [reference()]) :: {:ok, reference()} | {:error, atom()}
  defdelegate precompute(tx, spent_outputs), to: Nif, as: :nif_precomputed_transaction_data_create

  @doc """
  Verify a script with pre-computed transaction data (for batch verification).
  """
  @spec verify_with_precomputed(
          t(),
          integer(),
          reference(),
          reference(),
          non_neg_integer(),
          non_neg_integer()
        ) ::
          :ok | {:error, atom()}
  def verify_with_precomputed(script, amount, tx, precomputed, input_index, flags \\ nil) do
    flags = flags || ScriptFlags.all()
    Nif.nif_script_pubkey_verify(script, amount, tx, precomputed, input_index, flags)
  end
end
