defmodule BitcoinKernel.Script do
  @moduledoc """
  Script verification using Bitcoin Core's consensus engine.

  This module provides the core script verification functionality — the same
  logic Bitcoin Core uses to validate that a transaction input satisfies
  the spending conditions of its referenced output.

  This module exposes a typed Elixir wrapper around a native libbitcoinkernel
  script pubkey resource. The script remains owned by the NIF layer; use
  `to_bytes/1` when you need the raw script bytes.

  ## Examples

      alias BitcoinKernel.{Script, Transaction, ScriptFlags}

      # Parse the spending transaction
      {:ok, tx} = Transaction.new(spending_tx_bytes)

      # Get the output being spent
      {:ok, prev_tx} = Transaction.new(prev_tx_bytes)
      {:ok, output} = Transaction.output(prev_tx, 0)
      {:ok, script} = Transaction.Output.script_pubkey(output)
      {:ok, amount} = Transaction.Output.amount(output)

      # Verify the script
      :ok = Script.verify(script, amount, tx, [output], 0, ScriptFlags.all_pre_taproot())
  """

  alias BitcoinKernel.Nif
  alias BitcoinKernel.Script.Precomputed
  alias BitcoinKernel.ScriptFlags
  alias BitcoinKernel.Transaction
  alias BitcoinKernel.Transaction.Output

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create a script pubkey from raw bytes."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  def new(raw_bytes) when is_binary(raw_bytes) do
    case Nif.nif_script_pubkey_create(raw_bytes) do
      {:ok, ref} -> {:ok, wrap(ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def new(_), do: {:error, :invalid_script_pubkey_bytes}

  @doc "Serialize a script pubkey to bytes."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def to_bytes(%__MODULE__{ref: ref}), do: Nif.nif_script_pubkey_to_bytes(ref)
  def to_bytes(_), do: {:error, :invalid_script}

  @doc """
  Verify a script against a spending transaction.

  ## Parameters

  - `script` — The script pubkey wrapper (locking script)
  - `amount` — The amount in satoshis of the output being spent
  - `tx` — The spending transaction wrapper
  - `spent_outputs` — List of transaction output wrappers for all inputs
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

    case precompute(tx, spent_outputs) do
      {:ok, precomputed} ->
        verify_with_precomputed(script, amount, tx, precomputed, input_index, flags)

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Create precomputed transaction data for verifying multiple inputs.

  When verifying multiple inputs of the same transaction, create the
  precomputed data once and reuse it for each input verification.
  """
  @spec precompute(Transaction.t(), [Output.t()]) :: {:ok, Precomputed.t()} | {:error, atom()}
  def precompute(tx, spent_outputs) do
    case unwrap_precompute_args(tx, spent_outputs) do
      {:ok, tx_ref, spent_output_refs} ->
        case Nif.nif_precomputed_transaction_data_create(tx_ref, spent_output_refs) do
          {:ok, precomputed_ref} -> {:ok, Precomputed.wrap(precomputed_ref)}
          {:error, reason} -> {:error, reason}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  @doc """
  Verify a script with precomputed transaction data for batch verification.
  """
  @spec verify_with_precomputed(
          t(),
          integer(),
          Transaction.t(),
          Precomputed.t(),
          non_neg_integer(),
          non_neg_integer()
        ) ::
          :ok | {:error, atom()}
  def verify_with_precomputed(script, amount, tx, precomputed, input_index, flags \\ nil) do
    flags = flags || ScriptFlags.all()

    case unwrap_verify_with_precomputed_args(script, tx, precomputed) do
      {:ok, script_ref, tx_ref, precomputed_ref} ->
        Nif.nif_script_pubkey_verify(
          script_ref,
          amount,
          tx_ref,
          precomputed_ref,
          input_index,
          flags
        )

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp unwrap_precompute_args(tx, spent_outputs) do
    with {:ok, tx_ref} <- unwrap_tx(tx),
         {:ok, output_refs} <- unwrap_outputs(spent_outputs) do
      {:ok, tx_ref, output_refs}
    end
  end

  defp unwrap_verify_with_precomputed_args(script, tx, precomputed) do
    with {:ok, script_ref} <- unwrap_script(script),
         {:ok, tx_ref} <- unwrap_tx(tx),
         {:ok, precomputed_ref} <- unwrap_precomputed(precomputed) do
      {:ok, script_ref, tx_ref, precomputed_ref}
    end
  end

  defp unwrap_script(%__MODULE__{} = script), do: {:ok, unwrap(script)}
  defp unwrap_script(_), do: {:error, :invalid_script}

  defp unwrap_tx(%Transaction{} = tx), do: {:ok, Transaction.unwrap(tx)}
  defp unwrap_tx(_), do: {:error, :invalid_transaction}

  defp unwrap_precomputed(%Precomputed{} = precomputed),
    do: {:ok, Precomputed.unwrap(precomputed)}

  defp unwrap_precomputed(_), do: {:error, :invalid_precomputed}

  defp unwrap_outputs(outputs) when is_list(outputs) do
    outputs
    |> Enum.reduce_while({:ok, []}, fn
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
