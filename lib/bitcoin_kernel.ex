defmodule BitcoinKernel do
  @moduledoc """
  Elixir bindings to Bitcoin Core's libbitcoinkernel API.

  This library provides NIF bindings for validating Bitcoin blocks, verifying
  scripts, and traversing the blockchain using the same consensus code as
  Bitcoin Core.

  Being NIFs to C++ values, they usually return _references_, not pure values.
  Most modules (`Block`, `Transaction`, etc) expose a `to_bytes` function to get the actual value.

  ## Quick Start

      # Create a chain manager for mainnet 
      {:ok, chainman} = BitcoinKernel.get_chainman("/path/to/datadir", "/path/to/blocksdir", :mainnet)

      # Get a chain object
      {:ok, chain} = BitcoinKernel.get_chain(chainman)

      # Get a block, passing the chain manager and the chain object
      {:ok, block} = BitcoinKernel.get_block(chainman, chain, 900_001)
      {:ok, block_bytes} = BitcoinKernel.Block.to_bytes(block)

      # Parse a raw transaction
      {:ok, tx} = BitcoinKernel.Transaction.new(raw_tx_bytes)

      # Verify a script
      :ok = BitcoinKernel.Script.verify(script, amount, tx, spent_outputs, 0)
  """

  alias BitcoinKernel.{Block, Chain, ChainstateManager, Context, Script, Transaction}

  @doc """
  Verify that a transaction input spends a previous transaction output.

  This checks that input `spend_input_index` of `spending_tx_bytes` references
  output `vout_index` of `prev_tx_bytes`, then verifies that the input satisfies
  the previous output's script.

  This is script/spend verification, not full chain-context consensus validation:
  it does not prove the previous output exists in the active UTXO set, is unspent,
  or is mature.
  """
  @spec verify(binary(), non_neg_integer(), binary(), non_neg_integer()) :: :ok | {:error, atom()}
  def verify(prev_tx_bytes, vout_index, spending_tx_bytes, spend_input_index)
      when is_integer(vout_index) and vout_index >= 0 and is_integer(spend_input_index) and
             spend_input_index >= 0 do
    with {:ok, prev_tx} <- Transaction.new(prev_tx_bytes),
         {:ok, spending_tx} <- Transaction.new(spending_tx_bytes),
         {:ok, true} <-
           input_references_prevout?(spending_tx, spend_input_index, prev_tx, vout_index),
         {:ok, prev_out} <- Transaction.output(prev_tx, vout_index),
         {:ok, script} <- Transaction.Output.script_pubkey(prev_out),
         {:ok, amount} <- Transaction.Output.amount(prev_out) do
      Script.verify(script, amount, spending_tx, [prev_out], spend_input_index)
    else
      {:ok, false} -> {:error, :outpoint_mismatch}
      other -> other
    end
  end

  def verify(_prev_tx_bytes, _vout_index, _spending_tx_bytes, _spend_input_index) do
    {:error, :invalid_index}
  end

  defp input_references_prevout?(spending_tx, input_index, prev_tx, prev_vout) do
    with {:ok, input} <- Transaction.input(spending_tx, input_index),
         {:ok, outpoint} <- Transaction.Input.outpoint(input),
         {:ok, outpoint_txid} <- Transaction.Outpoint.txid(outpoint),
         {:ok, outpoint_vout} <- Transaction.Outpoint.index(outpoint),
         {:ok, prev_txid} <- Transaction.txid(prev_tx),
         {:ok, txids_equal?} <- txid_equals(outpoint_txid, prev_txid) do
      {:ok, txids_equal? and outpoint_vout == prev_vout}
    end
  end

  defp txid_equals(txid1, txid2) do
    case Transaction.Txid.equals?(txid1, txid2) do
      value when is_boolean(value) -> {:ok, value}
      {:error, reason} -> {:error, reason}
    end
  end

  @doc """
  Create a chainstate manager for the given Bitcoin network and data directories.

  `datadir` should point at the Bitcoin Core data directory containing chainstate
  and block index data. `blocksdir` should point at the blocks directory.

  The chainstate manager opens the underlying databases directly, so the same
  datadir generally cannot be used concurrently by a running `bitcoind` process.

  `network` may be one of `:mainnet`, `:testnet`, `:testnet4`, `:signet`, or
  `:regtest`.
  """
  @spec get_chainman(String.t(), String.t(), Context.chain_type()) ::
          {:ok, ChainstateManager.t()} | {:error, atom()}
  def get_chainman(datadir, blocksdir, network \\ :mainnet) do
    with {:ok, ctx} <- Context.new(network),
         {:ok, chainman} <- ChainstateManager.new(ctx, datadir, blocksdir) do
      {:ok, chainman}
    end
  end

  @doc """
  Get the active chain resource from a chainstate manager.

  The returned chain can be used with `get_block/3` or lower-level
  `BitcoinKernel.Chain` traversal functions.
  """
  @spec get_chain(ChainstateManager.t()) :: {:ok, Chain.t()} | {:error, atom()}
  def get_chain(chainman), do: ChainstateManager.active_chain(chainman)

  @doc """
  Read a block at `block_height` from disk using a chainstate manager and chain.

  This first resolves the block tree entry at the requested height from `chain`,
  then asks `chainman` to read the corresponding full block data.

  Returns `{:error, :invalid_block_height}` if `block_height` is not an integer.
  """
  @spec get_block(ChainstateManager.t(), Chain.t(), non_neg_integer()) ::
          {:ok, Block.t()} | {:error, atom()}
  def get_block(chainman, chain, block_height)
      when is_integer(block_height) and block_height >= 0 do
    case Chain.entry_at(chain, block_height) do
      {:ok, entry} -> ChainstateManager.read_block(chainman, entry)
      {:error, reason} -> {:error, reason}
    end
  end

  def get_block(_chainman, _chain, _block_height) do
    {:error, :invalid_block_height}
  end

  @doc """
  Get the transaction at `index` from a block resource.

  Returns `{:error, :invalid_tx_index}` if `index` is not an integer. If the
  index is an integer but outside the block's transaction range, the underlying
  NIF returns `{:error, :index_out_of_bounds}`.
  """
  @spec get_tx(Block.t(), non_neg_integer()) :: {:ok, Transaction.t()} | {:error, atom()}
  def get_tx(block, index) when is_integer(index), do: Block.transaction(block, index)
  def get_tx(_block, _index), do: {:error, :invalid_tx_index}

  @doc """
  Serialize the script pubkey from a transaction output resource.

  This is a convenience wrapper around `BitcoinKernel.Transaction.Output.script_pubkey/1` followed by
  `BitcoinKernel.Script.to_bytes/1`.
  """
  @spec get_output_script_bytes(Transaction.Output.t()) :: {:ok, binary()} | {:error, atom()}
  def get_output_script_bytes(output) do
    case Transaction.Output.script_pubkey(output) do
      {:ok, output_script_pubkey} -> Script.to_bytes(output_script_pubkey)
      {:error, reason} -> {:error, reason}
    end
  end
end
