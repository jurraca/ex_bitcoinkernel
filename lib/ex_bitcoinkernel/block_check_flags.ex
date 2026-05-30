defmodule ExBitcoinkernel.BlockCheckFlags do
  @moduledoc """
  Block check flag constants.

  Control which checks are performed during block validation with `block_check/4`.

  ## Examples

      import Bitwise
      flags = BlockCheckFlags.pow() ||| BlockCheckFlags.merkle()
      # or simply:
      flags = BlockCheckFlags.all()
  """

  import Bitwise

  @doc "Base checks only (no PoW or Merkle)."
  def base, do: 0

  @doc "Verify proof-of-work."
  def pow, do: 1 <<< 0

  @doc "Verify merkle root."
  def merkle, do: 1 <<< 1

  @doc "All block checks (PoW + Merkle)."
  def all do
    pow() ||| merkle()
  end
end
