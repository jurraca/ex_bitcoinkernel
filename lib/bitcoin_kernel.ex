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
      {:ok, chain} = ExBitcoinKernel.get_chain(chainman)

      # Get a block, passing the chain manager and the chain object
      {:ok, block} = ExBitcoinKernel.get_block(chainman, chain, 900_001)
      {:ok, block_bytes} = ExBitcoinKernel.Block.to_bytes(block)

      # Parse a raw transaction
      {:ok, tx} = BitcoinKernel.Transaction.new(raw_tx_bytes)

      # Verify a script
      :ok = BitcoinKernel.Script.verify(script, amount, tx, spent_outputs, 0)
  """

    @type t :: reference()

    alias BitcoinKernel.{Block, Context, ChainstateManager, Transaction, Script}

    @doc"""
      Takes a previous tx, the spending tx, and the ouput indexes of the input and spending txs.
    Returns whether script execution succeeded or not.
    """
    @spec verify(binary(), non_neg_integer(), binary(), non_neg_integer()) :: :ok | {:error, atom()}
    def verify(prev_tx_bytes, vout_index, spending_tx_bytes, spend_input_index) do
      # The transaction being SPENT (the one with the locking script)
      {:ok, prev_tx} = Transaction.new(prev_tx_bytes)
      {:ok, prev_out} = Transaction.get_output(prev_tx, vout_index)
      {:ok, script} = Transaction.output_script_pubkey(prev_out)
      {:ok, amount} = Transaction.output_value(prev_out)
      
      # The transaction doing the SPENDING (the one with the unlocking script/witness)
      {:ok, spending_tx} = Transaction.new(spending_tx_bytes)
      
      Script.verify(script, amount, spending_tx, [prev_out], spend_input_index)
  end

  @spec get_chainman(String.t(), String.t(), atom()) :: {:ok, t()} | {:error, atom()}
  def get_chainman(datadir, blocksdir, network \\ :mainnet) do
    with {:ok, ctx} <- Context.new(network),
      {:ok, chainman} <- ChainstateManager.new(ctx, datadir, blocksdir) do
      {:ok, chainman} 
    end
  end

  @spec get_chain(t()) :: {:ok, t()} | {:error, atom()}
  def get_chain(chainman), do: ChainstateManager.active_chain(chainman)

  @spec get_block(t(), t(), non_neg_integer()) :: {:ok, t()} | {:error, atom()}
  def get_block(chainman, chain, block_height) when is_integer(block_height) do
    case ChainstateManager.chain_entry_at(chain, block_height) do
      {:ok, entry} -> ChainstateManager.read_block(chainman, entry)  
      {:error, reason} -> {:error, reason}
    end
  end

  def get_block(_chainman, _chain, _block_height) do
    {:error, :invalid_block_height}
  end

  @spec get_tx(t(), non_neg_integer()) :: {:ok, t()} | {:error, atom()}
  def get_tx(block, index) when is_integer(index), do: Block.get_transaction(block, index)
  def get_tx(_block, _index), do: {:error, :invalid_tx_index}

  @spec get_output_script_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def get_output_script_bytes(output) do
    case Transaction.output_script_pubkey(output) do
      {:ok, output_script_pubkey} -> Script.to_bytes(output_script_pubkey)
      {:error, reason} -> {:error, reason}
    end
  end
end
