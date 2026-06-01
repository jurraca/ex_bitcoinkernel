defmodule BitcoinKernel.Transaction.Output do
  @moduledoc """
  Transaction output resource.

  Outputs can be read from parsed transactions or constructed from external UTXO
  data with `new/2` / `from_script_bytes/2` for script verification workflows.
  """

  alias BitcoinKernel.Nif
  alias BitcoinKernel.Script

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create a transaction output from a script pubkey and amount in satoshis."
  @spec new(Script.t(), non_neg_integer()) :: {:ok, t()} | {:error, atom()}
  def new(%Script{} = script, amount) when is_integer(amount) and amount >= 0 do
    case Nif.nif_transaction_output_create(Script.unwrap(script), amount) do
      {:ok, output_ref} -> {:ok, wrap(output_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def new(%Script{}, _amount), do: {:error, :invalid_amount}
  def new(_script, _amount), do: {:error, :invalid_script}

  @doc "Create a transaction output from raw script pubkey bytes and amount in satoshis."
  @spec from_script_bytes(binary(), non_neg_integer()) :: {:ok, t()} | {:error, atom()}
  def from_script_bytes(script_pubkey_bytes, amount) when is_binary(script_pubkey_bytes) do
    case Script.new(script_pubkey_bytes) do
      {:ok, script} -> new(script, amount)
      {:error, reason} -> {:error, reason}
    end
  end

  def from_script_bytes(_script_pubkey_bytes, _amount), do: {:error, :invalid_script_pubkey_bytes}

  @doc "Get the value of this transaction output in satoshis."
  @spec amount(t()) :: {:ok, integer()} | {:error, atom()}
  def amount(%__MODULE__{ref: ref}), do: Nif.nif_transaction_output_get_amount(ref)
  def amount(_), do: {:error, :invalid_transaction_output}

  @doc "Get the script pubkey resource from this transaction output."
  @spec script_pubkey(t()) :: {:ok, Script.t()} | {:error, atom()}
  def script_pubkey(%__MODULE__{ref: ref}) do
    case Nif.nif_transaction_output_get_script_pubkey(ref) do
      {:ok, script_ref} -> {:ok, Script.wrap(script_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def script_pubkey(_), do: {:error, :invalid_transaction_output}
end
