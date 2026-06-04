defmodule BitcoinKernelTest do
  use ExUnit.Case, async: true

  alias BitcoinKernel.{
    Block,
    BlockCheckFlags,
    BlockValidationState,
    ChainParams,
    ConsensusParams,
    Context,
    Script,
    ScriptFlags,
    Transaction
  }

  # Bitcoin mainnet genesis block (raw hex)
  @genesis_hex "0100000000000000000000000000000000000000000000000000000000000000000000003ba3edfd7a7b12b27ac72c3e67768f617fc81bc3888a51323a9fb8aa4b1e5e4a29ab5f49ffff001d1dac2b7c0101000000010000000000000000000000000000000000000000000000000000000000000000ffffffff4d04ffff001d0104455468652054696d65732030332f4a616e2f32303039204368616e63656c6c6f72206f6e206272696e6b206f66207365636f6e64206261696c6f757420666f722062616e6b73ffffffff0100f2052a0100000043410496b538e853519c726a2c91e61ec11600ae1390813a627c66fb8be7947be63c52da7589379515d4e0a604f8141781e62294721166bf621e73a82cbf2342c858eeac00000000"

  defp genesis_bytes, do: Base.decode16!(@genesis_hex, case: :lower)

  defp coinbase_tx do
    case Block.new(genesis_bytes()) do
      {:ok, block} -> Block.transaction(block, 0)
      {:error, reason} -> {:error, reason}
    end
  end

  describe "Context" do
    test "creates context with each chain type" do
      for chain_type <- [:mainnet, :testnet, :testnet4, :signet, :regtest] do
        assert {:ok, %Context{}} = Context.new(chain_type)
      end
    end

    test "rejects invalid chain type" do
      assert {:error, :invalid_chain_type} = Context.new(:invalid)
    end

    test "creates context with explicit options" do
      assert {:ok, %Context.Options{} = opts} = Context.Options.new()
      assert {:ok, %ChainParams{} = params} = ChainParams.new(:regtest)
      :ok = Context.Options.set_chainparams(opts, params)
      assert {:ok, %Context{}} = Context.create(opts)
    end

    test "interrupt context" do
      {:ok, %Context{} = ctx} = Context.new(:regtest)
      assert :ok = Context.interrupt(ctx)
    end

    test "get consensus params" do
      assert {:ok, %ChainParams{} = params} = ChainParams.new(:mainnet)
      assert {:ok, %ConsensusParams{}} = ChainParams.consensus_params(params)
    end

    test "typed wrapper validation" do
      assert {:error, :invalid_context_options} = Context.create(:bad)
      assert {:error, :invalid_context} = Context.interrupt(:bad)
      assert {:error, :invalid_chain_params} = ChainParams.consensus_params(:bad)

      assert {:error, :invalid_context_options} =
               Context.Options.set_chainparams(:bad, %ChainParams{ref: make_ref()})

      {:ok, opts} = Context.Options.new()
      assert {:error, :invalid_chain_params} = Context.Options.set_chainparams(opts, :bad)
    end
  end

  describe "Block" do
    test "creates from raw bytes" do
      assert {:ok, %Block{}} = Block.new(genesis_bytes())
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
      assert {:ok, %Block.Hash{}} = Block.hash(block)
      {:ok, hash} = Block.hash_bytes(block)
      assert byte_size(hash) == 32
      # Genesis hash in raw/internal byte order.
      assert hash ==
               Base.decode16!("6fe28c0ab6f1b372c1a6a246ae63f74f931e8365e15a089c68d6190000000000",
                 case: :lower
               )

      assert {:ok, "000000000019d6689c085ae165831e934ff763ae46a2a6c172b3f1b60a8ce26f"} =
               Block.hash_hex(block)
    end

    test "get header" do
      {:ok, block} = Block.new(genesis_bytes())
      assert {:ok, %Block.Header{}} = Block.header(block)
    end

    test "count transactions" do
      {:ok, block} = Block.new(genesis_bytes())
      assert {:ok, 1} = Block.count_transactions(block)
    end

    test "get transaction at index" do
      {:ok, block} = Block.new(genesis_bytes())
      assert {:ok, %Transaction{}} = Block.transaction(block, 0)
    end

    test "get transaction at invalid index" do
      {:ok, block} = Block.new(genesis_bytes())
      assert {:error, :index_out_of_bounds} = Block.transaction(block, 99)
    end
  end

  describe "Block.Header" do
    test "creates from raw bytes" do
      # First 80 bytes of genesis block
      header_bytes = binary_part(genesis_bytes(), 0, 80)
      assert {:ok, %Block.Header{}} = Block.Header.new(header_bytes)
    end

    test "genesis block header fields" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, header} = Block.header(block)

      assert {:ok, 1} = Block.Header.version(header)
      assert {:ok, 1_231_006_505} = Block.Header.timestamp(header)
      assert {:ok, 2_083_236_893} = Block.Header.nonce(header)
      assert {:ok, 486_604_799} = Block.Header.bits(header)
    end

    test "header to bytes is 80 bytes" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, header} = Block.header(block)
      {:ok, bytes} = Block.Header.to_bytes(header)
      assert byte_size(bytes) == 80
    end

    test "header hash matches block hash" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, header} = Block.header(block)
      {:ok, block_hash} = Block.hash_bytes(block)
      {:ok, header_hash} = Block.Header.hash_bytes(header)
      assert block_hash == header_hash

      assert {:ok, block_hash_hex} = Block.hash_hex(block)
      assert {:ok, ^block_hash_hex} = Block.Header.hash_hex(header)
    end

    test "prev hash of genesis is all zeros" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, header} = Block.header(block)
      assert {:ok, %Block.Hash{} = prev_hash} = Block.Header.previous_hash(header)
      {:ok, prev_bytes} = Block.Hash.to_bytes(prev_hash)
      assert prev_bytes == <<0::256>>

      assert {:ok, "0000000000000000000000000000000000000000000000000000000000000000"} =
               Block.Header.previous_hash_hex(header)
    end
  end

  describe "Block typed wrapper interfaces" do
    test "Block.new/1, Block.hash/1, Block.header/1, and Block.transaction/2 return typed wrappers" do
      assert {:ok, %Block{} = block} = Block.new(genesis_bytes())
      assert {:ok, %Block.Hash{} = hash} = Block.hash(block)
      assert {:ok, %Block.Header{} = header} = Block.header(block)
      assert {:ok, %Transaction{} = tx} = Block.transaction(block, 0)

      assert {:ok, hash_bytes} = Block.Hash.to_bytes(hash)
      assert byte_size(hash_bytes) == 32
      assert {:ok, 1} = Block.Header.version(header)
      assert {:ok, 1} = Transaction.count_inputs(tx)
    end

    test "Block.Hash wrappers roundtrip and compare with header hash" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, block_hash} = Block.hash(block)
      {:ok, header} = Block.header(block)
      {:ok, header_hash} = Block.Header.hash(header)

      assert Block.Hash.equals?(block_hash, header_hash) == true
      assert {:ok, block_hash_bytes} = Block.Hash.to_bytes(block_hash)
      assert {:ok, ^block_hash_bytes} = Block.Header.hash_bytes(header)
      assert {:ok, ^block_hash_bytes} = Block.hash_bytes(block)
      assert {:ok, block_hash_hex} = Block.Hash.to_hex(block_hash)
      assert {:ok, reparsed_hash} = Block.Hash.from_hex(block_hash_hex)
      assert Block.Hash.equals?(block_hash, reparsed_hash) == true
    end

    test "Block.Header.new/1 returns a typed wrapper and roundtrips bytes" do
      header_bytes = binary_part(genesis_bytes(), 0, 80)

      assert {:ok, %Block.Header{} = header} = Block.Header.new(header_bytes)
      assert {:ok, ^header_bytes} = Block.Header.to_bytes(header)
    end
  end

  describe "Block typed wrapper validation" do
    test "Block rejects invalid wrapper inputs before NIF badarg paths" do
      assert {:error, :invalid_block_bytes} = Block.new(:bad)
      assert {:error, :invalid_block} = Block.to_bytes(:bad)
      assert {:error, :invalid_block} = Block.hash(:bad)
      assert {:error, :invalid_block} = Block.hash_bytes(:bad)
      assert {:error, :invalid_block} = Block.header(:bad)
      assert {:error, :invalid_block} = Block.count_transactions(:bad)
      assert {:error, :invalid_block} = Block.transaction(:bad, 0)
      assert {:error, :invalid_block} = Block.check(:bad, :params, 0, :state)

      {:ok, block} = Block.new(genesis_bytes())
      {:ok, params} = ChainParams.new(:mainnet)
      {:ok, consensus_params} = ChainParams.consensus_params(params)
      assert {:error, :invalid_consensus_params} = Block.check(block, :params, 0, :state)

      assert {:error, :invalid_block_validation_state} =
               Block.check(block, consensus_params, 0, :state)
    end

    test "Block.transaction/2 rejects invalid indexes before NIF badarg paths" do
      {:ok, block} = Block.new(genesis_bytes())

      assert {:error, :invalid_transaction_index} = Block.transaction(block, -1)
      assert {:error, :invalid_transaction_index} = Block.transaction(block, :zero)
      assert {:error, :index_out_of_bounds} = Block.transaction(block, 1)
    end

    test "Block.Hash rejects invalid wrapper inputs before NIF badarg paths" do
      assert {:error, :invalid_block_hash_bytes} = Block.Hash.new(:bad)
      assert {:error, :invalid_block_hash} = Block.Hash.to_bytes(:bad)
      assert {:error, :invalid_block_hash} = Block.Hash.to_hex(:bad)
      assert {:error, :invalid_block_hash} = Block.Hash.equals?(:bad, :also_bad)
    end

    test "Block.Header rejects invalid wrapper inputs before NIF badarg paths" do
      assert {:error, :invalid_block_header_bytes} = Block.Header.new(:bad)
      assert {:error, :invalid_block_header} = Block.Header.to_bytes(:bad)
      assert {:error, :invalid_block_header} = Block.Header.hash(:bad)
      assert {:error, :invalid_block_header} = Block.Header.hash_bytes(:bad)
      assert {:error, :invalid_block_header} = Block.Header.hash_hex(:bad)
      assert {:error, :invalid_block_header} = Block.Header.previous_hash(:bad)
      assert {:error, :invalid_block_header} = Block.Header.previous_hash_hex(:bad)
      assert {:error, :invalid_block_header} = Block.Header.timestamp(:bad)
      assert {:error, :invalid_block_header} = Block.Header.bits(:bad)
      assert {:error, :invalid_block_header} = Block.Header.version(:bad)
      assert {:error, :invalid_block_header} = Block.Header.nonce(:bad)
    end
  end

  describe "Transaction" do
    test "parse genesis coinbase" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.transaction(block, 0)

      assert {:ok, 1} = Transaction.count_inputs(tx)
      assert {:ok, 1} = Transaction.count_outputs(tx)
      assert {:ok, 0} = Transaction.locktime(tx)
    end

    test "txid is 32 bytes" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.transaction(block, 0)
      {:ok, txid} = Transaction.txid_bytes(tx)
      assert byte_size(txid) == 32
    end

    test "roundtrip serialization" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.transaction(block, 0)
      {:ok, bytes} = Transaction.to_bytes(tx)
      {:ok, tx2} = Transaction.new(bytes)
      {:ok, txid1} = Transaction.txid_bytes(tx)
      {:ok, txid2} = Transaction.txid_bytes(tx2)
      assert txid1 == txid2
    end

    test "get output value" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.transaction(block, 0)
      {:ok, output} = Transaction.output(tx, 0)
      assert {:ok, 5_000_000_000} = Transaction.Output.amount(output)
    end

    test "get script pubkey" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.transaction(block, 0)
      {:ok, output} = Transaction.output(tx, 0)
      {:ok, spk} = Transaction.Output.script_pubkey(output)
      {:ok, spk_bytes} = Script.to_bytes(spk)
      # Genesis coinbase output is a P2PK script (65-byte pubkey)
      assert byte_size(spk_bytes) == 67
    end

    test "invalid raw bytes" do
      assert {:error, :invalid_transaction} = Transaction.new(<<0, 1, 2>>)
    end
  end

  describe "Block.Hash" do
    test "create from 32 bytes" do
      hash_bytes = <<0::256>>
      assert {:ok, %Block.Hash{}} = Block.Hash.new(hash_bytes)
    end

    test "reject non-32-byte input" do
      assert {:error, :invalid_hash_length} = Block.Hash.new(<<1, 2, 3>>)
    end

    test "equality" do
      {:ok, h1} = Block.Hash.new(<<1::256>>)
      {:ok, h2} = Block.Hash.new(<<1::256>>)
      {:ok, h3} = Block.Hash.new(<<2::256>>)
      assert Block.Hash.equals?(h1, h2) == true
      assert Block.Hash.equals?(h1, h3) == false
    end

    test "roundtrip" do
      bytes = :crypto.strong_rand_bytes(32)
      {:ok, hash} = Block.Hash.new(bytes)
      {:ok, out} = Block.Hash.to_bytes(hash)
      assert out == bytes
    end

    test "display hex reverses raw hash bytes" do
      bytes = <<1::unsigned-integer-size(8), 0::unsigned-integer-size(248)>>
      {:ok, hash} = Block.Hash.new(bytes)

      assert {:ok, "0000000000000000000000000000000000000000000000000000000000000001"} =
               Block.Hash.to_hex(hash)

      assert {:ok, reparsed_hash} =
               Block.Hash.from_hex(
                 "0000000000000000000000000000000000000000000000000000000000000001"
               )

      assert {:ok, ^bytes} = Block.Hash.to_bytes(reparsed_hash)
    end

    test "from_hex/1 rejects invalid hex" do
      assert {:error, :invalid_hex} = Block.Hash.from_hex("not hex")
      assert {:error, :invalid_hash_length} = Block.Hash.from_hex("00")
    end
  end

  describe "Transaction.Txid" do
    test "equality" do
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, tx} = Block.transaction(block, 0)
      {:ok, txid1} = Transaction.txid(tx)
      {:ok, txid2} = Transaction.txid(tx)
      assert Transaction.Txid.equals?(txid1, txid2) == true
    end
  end

  describe "Transaction typed wrapper interfaces" do
    test "Block.transaction/2 returns a Transaction wrapper" do
      {:ok, block} = Block.new(genesis_bytes())

      assert {:ok, %Transaction{} = tx} = Block.transaction(block, 0)
      assert {:ok, 1} = Transaction.count_inputs(tx)
    end

    test "Transaction.new/1 returns a Transaction wrapper" do
      {:ok, tx} = coinbase_tx()
      {:ok, bytes} = Transaction.to_bytes(tx)

      assert {:ok, %Transaction{} = parsed} = Transaction.new(bytes)
      assert {:ok, 1} = Transaction.count_inputs(parsed)
    end

    test "txid functions return and consume Transaction.Txid wrappers" do
      {:ok, tx} = coinbase_tx()

      assert {:ok, %Transaction.Txid{} = txid1} = Transaction.txid(tx)
      assert {:ok, %Transaction.Txid{} = txid2} = Transaction.txid(tx)
      assert Transaction.Txid.equals?(txid1, txid2) == true
      assert {:ok, bytes} = Transaction.Txid.to_bytes(txid1)
      assert byte_size(bytes) == 32
      assert {:ok, ^bytes} = Transaction.txid_bytes(tx)
      assert {:ok, txid_hex} = Transaction.Txid.to_hex(txid1)
      assert {:ok, ^txid_hex} = Transaction.txid_hex(tx)
      assert byte_size(txid_hex) == 64
    end

    test "input functions return and consume Transaction.Input wrappers" do
      {:ok, tx} = coinbase_tx()

      assert {:ok, %Transaction.Input{} = input} = Transaction.input(tx, 0)
      assert {:ok, sequence} = Transaction.Input.sequence(input)
      assert is_integer(sequence)
      assert sequence >= 0
    end

    test "input outpoint functions return and consume Transaction.Outpoint wrappers" do
      {:ok, tx} = coinbase_tx()
      {:ok, input} = Transaction.input(tx, 0)

      assert {:ok, %Transaction.Outpoint{} = outpoint} = Transaction.Input.outpoint(input)
      assert {:ok, %Transaction.Txid{} = prev_txid} = Transaction.Outpoint.txid(outpoint)
      assert {:ok, prev_txid_bytes} = Transaction.Txid.to_bytes(prev_txid)
      assert byte_size(prev_txid_bytes) == 32
      assert {:ok, ^prev_txid_bytes} = Transaction.Outpoint.txid_bytes(outpoint)
      assert {:ok, prev_txid_hex} = Transaction.Outpoint.txid_hex(outpoint)
      assert byte_size(prev_txid_hex) == 64
      assert {:ok, vout} = Transaction.Outpoint.index(outpoint)
      assert is_integer(vout)
      assert vout >= 0
    end

    test "coinbase previous outpoint exposes null txid and max output index" do
      {:ok, tx} = coinbase_tx()

      assert {:ok, {prev_txid_bytes, vout}} = Transaction.previous_outpoint(tx, 0)
      assert prev_txid_bytes == <<0::256>>
      assert vout == 0xFFFF_FFFF
    end

    test "Transaction.Outpoint.to_tuple/1 matches Transaction.previous_outpoint/2" do
      {:ok, tx} = coinbase_tx()
      {:ok, input} = Transaction.input(tx, 0)
      {:ok, outpoint} = Transaction.Input.outpoint(input)

      assert {:ok, tuple} = Transaction.Outpoint.to_tuple(outpoint)
      assert {:ok, ^tuple} = Transaction.previous_outpoint(tx, 0)
    end

    test "output functions return and consume Transaction.Output wrappers" do
      {:ok, tx} = coinbase_tx()

      assert {:ok, %Transaction.Output{} = output} = Transaction.output(tx, 0)
      assert {:ok, 5_000_000_000} = Transaction.Output.amount(output)
      assert {:ok, %Script{} = script} = Transaction.Output.script_pubkey(output)
      assert {:ok, script_bytes} = Script.to_bytes(script)
      assert byte_size(script_bytes) == 67
    end

    test "Transaction.Output.new/2 creates outputs from external UTXO data" do
      {:ok, tx} = coinbase_tx()
      {:ok, original_output} = Transaction.output(tx, 0)
      {:ok, original_script} = Transaction.Output.script_pubkey(original_output)
      {:ok, original_script_bytes} = Script.to_bytes(original_script)
      {:ok, original_amount} = Transaction.Output.amount(original_output)

      assert {:ok, %Transaction.Output{} = output} =
               Transaction.Output.new(original_script, original_amount)

      assert {:ok, ^original_amount} = Transaction.Output.amount(output)
      assert {:ok, %Script{} = script} = Transaction.Output.script_pubkey(output)
      assert {:ok, ^original_script_bytes} = Script.to_bytes(script)
    end

    test "Transaction.Output.from_script_bytes/2 creates outputs from script bytes and amount" do
      {:ok, tx} = coinbase_tx()
      {:ok, original_output} = Transaction.output(tx, 0)
      {:ok, original_script} = Transaction.Output.script_pubkey(original_output)
      {:ok, script_bytes} = Script.to_bytes(original_script)

      assert {:ok, %Transaction.Output{} = output} =
               Transaction.Output.from_script_bytes(script_bytes, 42_000)

      assert {:ok, 42_000} = Transaction.Output.amount(output)
      assert {:ok, %Script{} = script} = Transaction.Output.script_pubkey(output)
      assert {:ok, ^script_bytes} = Script.to_bytes(script)
    end
  end

  describe "Transaction typed wrapper validation" do
    test "Transaction rejects invalid wrapper inputs without entering NIF badarg paths" do
      assert {:error, :invalid_transaction} = Transaction.to_bytes(:bad)
      assert {:error, :invalid_transaction} = Transaction.txid(:bad)
      assert {:error, :invalid_transaction} = Transaction.txid_hex(:bad)
      assert {:error, :invalid_transaction} = Transaction.count_inputs(:bad)
      assert {:error, :invalid_transaction} = Transaction.count_outputs(:bad)
      assert {:error, :invalid_transaction} = Transaction.locktime(:bad)
      assert {:error, :invalid_transaction} = Transaction.output(:bad, 0)
      assert {:error, :invalid_transaction} = Transaction.input(:bad, 0)
    end

    test "Transaction rejects invalid indexes before calling NIFs" do
      {:ok, tx} = coinbase_tx()

      assert {:error, :invalid_output_index} = Transaction.output(tx, -1)
      assert {:error, :invalid_output_index} = Transaction.output(tx, :zero)
      assert {:error, :invalid_input_index} = Transaction.input(tx, -1)
      assert {:error, :invalid_input_index} = Transaction.input(tx, :zero)
    end

    test "Transaction still propagates NIF range errors for non-negative out-of-range indexes" do
      {:ok, tx} = coinbase_tx()

      assert {:error, :index_out_of_bounds} = Transaction.output(tx, 1)
      assert {:error, :index_out_of_bounds} = Transaction.input(tx, 1)
      assert {:error, :index_out_of_bounds} = Transaction.previous_outpoint(tx, 1)
    end

    test "Transaction.Input rejects invalid wrapper inputs" do
      assert {:error, :invalid_transaction_input} = Transaction.Input.outpoint(:bad)
      assert {:error, :invalid_transaction_input} = Transaction.Input.sequence(:bad)
    end

    test "Transaction.Output rejects invalid wrapper inputs" do
      assert {:error, :invalid_transaction_output} = Transaction.Output.amount(:bad)

      assert {:error, :invalid_transaction_output} =
               Transaction.Output.script_pubkey(:bad)
    end

    test "Transaction.Output constructors reject invalid script and amount inputs" do
      {:ok, tx} = coinbase_tx()
      {:ok, output} = Transaction.output(tx, 0)
      {:ok, script} = Transaction.Output.script_pubkey(output)

      assert {:error, :invalid_script} = Transaction.Output.new(:bad, 1)
      assert {:error, :invalid_amount} = Transaction.Output.new(script, -1)
      assert {:error, :invalid_amount} = Transaction.Output.new(script, :one)

      assert {:error, :invalid_script_pubkey_bytes} =
               Transaction.Output.from_script_bytes(:bad, 1)

      assert {:error, :invalid_amount} = Transaction.Output.from_script_bytes(<<0x51>>, -1)
    end

    test "Transaction.Outpoint rejects invalid wrapper inputs" do
      assert {:error, :invalid_transaction_outpoint} = Transaction.Outpoint.index(:bad)
      assert {:error, :invalid_transaction_outpoint} = Transaction.Outpoint.txid(:bad)
      assert {:error, :invalid_transaction_outpoint} = Transaction.Outpoint.txid_bytes(:bad)
      assert {:error, :invalid_transaction_outpoint} = Transaction.Outpoint.txid_hex(:bad)
      assert {:error, :invalid_transaction_outpoint} = Transaction.Outpoint.to_tuple(:bad)
    end

    test "Transaction.Txid rejects invalid wrapper inputs" do
      assert {:error, :invalid_txid} = Transaction.Txid.to_bytes(:bad)
      assert {:error, :invalid_txid} = Transaction.Txid.equals?(:bad, :also_bad)
    end
  end

  describe "Script typed wrapper interfaces" do
    test "Script.new/1 returns a Script wrapper and roundtrips bytes" do
      {:ok, tx} = coinbase_tx()
      {:ok, output} = Transaction.output(tx, 0)
      {:ok, script} = Transaction.Output.script_pubkey(output)
      {:ok, script_bytes} = Script.to_bytes(script)

      assert {:ok, %Script{} = parsed_script} = Script.new(script_bytes)
      assert {:ok, ^script_bytes} = Script.to_bytes(parsed_script)
    end

    test "Transaction.Output.script_pubkey/1 returns a Script wrapper" do
      {:ok, tx} = coinbase_tx()
      {:ok, output} = Transaction.output(tx, 0)

      assert {:ok, %Script{} = script} = Transaction.Output.script_pubkey(output)
      assert {:ok, bytes} = Script.to_bytes(script)
      assert byte_size(bytes) == 67
    end

    test "Script.precompute/2 accepts typed Transaction and Output wrappers" do
      {:ok, tx} = coinbase_tx()
      {:ok, output} = Transaction.output(tx, 0)

      assert {:ok, %Script.Precomputed{}} = Script.precompute(tx, [output])
    end

    test "Script.verify_with_precomputed/6 validates typed script and transaction arguments before NIF call" do
      {:ok, tx} = coinbase_tx()
      {:ok, output} = Transaction.output(tx, 0)
      {:ok, script} = Transaction.Output.script_pubkey(output)
      {:ok, precomputed} = Script.precompute(tx, [output])
      {:ok, amount} = Transaction.Output.amount(output)

      assert {:error, reason} =
               Script.verify_with_precomputed(
                 script,
                 amount,
                 tx,
                 precomputed,
                 0,
                 ScriptFlags.all_pre_taproot()
               )

      assert reason in [:invalid_script, :invalid_flags_combination, :spent_outputs_required]
    end
  end

  describe "Script typed wrapper validation" do
    test "Script rejects invalid creation and serialization inputs" do
      assert {:error, :invalid_script_pubkey_bytes} = Script.new(:bad)
      assert {:error, :invalid_script} = Script.to_bytes(:bad)
    end

    test "Script.precompute/2 rejects invalid transaction and spent outputs before NIF badarg paths" do
      {:ok, tx} = coinbase_tx()
      {:ok, output} = Transaction.output(tx, 0)

      assert {:error, :invalid_transaction} = Script.precompute(:bad, [output])
      assert {:error, :invalid_spent_outputs} = Script.precompute(tx, :bad)
      assert {:error, :invalid_transaction_output} = Script.precompute(tx, [:bad])
    end

    test "Script.verify/6 rejects invalid typed wrapper arguments before NIF badarg paths" do
      {:ok, tx} = coinbase_tx()
      {:ok, output} = Transaction.output(tx, 0)
      {:ok, script} = Transaction.Output.script_pubkey(output)
      {:ok, amount} = Transaction.Output.amount(output)

      assert {:error, :invalid_script} =
               Script.verify(:bad, amount, tx, [output], 0, ScriptFlags.all_pre_taproot())

      assert {:error, :invalid_transaction} =
               Script.verify(script, amount, :bad, [output], 0, ScriptFlags.all_pre_taproot())

      assert {:error, :invalid_spent_outputs} =
               Script.verify(script, amount, tx, :bad, 0, ScriptFlags.all_pre_taproot())

      assert {:error, :invalid_transaction_output} =
               Script.verify(script, amount, tx, [:bad], 0, ScriptFlags.all_pre_taproot())
    end

    test "Script.verify_with_precomputed/6 rejects invalid typed wrapper arguments before NIF badarg paths" do
      {:ok, tx} = coinbase_tx()
      {:ok, output} = Transaction.output(tx, 0)
      {:ok, script} = Transaction.Output.script_pubkey(output)
      {:ok, precomputed} = Script.precompute(tx, [output])
      {:ok, amount} = Transaction.Output.amount(output)

      assert {:error, :invalid_script} =
               Script.verify_with_precomputed(
                 :bad,
                 amount,
                 tx,
                 precomputed,
                 0,
                 ScriptFlags.all_pre_taproot()
               )

      assert {:error, :invalid_transaction} =
               Script.verify_with_precomputed(
                 script,
                 amount,
                 :bad,
                 precomputed,
                 0,
                 ScriptFlags.all_pre_taproot()
               )

      assert {:error, :invalid_precomputed} =
               Script.verify_with_precomputed(
                 script,
                 amount,
                 tx,
                 :bad,
                 0,
                 ScriptFlags.all_pre_taproot()
               )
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

  describe "BlockValidationState" do
    test "new/0 returns a typed validation state wrapper" do
      assert {:ok, %BlockValidationState{} = state} = BlockValidationState.new()
      assert {:ok, mode} = BlockValidationState.mode(state)
      assert mode in [:valid, :invalid, :internal_error, :unknown]
      assert {:ok, result} = BlockValidationState.result(state)

      assert result in [
               :unset,
               :consensus,
               :cached_invalid,
               :invalid_header,
               :mutated,
               :missing_prev,
               :invalid_prev,
               :time_future,
               :header_low_work,
               :unknown
             ]
    end

    test "rejects invalid wrapper inputs before NIF badarg paths" do
      assert {:error, :invalid_block_validation_state} = BlockValidationState.mode(:bad)
      assert {:error, :invalid_block_validation_state} = BlockValidationState.result(:bad)
    end
  end

  describe "Block Validation" do
    test "genesis block passes PoW check" do
      {:ok, params} = ChainParams.new(:mainnet)
      {:ok, consensus_params} = ChainParams.consensus_params(params)
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, state} = BlockValidationState.new()

      assert :ok = Block.check(block, consensus_params, BlockCheckFlags.pow(), state)
      assert {:ok, :valid} = BlockValidationState.mode(state)
    end

    test "genesis block fails merkle check (known quirk)" do
      {:ok, params} = ChainParams.new(:mainnet)
      {:ok, consensus_params} = ChainParams.consensus_params(params)
      {:ok, block} = Block.new(genesis_bytes())
      {:ok, state} = BlockValidationState.new()

      assert {:error, :block_check_failed} =
               Block.check(block, consensus_params, BlockCheckFlags.merkle(), state)

      assert {:ok, :invalid} = BlockValidationState.mode(state)
      assert {:ok, :mutated} = BlockValidationState.result(state)
    end
  end
end
