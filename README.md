# BitcoinKernel

Elixir bindings to Bitcoin Core's `libbitcoinkernel` C API.

BitcoinKernel lets Elixir code parse blocks/transactions, verify scripts, run
context-free block checks, and traverse chainstate using Bitcoin Core's kernel
code through C NIFs.

> Status: early development. The API may change before the first published
> release.

## Installation

This package builds a native NIF and Bitcoin Core's `libbitcoinkernel`.

Required tools:

- Elixir / Erlang
- C/C++ compiler
- Boost
- CMake
- Make
- Git

For development, clone the repo and fetch the Bitcoin Core submodule:

```sh
git clone <repo-url>
cd ex_bitcoinkernel
git submodule update --init --recursive
mix deps.get
mix compile
```

The first compile can take a while because `libbitcoinkernel` is built from the
pinned Bitcoin Core source. If `c_src/bitcoin` is missing, the Makefile can fetch
the pinned commit automatically, but the submodule is recommended for local dev.

## Development with Nix

This repo includes a `flake.nix` dev shell:

```sh
nix develop
mix deps.get
git submodule update --init --recursive
mix compile
mix test
```

The shell provides Elixir/Erlang, Hex, CMake, and native build tooling. It also
keeps Mix/Hex state local to the project via `.nix-mix` and `.nix-hex`.

## Architecture

```text
Elixir application
    ↓
BitcoinKernel typed wrapper modules
    ↓
BitcoinKernel.Nif
    ↓
C NIF layer
    ↓
Bitcoin Core libbitcoinkernel C API
    ↓
Bitcoin Core consensus/kernel C++ code
```

The C API exposes opaque types such as `btck_Transaction`, `btck_Block`, and
`btck_ScriptPubkey`. The NIF layer stores them as Erlang resources. Public
Elixir modules wrap those native resources in typed structs:

```elixir
%BitcoinKernel.Transaction{}
%BitcoinKernel.Block{}
%BitcoinKernel.Script{}
```

The library intentionally keeps Bitcoin objects as native resources instead of
fully deserializing them into Elixir structs. This avoids reimplementing Bitcoin
parsing/consensus semantics and keeps validation on Bitcoin Core's code. Use
`to_bytes/1` functions when you need serialized bytes.

For txids and block hashes, `to_bytes/1` returns raw/internal 32-byte hash bytes.
Use `to_hex/1` for user-facing Bitcoin display hex, matching Bitcoin Core RPC
and block explorers.

## Basic usage

### Parse a block

```elixir
{:ok, block} = BitcoinKernel.Block.new(raw_block_bytes)

{:ok, hash} = BitcoinKernel.Block.hash(block)
{:ok, hash_bytes} = BitcoinKernel.Block.Hash.to_bytes(hash) # raw/internal bytes
{:ok, hash_hex} = BitcoinKernel.Block.Hash.to_hex(hash)     # display hex

{:ok, header} = BitcoinKernel.Block.header(block)
{:ok, timestamp} = BitcoinKernel.Block.Header.timestamp(header)

{:ok, tx_count} = BitcoinKernel.Block.count_transactions(block)
{:ok, tx} = BitcoinKernel.Block.transaction(block, 0)
```

### Parse a transaction

```elixir
{:ok, tx} = BitcoinKernel.Transaction.new(raw_tx_bytes)

{:ok, txid} = BitcoinKernel.Transaction.txid(tx)
{:ok, txid_bytes} = BitcoinKernel.Transaction.Txid.to_bytes(txid) # raw/internal bytes
{:ok, txid_hex} = BitcoinKernel.Transaction.Txid.to_hex(txid)     # display hex

{:ok, input} = BitcoinKernel.Transaction.input(tx, 0)
{:ok, outpoint} = BitcoinKernel.Transaction.Input.outpoint(input)
{:ok, prev_txid_bytes} = BitcoinKernel.Transaction.Outpoint.txid_bytes(outpoint)
{:ok, prev_txid_hex} = BitcoinKernel.Transaction.Outpoint.txid_hex(outpoint)
{:ok, prev_vout} = BitcoinKernel.Transaction.Outpoint.index(outpoint)

{:ok, output} = BitcoinKernel.Transaction.output(tx, 0)
{:ok, amount} = BitcoinKernel.Transaction.Output.amount(output)
{:ok, script} = BitcoinKernel.Transaction.Output.script_pubkey(output)
```

