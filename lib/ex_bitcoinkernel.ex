defmodule ExBitcoinkernel do
  @moduledoc """
  Elixir bindings to Bitcoin Core's libbitcoinkernel consensus engine.

  This library provides NIF bindings for validating Bitcoin blocks, verifying
  scripts, and traversing the blockchain using the same consensus code as
  Bitcoin Core.

  ## Quick Start

      # Create a context for regtest
      {:ok, ctx} = ExBitcoinkernel.Context.new(:regtest)

      # Parse a raw transaction
      {:ok, tx} = ExBitcoinkernel.Transaction.new(raw_tx_bytes)

      # Verify a script
      :ok = ExBitcoinkernel.Script.verify(script, amount, tx, spent_outputs, 0)
  """

    alias ExBitcoinkernel.{Block, Context, ChainstateManager, Transaction, Script}

    @doc"""
      Takes a previous tx, the spending tx, and the ouput index of the spending tx.
    """
    def verify(prev_tx_bytes, spending_tx_bytes, vout_index) do
      # The transaction being SPENT (the one with the locking script)
      {:ok, prev_tx} = Transaction.new(prev_tx_bytes)
      {:ok, prev_out} = Transaction.get_output(prev_tx, vout_index)
      {:ok, script} = Transaction.output_script_pubkey(prev_out)
      {:ok, amount} = Transaction.output_value(prev_out)
      
      # The transaction doing the SPENDING (the one with the unlocking script/witness)
      {:ok, spending_tx} = Transaction.new(spending_tx_bytes)
      
      # Verify: does spending_tx's input 0 satisfy prev_out's script?
      Script.verify(script, amount, spending_tx, [prev_out], 0)
  end

  def get_chainman(datadir \\ "/home/user/blockdata", blocksdir \\ "/home/user/blockdata/blocks") do
    with {:ok, ctx} <- Context.new(),
      {:ok, chainman} <- ChainstateManager.new(ctx, datadir, blocksdir) do
      {:ok, chainman} 
    end
  end

  def get_chain(chainman), do: ChainstateManager.active_chain(chainman)

  def get_block(chainman, chain, block_height) when is_integer(block_height) do
    case ChainstateManager.chain_entry_at(chain, block_height) do
      {:ok, entry} -> ChainstateManager.read_block(chainman, entry)  
      {:error, reason} -> {:error, reason}
    end
  end

  def get_block(_chainman, _chain, block_height) do
    {:error, "block height must be an integer, got #{block_height}"}
  end

  def get_tx(block, index) when is_integer(index), do: Block.get_transaction(block, index)
  def get_tx(_block, index), do: {:error, "index must be an integer, got #{index}"}

  def get_output_script_bytes(output) do
    case Transaction.output_script_pubkey(output) do
      {:ok, output_script_pubkey} -> Script.to_bytes(output_script_pubkey)
      {:error, reason} -> {:error, reason}
    end
  end
end
