defmodule BitcoinKernel.Nif do
  @moduledoc false
  @on_load :load_nif

  @doc false
  def load_nif do
    case :code.priv_dir(:bitcoin_kernel) do
      {:error, reason} ->
        {:error, {:priv_dir_not_found, reason}}

      priv_dir ->
        priv_dir
        |> :filename.join(~c"bitcoin_kernel_nif")
        |> :erlang.load_nif(0)
    end
  end

  # Context & Chain Setup
  def nif_chain_params_create(_chain_type), do: :erlang.nif_error(:nif_not_loaded)
  def nif_context_options_create(), do: :erlang.nif_error(:nif_not_loaded)
  def nif_context_options_set_chainparams(_opts, _params), do: :erlang.nif_error(:nif_not_loaded)
  def nif_context_create(_opts), do: :erlang.nif_error(:nif_not_loaded)
  def nif_context_interrupt(_ctx), do: :erlang.nif_error(:nif_not_loaded)

  def nif_chainstate_manager_options_create(_ctx, _data_dir, _blocks_dir),
    do: :erlang.nif_error(:nif_not_loaded)

  def nif_chainstate_manager_options_set_worker_threads(_opts, _n),
    do: :erlang.nif_error(:nif_not_loaded)

  def nif_chainstate_manager_create(_opts), do: :erlang.nif_error(:nif_not_loaded)

  # Block & Transaction Parsing
  def nif_transaction_create(_raw_bytes), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_to_bytes(_tx), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_get_txid(_tx), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_count_inputs(_tx), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_count_outputs(_tx), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_get_output_at(_tx, _idx), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_get_input_at(_tx, _idx), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_input_get_outpoint(_input), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_input_get_sequence(_input), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_outpoint_get_index(_outpoint), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_outpoint_get_txid(_outpoint), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_get_locktime(_tx), do: :erlang.nif_error(:nif_not_loaded)

  def nif_transaction_output_create(_script_pubkey, _amount),
    do: :erlang.nif_error(:nif_not_loaded)

  def nif_transaction_output_get_script_pubkey(_output), do: :erlang.nif_error(:nif_not_loaded)
  def nif_transaction_output_get_amount(_output), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_create(_raw_bytes), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_to_bytes(_block), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_get_hash(_block), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_get_header(_block), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_count_transactions(_block), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_get_transaction_at(_block, _idx), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_hash_create(_raw_bytes), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_hash_to_bytes(_hash), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_hash_equals(_h1, _h2), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_header_create(_raw_bytes), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_header_get_hash(_header), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_header_get_prev_hash(_header), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_header_get_timestamp(_header), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_header_get_bits(_header), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_header_get_version(_header), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_header_get_nonce(_header), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_header_to_bytes(_header), do: :erlang.nif_error(:nif_not_loaded)
  def nif_script_pubkey_create(_raw_bytes), do: :erlang.nif_error(:nif_not_loaded)
  def nif_script_pubkey_to_bytes(_script), do: :erlang.nif_error(:nif_not_loaded)
  def nif_txid_to_bytes(_txid), do: :erlang.nif_error(:nif_not_loaded)
  def nif_txid_equals(_t1, _t2), do: :erlang.nif_error(:nif_not_loaded)

  # Script Verification
  def nif_precomputed_transaction_data_create(_tx, _spent_outputs),
    do: :erlang.nif_error(:nif_not_loaded)

  def nif_script_pubkey_verify(_script, _amount, _tx, _precomputed, _input_idx, _flags),
    do: :erlang.nif_error(:nif_not_loaded)

  # Block Validation
  def nif_block_validation_state_create(), do: :erlang.nif_error(:nif_not_loaded)

  def nif_block_check(_block, _consensus_params, _flags, _state),
    do: :erlang.nif_error(:nif_not_loaded)

  def nif_block_validation_state_get_mode(_state), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_validation_state_get_result(_state), do: :erlang.nif_error(:nif_not_loaded)
  def nif_chain_params_get_consensus_params(_params), do: :erlang.nif_error(:nif_not_loaded)

  # Chain Traversal
  def nif_chainstate_manager_get_best_entry(_chainman), do: :erlang.nif_error(:nif_not_loaded)
  def nif_chainstate_manager_get_active_chain(_chainman), do: :erlang.nif_error(:nif_not_loaded)

  def nif_chainstate_manager_process_block(_chainman, _block),
    do: :erlang.nif_error(:nif_not_loaded)

  def nif_chainstate_manager_read_block(_chainman, _entry), do: :erlang.nif_error(:nif_not_loaded)
  def nif_chain_get_height(_chain), do: :erlang.nif_error(:nif_not_loaded)
  def nif_chain_get_by_height(_chain, _height), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_tree_entry_get_height(_entry), do: :erlang.nif_error(:nif_not_loaded)
  def nif_block_tree_entry_get_block_hash(_entry), do: :erlang.nif_error(:nif_not_loaded)
end
