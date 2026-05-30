defmodule ExBitcoinkernel.ScriptFlags do
  @moduledoc """
  Script verification flag constants.

  These control which consensus rules are enforced during script verification.
  They can be combined with `Bitwise.bor/2` or the `|||` operator.

  ## Common Combinations

  - `all()` — All rules including Taproot (current consensus)
  - `all_pre_taproot()` — All rules except Taproot (for pre-Taproot blocks)

  ## Examples

      import Bitwise
      flags = ScriptFlags.p2sh() ||| ScriptFlags.witness() ||| ScriptFlags.taproot()
  """

  import Bitwise

  @doc "No verification flags."
  def none, do: 0

  @doc "Validate Pay-to-Script-Hash (BIP 16)."
  def p2sh, do: 1 <<< 0

  @doc "Require strict DER encoding for ECDSA signatures (BIP 66)."
  def dersig, do: 1 <<< 2

  @doc "Require the dummy element in OP_CHECKMULTISIG to be empty (BIP 147)."
  def nulldummy, do: 1 <<< 4

  @doc "Enable OP_CHECKLOCKTIMEVERIFY (BIP 65)."
  def checklocktimeverify, do: 1 <<< 9

  @doc "Enable OP_CHECKSEQUENCEVERIFY (BIP 112)."
  def checksequenceverify, do: 1 <<< 10

  @doc "Validate Segregated Witness programs (BIP 141/143)."
  def witness, do: 1 <<< 11

  @doc "Validate Taproot spends (BIP 341/342). Requires spent outputs."
  def taproot, do: 1 <<< 17

  @doc "All consensus rules including Taproot."
  def all do
    p2sh() ||| dersig() ||| nulldummy() ||| checklocktimeverify() |||
      checksequenceverify() ||| witness() ||| taproot()
  end

  @doc "All consensus rules except Taproot."
  def all_pre_taproot do
    p2sh() ||| dersig() ||| nulldummy() ||| checklocktimeverify() |||
      checksequenceverify() ||| witness()
  end
end
