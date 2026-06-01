defmodule BitcoinKernel.ConsensusParams do
  @moduledoc """
  Consensus parameters resource for a Bitcoin network.

  This is an opaque native handle used by functions such as
  `BitcoinKernel.Block.check/4`.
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
