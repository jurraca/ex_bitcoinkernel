defmodule BitcoinKernel.Block do
  @moduledoc """
  Parse and inspect Bitcoin blocks.

  Blocks are created from raw serialized bytes and provide access to the block
  header, transactions, and block hash.

  This module exposes a typed Elixir wrapper around a native libbitcoinkernel
  block resource. The block remains owned by the NIF layer; use `to_bytes/1`
  when you need the serialized block bytes.
  """

  alias BitcoinKernel.Nif
  alias BitcoinKernel.{BlockValidationState, ConsensusParams, Transaction}
  alias BitcoinKernel.Block.{Hash, Header}

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create a block from raw serialized bytes."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  def new(raw_bytes) when is_binary(raw_bytes) do
    case Nif.nif_block_create(raw_bytes) do
      {:ok, ref} -> {:ok, wrap(ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def new(_), do: {:error, :invalid_block_bytes}

  @doc "Serialize a block to bytes."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def to_bytes(%__MODULE__{ref: ref}), do: Nif.nif_block_to_bytes(ref)
  def to_bytes(_), do: {:error, :invalid_block}

  @doc "Get the block hash."
  @spec hash(t()) :: {:ok, Hash.t()} | {:error, atom()}
  def hash(%__MODULE__{ref: ref}) do
    case Nif.nif_block_get_hash(ref) do
      {:ok, hash_ref} -> {:ok, Hash.wrap(hash_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def hash(_), do: {:error, :invalid_block}

  @doc "Get the block hash as a raw 32-byte binary."
  @spec hash_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def hash_bytes(block) do
    case hash(block) do
      {:ok, hash} -> Hash.to_bytes(hash)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Get the block hash as user-facing Bitcoin display hex."
  @spec hash_hex(t()) :: {:ok, String.t()} | {:error, atom()}
  def hash_hex(block) do
    case hash(block) do
      {:ok, hash} -> Hash.to_hex(hash)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Get the block header."
  @spec header(t()) :: {:ok, Header.t()} | {:error, atom()}
  def header(%__MODULE__{ref: ref}) do
    case Nif.nif_block_get_header(ref) do
      {:ok, header_ref} -> {:ok, Header.wrap(header_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def header(_), do: {:error, :invalid_block}

  @doc "Count the number of transactions in the block."
  @spec count_transactions(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  def count_transactions(%__MODULE__{ref: ref}), do: Nif.nif_block_count_transactions(ref)
  def count_transactions(_), do: {:error, :invalid_block}

  @doc "Get a transaction at the given index."
  @spec transaction(t(), non_neg_integer()) :: {:ok, Transaction.t()} | {:error, atom()}
  def transaction(%__MODULE__{ref: ref}, index) when is_integer(index) and index >= 0 do
    case Nif.nif_block_get_transaction_at(ref, index) do
      {:ok, tx_ref} -> {:ok, Transaction.wrap(tx_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def transaction(%__MODULE__{}, _), do: {:error, :invalid_transaction_index}
  def transaction(_, _), do: {:error, :invalid_block}

  @doc """
  Validate a block against consensus rules.

  Returns `:ok` if the block passes, or `{:error, reason}` if validation fails.
  Use `BitcoinKernel.BlockCheckFlags` for the flags parameter.
  """
  @spec check(t(), ConsensusParams.t(), non_neg_integer(), BlockValidationState.t()) ::
          :ok | {:error, atom()}
  def check(
        %__MODULE__{ref: block_ref},
        %ConsensusParams{} = consensus_params,
        flags,
        %BlockValidationState{} = state
      ) do
    Nif.nif_block_check(
      block_ref,
      ConsensusParams.unwrap(consensus_params),
      flags,
      BlockValidationState.unwrap(state)
    )
  end

  def check(%__MODULE__{}, _consensus_params, _flags, %BlockValidationState{}),
    do: {:error, :invalid_consensus_params}

  def check(%__MODULE__{}, %ConsensusParams{}, _flags, _validation_state),
    do: {:error, :invalid_block_validation_state}

  def check(%__MODULE__{}, _consensus_params, _flags, _validation_state),
    do: {:error, :invalid_consensus_params}

  def check(_, _consensus_params, _flags, _validation_state), do: {:error, :invalid_block}
end
