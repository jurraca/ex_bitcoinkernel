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
      {:ok, output} = Transaction.output(prev_tx, 0)

      # Verify the script
      {:ok, script} = Script.new(script_pubkey_bytes)
      :ok = Script.verify(script, amount, tx, [output], 0)
  """

  alias BitcoinKernel.Nif
  alias BitcoinKernel.ScriptFlags
  alias BitcoinKernel.Transaction
  alias BitcoinKernel.Transaction.Output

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
  @spec verify(
          t(),
          integer(),
          Transaction.t(),
          [Output.t()],
          non_neg_integer(),
          non_neg_integer()
        ) ::
          :ok | {:error, atom()}
  def verify(script, amount, tx, spent_outputs, input_index, flags \\ nil) do
    flags = flags || ScriptFlags.all()

    with {:ok, tx_ref} <- unwrap_tx(tx),
         {:ok, spent_output_refs} <- unwrap_outputs(spent_outputs),
         {:ok, precomputed} <-
           Nif.nif_precomputed_transaction_data_create(tx_ref, spent_output_refs) do
      Nif.nif_script_pubkey_verify(script, amount, tx_ref, precomputed, input_index, flags)
    end
  end

  @doc """
  Create precomputed transaction data for verifying multiple inputs.

  When verifying multiple inputs of the same transaction, create the
  precomputed data once and reuse it for each input verification.
  """
  @spec precompute(Transaction.t(), [Output.t()]) :: {:ok, reference()} | {:error, atom()}
  def precompute(tx, spent_outputs) do
    with {:ok, tx_ref} <- unwrap_tx(tx),
         {:ok, spent_output_refs} <- unwrap_outputs(spent_outputs) do
      Nif.nif_precomputed_transaction_data_create(tx_ref, spent_output_refs)
    end
  end

  @doc """
  Verify a script with pre-computed transaction data (for batch verification).
  """
  @spec verify_with_precomputed(
          t(),
          integer(),
          Transaction.t(),
          reference(),
          non_neg_integer(),
          non_neg_integer()
        ) ::
          :ok | {:error, atom()}
  def verify_with_precomputed(script, amount, tx, precomputed, input_index, flags \\ nil) do
    flags = flags || ScriptFlags.all()

    with {:ok, tx_ref} <- unwrap_tx(tx) do
      Nif.nif_script_pubkey_verify(script, amount, tx_ref, precomputed, input_index, flags)
    end
  end

  defp unwrap_tx(%Transaction{} = tx), do: {:ok, Transaction.unwrap(tx)}
  defp unwrap_tx(_), do: {:error, :invalid_transaction}

  defp unwrap_outputs(outputs) when is_list(outputs) do
    Enum.reduce_while(outputs, {:ok, []}, fn
      %Output{} = output, {:ok, acc} -> {:cont, {:ok, [Output.unwrap(output) | acc]}}
      _, _ -> {:halt, {:error, :invalid_transaction_output}}
    end)
    |> case do
      {:ok, refs} -> {:ok, Enum.reverse(refs)}
      error -> error
    end
  end

  defp unwrap_outputs(_), do: {:error, :invalid_spent_outputs}
end