### Create an output from external UTXO data

Useful when you have UTXO data but not the full previous transaction:

```elixir
{:ok, output} =
  BitcoinKernel.Transaction.Output.from_script_bytes(script_pubkey_bytes, amount_sats)
```

Or explicitly:

```elixir
{:ok, script} = BitcoinKernel.Script.new(script_pubkey_bytes)
{:ok, output} = BitcoinKernel.Transaction.Output.new(script, amount_sats)
```

### Verify a script spend

If you have the full previous transaction:

```elixir
:ok =
  BitcoinKernel.verify(
    prev_tx_bytes,
    prev_vout,
    spending_tx_bytes,
    spending_input_index
  )
```

This checks that the spending input references the given previous output and
satisfies its script. It does **not** prove UTXO existence, unspentness, coinbase
maturity, or full chain-context validity.

Lower-level verification with explicit spent outputs:

```elixir
{:ok, tx} = BitcoinKernel.Transaction.new(spending_tx_bytes)
{:ok, output} =
  BitcoinKernel.Transaction.Output.from_script_bytes(script_pubkey_bytes, amount_sats)
{:ok, script} = BitcoinKernel.Transaction.Output.script_pubkey(output)

:ok =
  BitcoinKernel.Script.verify(
    script,
    amount_sats,
    tx,
    [output],
    input_index,
    BitcoinKernel.ScriptFlags.all_pre_taproot()
  )
```

For Taproot or multi-input transactions, `spent_outputs` should contain the
spent output for each transaction input in input order.

### Reuse precomputed script data

```elixir
{:ok, precomputed} = BitcoinKernel.Script.precompute(tx, spent_outputs)

:ok =
  BitcoinKernel.Script.verify_with_precomputed(
    script,
    amount_sats,
    tx,
    precomputed,
    input_index,
    BitcoinKernel.ScriptFlags.all()
  )
```

### Context-free block check

```elixir
{:ok, chain_params} = BitcoinKernel.ChainParams.new(:mainnet)
{:ok, consensus_params} = BitcoinKernel.ChainParams.consensus_params(chain_params)
{:ok, state} = BitcoinKernel.BlockValidationState.new()

case BitcoinKernel.Block.check(
       block,
       consensus_params,
       BitcoinKernel.BlockCheckFlags.pow(),
       state
     ) do
  :ok ->
    :valid

  {:error, reason} ->
    {:ok, mode} = BitcoinKernel.BlockValidationState.mode(state)
    {:ok, result} = BitcoinKernel.BlockValidationState.result(state)
    {:error, reason, mode, result}
end
```

### Chainstate traversal

```elixir
{:ok, ctx} = BitcoinKernel.Context.new(:mainnet)

{:ok, chainman} =
  BitcoinKernel.ChainstateManager.new(
    ctx,
    "/path/to/bitcoin/datadir",
    "/path/to/bitcoin/blocks"
  )

{:ok, chain} = BitcoinKernel.ChainstateManager.active_chain(chainman)
{:ok, height} = BitcoinKernel.Chain.height(chain)

{:ok, entry} = BitcoinKernel.Chain.entry_at(chain, height)
{:ok, block} = BitcoinKernel.ChainstateManager.read_block(chainman, entry)
```

`ChainstateManager` opens Bitcoin Core databases directly. You cannot use the same
datadir concurrently with a running `bitcoind` process.

## Generate docs locally

```sh
mix deps.get
mix docs
```

Open:

```sh
xdg-open doc/index.html   # Linux
open doc/index.html       # macOS
```

## Tests

```sh
mix test
```

Useful checks before committing:

```sh
mix format --check-formatted
mix compile --warnings-as-errors
mix test
```

## Troubleshooting

- **First compile is slow**: Bitcoin Core's kernel library is built from source.
- **Missing Bitcoin source**: run `git submodule update --init --recursive`.
- **Datadir locked**: stop `bitcoind` or use a separate datadir copy.
- **NIF failed to load**: check that `priv/bitcoin_kernel_nif.so` exists and that
  `mix compile` completed successfully.
