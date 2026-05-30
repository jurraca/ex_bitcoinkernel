defmodule ExBitcoinkernel.Context do
  @moduledoc """
  Bitcoin kernel context — the root object for validation.

  A context holds chain parameters, callbacks, and internal state.
  It must be created before any chainstate manager.

  ## Examples

      {:ok, ctx} = ExBitcoinkernel.Context.new(:regtest)

      # Or with explicit options:
      {:ok, opts} = ExBitcoinkernel.Context.options_create()
      {:ok, params} = ExBitcoinkernel.Context.chain_params(:mainnet)
      :ok = ExBitcoinkernel.Context.options_set_chainparams(opts, params)
      {:ok, ctx} = ExBitcoinkernel.Context.create(opts)
  """

  alias ExBitcoinkernel.Nif

  @type chain_type :: :mainnet | :testnet | :testnet4 | :signet | :regtest
  @type t :: reference()

  @doc """
  Create a new context with default options for the given chain type.

  This is the simplest way to create a context.
  """
  @spec new(chain_type()) :: {:ok, t()} | {:error, atom()}
  def new(chain_type \\ :mainnet) do
    with {:ok, opts} <- Nif.nif_context_options_create(),
         {:ok, params} <- Nif.nif_chain_params_create(chain_type),
         :ok <- Nif.nif_context_options_set_chainparams(opts, params),
         {:ok, ctx} <- Nif.nif_context_create(opts) do
      {:ok, ctx}
    end
  end

  @doc "Create empty context options."
  @spec options_create() :: {:ok, reference()} | {:error, atom()}
  defdelegate options_create(), to: Nif, as: :nif_context_options_create

  @doc "Create chain parameters for the given chain type."
  @spec chain_params(chain_type()) :: {:ok, reference()} | {:error, atom()}
  def chain_params(chain_type), do: Nif.nif_chain_params_create(chain_type)

  @doc "Set chain parameters on context options."
  @spec options_set_chainparams(reference(), reference()) :: :ok | {:error, atom()}
  defdelegate options_set_chainparams(opts, params), to: Nif, as: :nif_context_options_set_chainparams

  @doc "Create a context from configured options."
  @spec create(reference()) :: {:ok, t()} | {:error, atom()}
  defdelegate create(opts), to: Nif, as: :nif_context_create

  @doc "Interrupt a running context (signals validation to stop)."
  @spec interrupt(t()) :: :ok | {:error, atom()}
  defdelegate interrupt(ctx), to: Nif, as: :nif_context_interrupt

  @doc "Get consensus parameters from chain parameters."
  @spec consensus_params(reference()) :: {:ok, reference()} | {:error, atom()}
  defdelegate consensus_params(chain_params), to: Nif, as: :nif_chain_params_get_consensus_params
end
