defmodule BitcoinKernel.Transaction.Input do
  @moduledoc """
  Transaction input resource.
  """

  alias BitcoinKernel.Nif
  alias BitcoinKernel.Transaction.Outpoint

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Get the previous outpoint referenced by this transaction input."
  @spec outpoint(t()) :: {:ok, Outpoint.t()} | {:error, atom()}
  def outpoint(%__MODULE__{ref: ref}) do
    with {:ok, outpoint_ref} <- Nif.nif_transaction_input_get_outpoint(ref) do
      {:ok, Outpoint.wrap(outpoint_ref)}
    end
  end

  def outpoint(_), do: {:error, :invalid_transaction_input}

  @doc "Get the sequence number from this transaction input."
  @spec sequence(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  def sequence(%__MODULE__{ref: ref}), do: Nif.nif_transaction_input_get_sequence(ref)
  def sequence(_), do: {:error, :invalid_transaction_input}
end
