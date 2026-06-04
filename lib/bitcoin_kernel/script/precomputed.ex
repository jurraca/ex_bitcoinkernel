defmodule BitcoinKernel.Script.Precomputed do
  @moduledoc """
  Precomputed transaction data resource for script verification.

  Precomputed data can be created once for a transaction and reused when
  verifying multiple inputs of that transaction.
  """

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref
end
