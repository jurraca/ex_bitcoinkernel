defmodule BitcoinKernel.Context do
  @moduledoc """
  Bitcoin kernel context — the root object for validation.

  A context holds chain parameters, callbacks, and internal state. It must be
  created before any chainstate manager.

  Use `new/1` for the common case, or `BitcoinKernel.Context.Options` when you
  need explicit configuration.
  """

  alias BitcoinKernel.{ChainParams, Nif}
  alias BitcoinKernel.Context.Options

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @type chain_type :: ChainParams.chain_type()

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc """
  Create a new context with default options for the given chain type.

  This is the simplest way to create a context.
  """
  @spec new(chain_type()) :: {:ok, t()} | {:error, atom()}
  def new(chain_type \\ :mainnet) do
    with {:ok, opts} <- Options.new(),
         {:ok, params} <- ChainParams.new(chain_type),
         :ok <- Options.set_chainparams(opts, params) do
      create(opts)
    end
  end

  @doc "Create a context from configured options."
  @spec create(Options.t()) :: {:ok, t()} | {:error, atom()}
  def create(%Options{} = opts) do
    case Nif.nif_context_create(Options.unwrap(opts)) do
      {:ok, ref} -> {:ok, wrap(ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def create(_), do: {:error, :invalid_context_options}

  @doc "Interrupt a running context, signaling validation to stop."
  @spec interrupt(t()) :: :ok | {:error, atom()}
  def interrupt(%__MODULE__{ref: ref}), do: Nif.nif_context_interrupt(ref)
  def interrupt(_), do: {:error, :invalid_context}
end
