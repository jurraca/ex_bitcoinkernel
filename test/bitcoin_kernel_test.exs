defmodule BitcoinKernelTest do
  use ExUnit.Case, async: true

  alias BitcoinKernel.{
    Block,
    BlockCheckFlags,
    BlockHeader,
    Context,
    Nif,
    Script,
    ScriptFlags,
    Transaction
  }

  # Bitcoin mainnet genesis block (raw hex)
  @genesis_hex "0100000000000000000000000000000000000000000000000000000000000000000000003ba3edfd7a7b12b27ac72c3e67768f617fc81bc3888a51323a9fb8aa4b1e5e4a29ab5f49ffff001d1dac2b7c0101000000010000000000000000000000000000000000000000000000000000000000000000ffffffff4d04ffff001d0104455468652054696d65732030332f4a616e2f32303039204368616e63656c6c6f72206f6e206272696e6b206f66207365636f6e64206261696c6f757420666f722062616e6b73ffffffff0100f2052a0100000043410496b538e853519c726a2c91e61ec11600ae1390813a627c66fb8be7947be63c52da7589379515d4e0a604f8141781e62294721166bf621e73a82cbf2342c858eeac00000000"

  defp genesis_bytes, do: Base.decode16!(@genesis_hex, case: :lower)

  describe "Context" do
    test "creates context with each chain type" do
      for chain_type <- [:mainnet, :testnet, :testnet4, :signet, :regtest] do
        assert {:ok, _ctx} = Context.new(chain_type)
      end
    end

    test "rejects invalid chain type" do
      assert {:error, :invalid_chain_type} = Context.new(:invalid)
    end

    test "creates context with explicit options" do
      {:ok, opts} = Context.options_create()
      {:ok, params} = Context.chain_params(:regtest)
      :ok = Context.options_set_chainparams(opts, params)
      assert {:ok, _ctx} = Context.create(opts)
    end

    test "interrupt context" do
      {:ok, ctx} = Context.new(:regtest)
      assert :ok = Context.interrupt(ctx)
    end

    test "get consensus params" do
      {:ok, params} = Context.chain_params(:mainnet)
      assert {:ok, _cp} = Context.consensus_params(params)
    end
  end

  describe "Block" do
    test "creates from raw bytes" do
      assert {:ok, _block} = Block.new(genesis_bytes())
    end

    test "rejects invalid bytes" do
      assert {:error, :invalid_block} = Block.new(<<0, 1, 2, 3>>)
    end

    test "roundtrip serialization" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, bytes} = Block.to_bytes(block)
      assert bytes == genesis_bytes()
    end

    test "get block hash" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, hash} = Block.hash_bytes(block)
      assert byte_size(hash) == 32
      # Genesis hash in internal byte order (little-endian)
      assert hash ==
               Base.decode16!("6fe28c0ab6f1b372c1a6a246ae63f74f931e8365e15a089c68d6190000000000",
                 case: :lower
               )
    end

    test "get header" do
      {:ok, block} = Block.new(genesis_bytes())
      assert {:ok, _header} = Block.get_header(block)
    end

    test "count transactions" do
      {:ok, block} = Block.new(genesis_bytes())
      assert {:ok, 1} = Block.count_transactions(block)
    end

    test "get transaction at index" do
      {:ok, block} = Block.new(genesis_bytes())
      assert {:ok, _tx} = Block.get_transaction(block, 0)
    end

    test "get transaction at invalid index" do
      {:ok, block} = Block.new(genesis_bytes())
      assert {:error, :index_out_of_bounds} = Block.get_transaction(block, 99)
    end
  end

  describe "BlockHeader" do
    test "creates from raw bytes" do
      # First 80 bytes of genesis block
      header_bytes = binary_part(genesis_bytes(), 0, 80)
      assert {:ok, _header} = BlockHeader.new(header_bytes)
    end

    test "genesis block header fields" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, header} = Block.get_header(block)

      assert {:ok, 1} = BlockHeader.version(header)
      assert {:ok, 1_231_006_505} = BlockHeader.timestamp(header)
      assert {:ok, 2_083_236_893} = BlockHeader.nonce(header)
      assert {:ok, 486_604_799} = BlockHeader.bits(header)
    end

    test "header to bytes is 80 bytes" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, header} = Block.get_header(block)
      {:ok, bytes} = BlockHeader.to_bytes(header)
      assert byte_size(bytes) == 80
    end

    test "header hash matches block hash" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, header} = Block.get_header(block)
      {:ok, block_hash} = Block.hash_bytes(block)
      {:ok, header_hash} = BlockHeader.hash_bytes(header)
      assert block_hash == header_hash
    end

    test "prev hash of genesis is all zeros" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, header} = Block.get_header(block)
      {:ok, prev_hash} = BlockHeader.get_prev_hash(header)
      {:ok, prev_bytes} = Nif.nif_block_hash_to_bytes(prev_hash)
      assert prev_bytes == <<0::256>>
    end
  end

  describe "Transaction" do
    test "parse genesis coinbase" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.get_transaction(block, 0)

      assert {:ok, 1} = Transaction.count_inputs(tx)
      assert {:ok, 1} = Transaction.count_outputs(tx)
      assert {:ok, 0} = Transaction.locktime(tx)
    end

    test "txid is 32 bytes" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.get_transaction(block, 0)
      {:ok, txid} = Transaction.txid_bytes(tx)
      assert byte_size(txid) == 32
    end

    test "roundtrip serialization" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.get_transaction(block, 0)
      {:ok, bytes} = Transaction.to_bytes(tx)
      {:ok, tx2} = Transaction.new(bytes)
      {:ok, txid1} = Transaction.txid_bytes(tx)
      {:ok, txid2} = Transaction.txid_bytes(tx2)
      assert txid1 == txid2
    end

    test "get output value" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.get_transaction(block, 0)
      {:ok, output} = Transaction.get_output(tx, 0)
      assert {:ok, 5_000_000_000} = Transaction.output_value(output)
    end

    test "get script pubkey" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.get_transaction(block, 0)
      {:ok, output} = Transaction.get_output(tx, 0)
      {:ok, spk} = Transaction.output_script_pubkey(output)
      {:ok, spk_bytes} = Script.to_bytes(spk)
      # Genesis coinbase output is a P2PK script (65-byte pubkey)
      assert byte_size(spk_bytes) == 67
    end

    test "invalid raw bytes" do
      assert {:error, :invalid_transaction} = Transaction.new(<<0, 1, 2>>)
    end
  end

  describe "BlockHash" do
    test "create from 32 bytes" do
      hash_bytes = <<0::256>>
      assert {:ok, _hash} = Nif.nif_block_hash_create(hash_bytes)
    end

    test "reject non-32-byte input" do
      assert {:error, :invalid_hash_length} = Nif.nif_block_hash_create(<<1, 2, 3>>)
    end

    test "equality" do
      {:ok, h1} = Nif.nif_block_hash_create(<<1::256>>)
      {:ok, h2} = Nif.nif_block_hash_create(<<1::256>>)
      {:ok, h3} = Nif.nif_block_hash_create(<<2::256>>)
      assert Nif.nif_block_hash_equals(h1, h2) == true
      assert Nif.nif_block_hash_equals(h1, h3) == false
    end

    test "roundtrip" do
      bytes = :crypto.strong_rand_bytes(32)
      {:ok, hash} = Nif.nif_block_hash_create(bytes)
      {:ok, out} = Nif.nif_block_hash_to_bytes(hash)
      assert out == bytes
    end
  end

  describe "Txid" do
    test "equality" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.get_transaction(block, 0)
      {:ok, txid1} = Nif.nif_transaction_get_txid(tx)
      {:ok, txid2} = Nif.nif_transaction_get_txid(tx)
      assert Nif.nif_txid_equals(txid1, txid2) == true
    end
  end

  describe "ScriptFlags" do
    test "flag values" do
      assert ScriptFlags.none() == 0
      assert ScriptFlags.p2sh() == 1
      assert ScriptFlags.dersig() == 4
      assert ScriptFlags.nulldummy() == 16
      assert ScriptFlags.checklocktimeverify() == 512
      assert ScriptFlags.checksequenceverify() == 1024
      assert ScriptFlags.witness() == 2048
      assert ScriptFlags.taproot() == 131_072
    end

    test "all combines correctly" do
      import Bitwise
      expected = 1 ||| 4 ||| 16 ||| 512 ||| 1024 ||| 2048 ||| 131_072
      assert ScriptFlags.all() == expected
    end
  end

  describe "BlockCheckFlags" do
    test "flag values" do
      assert BlockCheckFlags.base() == 0
      assert BlockCheckFlags.pow() == 1
      assert BlockCheckFlags.merkle() == 2
      assert BlockCheckFlags.all() == 3
    end
  end

  describe "Block Validation" do
    test "genesis block passes PoW check" do
      {:ok, params} = Context.chain_params(:mainnet)
      {:ok, consensus_params} = Context.consensus_params(params)
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, state} = Nif.nif_block_validation_state_create()

      assert :ok = Block.check(block, consensus_params, BlockCheckFlags.pow(), state)
      assert {:ok, :valid} = Nif.nif_block_validation_state_get_mode(state)
    end

    test "genesis block fails merkle check (known quirk)" do
      {:ok, params} = Context.chain_params(:mainnet)
      {:ok, consensus_params} = Context.consensus_params(params)
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, state} = Nif.nif_block_validation_state_create()

      assert {:error, :block_check_failed} =
               Block.check(block, consensus_params, BlockCheckFlags.merkle(), state)

      assert {:ok, :invalid} = Nif.nif_block_validation_state_get_mode(state)
      assert {:ok, :mutated} = Nif.nif_block_validation_state_get_result(state)
    end
  end
end
