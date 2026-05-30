defmodule ExBitcoinkernel.Block do
  @moduledoc """
  Parse and inspect Bitcoin blocks.

  Blocks are created from raw serialized bytes and provide access to
  the block header, transactions, and block hash.

  ## Examples

      {:ok, block} = ExBitcoinkernel.Block.new(raw_block_bytes)
      {:ok, 1} = ExBitcoinkernel.Block.count_transactions(block)
      {:ok, header} = ExBitcoinkernel.Block.get_header(block)
  """

  alias ExBitcoinkernel.Nif

  @type t :: reference()

  @doc "Create a block from raw serialized bytes."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  defdelegate new(raw_bytes), to: Nif, as: :nif_block_create

  @doc "Serialize a block to bytes."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  defdelegate to_bytes(block), to: Nif, as: :nif_block_to_bytes

  @doc "Get the block hash as a resource reference."
  @spec get_hash(t()) :: {:ok, reference()} | {:error, atom()}
  defdelegate get_hash(block), to: Nif, as: :nif_block_get_hash

  @doc "Get the block hash as a 32-byte binary."
  @spec hash_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def hash_bytes(block) do
    with {:ok, hash_ref} <- Nif.nif_block_get_hash(block),
         {:ok, bytes} <- Nif.nif_block_hash_to_bytes(hash_ref) do
      {:ok, bytes}
    end
  end

  @doc "Get the block header as a resource."
  @spec get_header(t()) :: {:ok, reference()} | {:error, atom()}
  defdelegate get_header(block), to: Nif, as: :nif_block_get_header

  @doc "Count the number of transactions in the block."
  @spec count_transactions(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  defdelegate count_transactions(block), to: Nif, as: :nif_block_count_transactions

  @doc "Get a transaction at the given index."
  @spec get_transaction(t(), non_neg_integer()) :: {:ok, reference()} | {:error, atom()}
  defdelegate get_transaction(block, index), to: Nif, as: :nif_block_get_transaction_at

  @doc """
  Validate a block against consensus rules.

  Returns `:ok` if the block passes, or `{:error, reason}` if validation fails.
  Use `ExBitcoinkernel.BlockCheckFlags` for the flags parameter.
  """
  @spec check(t(), reference(), non_neg_integer(), reference()) :: :ok | {:error, atom()}
  defdelegate check(block, consensus_params, flags, validation_state),
    to: Nif,
    as: :nif_block_check
end
