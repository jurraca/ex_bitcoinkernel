defmodule BitcoinKernel.BlockValidationState do
  @moduledoc """
  Block validation state resource.

  This resource records the validation mode and block validation result from
  block checks performed by libbitcoinkernel.
  """

  alias BitcoinKernel.Nif

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @type mode :: :valid | :invalid | :internal_error | :unknown

  @type result ::
          :unset
          | :consensus
          | :cached_invalid
          | :invalid_header
          | :mutated
          | :missing_prev
          | :invalid_prev
          | :time_future
          | :header_low_work
          | :unknown

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create a block validation state resource."
  @spec new() :: {:ok, t()} | {:error, atom()}
  def new do
    case Nif.nif_block_validation_state_create() do
      {:ok, ref} -> {:ok, wrap(ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Get the validation mode recorded in this state."
  @spec mode(t()) :: {:ok, mode()} | {:error, atom()}
  def mode(%__MODULE__{ref: ref}), do: Nif.nif_block_validation_state_get_mode(ref)
  def mode(_), do: {:error, :invalid_block_validation_state}

  @doc "Get the block validation result recorded in this state."
  @spec result(t()) :: {:ok, result()} | {:error, atom()}
  def result(%__MODULE__{ref: ref}), do: Nif.nif_block_validation_state_get_result(ref)
  def result(_), do: {:error, :invalid_block_validation_state}
end
