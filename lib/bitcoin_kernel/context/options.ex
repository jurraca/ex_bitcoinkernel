defmodule BitcoinKernel.Context.Options do
  @moduledoc """
  Context options resource.

  Options are a builder/configuration resource used to create a
  `BitcoinKernel.Context`. They currently support chain parameters and provide
  a natural home for future notification and validation-interface callbacks.
  """

  alias BitcoinKernel.{ChainParams, Nif}

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create empty context options."
  @spec new() :: {:ok, t()} | {:error, atom()}
  def new do
    case Nif.nif_context_options_create() do
      {:ok, ref} -> {:ok, wrap(ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Set chain parameters on context options."
  @spec set_chainparams(t(), ChainParams.t()) :: :ok | {:error, atom()}
  def set_chainparams(%__MODULE__{ref: opts_ref}, %ChainParams{} = chain_params) do
    Nif.nif_context_options_set_chainparams(opts_ref, ChainParams.unwrap(chain_params))
  end

  def set_chainparams(%__MODULE__{}, _), do: {:error, :invalid_chain_params}
  def set_chainparams(_, _), do: {:error, :invalid_context_options}
end
