defmodule BitcoinKernel.ChainstateManager do
  @moduledoc """
  Chainstate manager — the central object for block validation and chain traversal.

  The chainstate manager manages the block index, UTXO set, and chain state.
  It requires disk directories for block and chainstate storage.

  ## Examples

      alias BitcoinKernel.{Chain, ChainstateManager, Context}

      {:ok, ctx} = Context.new(:regtest)
      {:ok, chainman} = ChainstateManager.new(ctx, "/tmp/data", "/tmp/blocks")

      # Get chain info
      {:ok, chain} = ChainstateManager.active_chain(chainman)
      {:ok, height} = Chain.height(chain)

      # Process a block
      {:ok, block} = BitcoinKernel.Block.new(raw_block_bytes)
      {:ok, :new} = ChainstateManager.process_block(chainman, block)
  """

  alias BitcoinKernel.{Block, BlockTreeEntry, Chain, Context, Nif}

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc """
  Create a new chainstate manager.

  ## Parameters

  - `context` — A kernel context from `BitcoinKernel.Context.new/1`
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
         {:ok, chainman_ref} <- Nif.nif_chainstate_manager_create(cm_opts) do
      {:ok, wrap(chainman_ref)}
    end
  end

  def new(_context, _data_dir, _blocks_dir, _opts), do: {:error, :invalid_context}

  defp maybe_set_worker_threads(cm_opts, opts) do
    case Keyword.get(opts, :worker_threads) do
      nil ->
        :ok

      n when is_integer(n) and n >= 0 ->
        Nif.nif_chainstate_manager_options_set_worker_threads(cm_opts, n)

      _ ->
        {:error, :invalid_worker_threads}
    end
  end

  @doc "Get the active chain."
  @spec active_chain(t()) :: {:ok, Chain.t()} | {:error, atom()}
  def active_chain(%__MODULE__{ref: ref}) do
    case Nif.nif_chainstate_manager_get_active_chain(ref) do
      {:ok, chain_ref} -> {:ok, Chain.wrap(chain_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def active_chain(_), do: {:error, :invalid_chainstate_manager}

  @doc "Get the best/tip block tree entry."
  @spec best_entry(t()) :: {:ok, BlockTreeEntry.t()} | {:error, atom()}
  def best_entry(%__MODULE__{ref: ref}) do
    case Nif.nif_chainstate_manager_get_best_entry(ref) do
      {:ok, entry_ref} -> {:ok, BlockTreeEntry.wrap(entry_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def best_entry(_), do: {:error, :invalid_chainstate_manager}

  @doc """
  Process a block through the validation pipeline.

  Returns `{:ok, :new}` if it's a new valid block, `{:ok, :duplicate}` if
  already known, or `{:error, :block_rejected}` if invalid.

  This runs on a dirty IO scheduler.
  """
  @spec process_block(t(), Block.t()) :: {:ok, :new | :duplicate} | {:error, atom()}
  def process_block(%__MODULE__{ref: chainman_ref}, %Block{} = block) do
    Nif.nif_chainstate_manager_process_block(chainman_ref, Block.unwrap(block))
  end

  def process_block(%__MODULE__{}, _block), do: {:error, :invalid_block}
  def process_block(_chainman, _block), do: {:error, :invalid_chainstate_manager}

  @doc "Read a block's full data from disk by its block tree entry."
  @spec read_block(t(), BlockTreeEntry.t()) :: {:ok, Block.t()} | {:error, atom()}
  def read_block(%__MODULE__{ref: chainman_ref}, %BlockTreeEntry{} = entry) do
    case Nif.nif_chainstate_manager_read_block(chainman_ref, BlockTreeEntry.unwrap(entry)) do
      {:ok, block_ref} -> {:ok, Block.wrap(block_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def read_block(%__MODULE__{}, _entry), do: {:error, :invalid_block_tree_entry}
  def read_block(_chainman, _entry), do: {:error, :invalid_chainstate_manager}
end
