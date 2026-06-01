defmodule BitcoinKernel.Transaction.Output do
  @moduledoc """
  Transaction output resource.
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
