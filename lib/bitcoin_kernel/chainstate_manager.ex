defmodule BitcoinKernel.ChainstateManager do
  @moduledoc """
  Chainstate manager — the central object for block validation and chain traversal.

  The chainstate manager manages the block index, UTXO set, and chain state.
  It requires disk directories for block and chainstate storage.

  ## Examples

      alias BitcoinKernel.{Context, ChainstateManager}

      {:ok, ctx} = Context.new(:regtest)
      {:ok, chainman} = ChainstateManager.new(ctx, "/tmp/data", "/tmp/blocks")

      # Get chain info
      {:ok, chain} = ChainstateManager.active_chain(chainman)
      {:ok, height} = ChainstateManager.chain_height(chain)

      # Process a block
      {:ok, block} = BitcoinKernel.Block.new(raw_block_bytes)
      {:ok, :new} = ChainstateManager.process_block(chainman, block)
  """

  alias BitcoinKernel.{Block, Context, Nif}

  @type t :: reference()
  @type chain :: reference()

  @doc """
  Create a new chainstate manager.

  ## Parameters

  - `context` — A kernel context (from `BitcoinKernel.Context.new/1`)
  - `data_dir` — Path to the chainstate data directory
  - `blocks_dir` — Path to the blocks directory
  - `opts` — Keyword options:
    - `:worker_threads` — Number of script verification threads (default: system decides)

  ## Notes

  This is a heavy operation that loads the block index from disk.
  It runs on a dirty IO scheduler to avoid blocking the BEAM.
  """
  @spec new(Context.t(), String.t(), String.t(), keyword()) :: {:ok, t()} | {:error, atom()}
  def new(context, data_dir, blocks_dir, opts \\ [])

  def new(%Context{} = context, data_dir, blocks_dir, opts) do
    with {:ok, cm_opts} <-
           Nif.nif_chainstate_manager_options_create(
             Context.unwrap(context),
             data_dir,
             blocks_dir
           ),
         :ok <- maybe_set_worker_threads(cm_opts, opts),
         {:ok, chainman} <- Nif.nif_chainstate_manager_create(cm_opts) do
      {:ok, chainman}
    end
  end

  def new(_context, _data_dir, _blocks_dir, _opts), do: {:error, :invalid_context}

  defp maybe_set_worker_threads(cm_opts, opts) do
    case Keyword.get(opts, :worker_threads) do
      nil -> :ok
      n when is_integer(n) -> Nif.nif_chainstate_manager_options_set_worker_threads(cm_opts, n)
    end
  end

  @doc "Get the active chain (for height queries and iteration)."
  @spec active_chain(t()) :: {:ok, chain()} | {:error, atom()}
  defdelegate active_chain(chainman), to: Nif, as: :nif_chainstate_manager_get_active_chain

  @doc "Get the best (tip) block tree entry."
  @spec best_entry(t()) :: {:ok, reference()} | {:error, atom()}
  defdelegate best_entry(chainman), to: Nif, as: :nif_chainstate_manager_get_best_entry

  @doc """
  Process a block through the validation pipeline.

  Returns `{:ok, :new}` if it's a new valid block, `{:ok, :duplicate}` if
  already known, or `{:error, :block_rejected}` if invalid.

  This runs on a dirty IO scheduler.
  """
  @spec process_block(t(), Block.t()) :: {:ok, :new | :duplicate} | {:error, atom()}
  def process_block(chainman, %Block{} = block) do
    Nif.nif_chainstate_manager_process_block(chainman, Block.unwrap(block))
  end

  def process_block(_chainman, _block), do: {:error, :invalid_block}

  @doc "Read a block's full data from disk by its block tree entry."
  @spec read_block(t(), reference()) :: {:ok, Block.t()} | {:error, atom()}
  def read_block(chainman, entry) do
    case Nif.nif_chainstate_manager_read_block(chainman, entry) do
      {:ok, block_ref} -> {:ok, Block.wrap(block_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Get the height of the active chain."
  @spec chain_height(chain()) :: {:ok, integer()} | {:error, atom()}
  defdelegate chain_height(chain), to: Nif, as: :nif_chain_get_height

  @doc "Get a block tree entry at the given height."
  @spec chain_entry_at(chain(), integer()) :: {:ok, reference()} | {:error, atom()}
  defdelegate chain_entry_at(chain, height), to: Nif, as: :nif_chain_get_by_height

  @doc "Get the height of a block tree entry."
  @spec entry_height(reference()) :: {:ok, integer()} | {:error, atom()}
  defdelegate entry_height(entry), to: Nif, as: :nif_block_tree_entry_get_height

  @doc "Get the block hash of a block tree entry (as a 32-byte binary)."
  @spec entry_hash_bytes(reference()) :: {:ok, binary()} | {:error, atom()}
  def entry_hash_bytes(entry) do
    with {:ok, hash_ref} <- Nif.nif_block_tree_entry_get_block_hash(entry),
         {:ok, bytes} <- Nif.nif_block_hash_to_bytes(hash_ref) do
      {:ok, bytes}
    end
  end
end
