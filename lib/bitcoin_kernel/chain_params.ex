defmodule BitcoinKernel.ChainParams do
  @moduledoc """
  Chain/network parameters resource.

  Chain parameters identify the Bitcoin network, such as mainnet, testnet,
  signet, or regtest. They can be used to configure `BitcoinKernel.Context`
  options and to obtain `BitcoinKernel.ConsensusParams` for context-free block
  checks.
  """

  alias BitcoinKernel.{ConsensusParams, Nif}

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @type chain_type :: :mainnet | :testnet | :testnet4 | :signet | :regtest

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create chain parameters for the given chain type."
  @spec new(chain_type()) :: {:ok, t()} | {:error, atom()}
  def new(chain_type) do
    case Nif.nif_chain_params_create(chain_type) do
      {:ok, ref} -> {:ok, wrap(ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Get consensus parameters for these chain parameters."
  @spec consensus_params(t()) :: {:ok, ConsensusParams.t()} | {:error, atom()}
  def consensus_params(%__MODULE__{ref: ref}) do
    case Nif.nif_chain_params_get_consensus_params(ref) do
      {:ok, consensus_params_ref} -> {:ok, ConsensusParams.wrap(consensus_params_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def consensus_params(_), do: {:error, :invalid_chain_params}
end
