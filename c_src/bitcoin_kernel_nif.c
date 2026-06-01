/**
 * ex_bitcoinkernel_nif.c - Erlang NIF bindings for libbitcoinkernel
 *
 * This file implements the C NIF interface between the BEAM VM and
 * Bitcoin Core's consensus engine (libbitcoinkernel).
 *
 * Design principles:
 * - Each btck_* opaque pointer type maps to an ERL NIF resource type
 * - Resource destructors call the corresponding btck_*_destroy function
 * - Functions return tagged tuples {:ok, result} | {:error, reason}
 * - Long-running operations (process_block, import_blocks) should be
 *   called from dirty schedulers (future enhancement)
 */

#include <string.h>
#include <erl_nif.h>
#include <bitcoinkernel.h>

/* ============================================================================
 * Resource type declarations
 * ============================================================================ */

static ErlNifResourceType *res_chain_params;
static ErlNifResourceType *res_context_options;
static ErlNifResourceType *res_context;
static ErlNifResourceType *res_chainstate_manager_options;
static ErlNifResourceType *res_chainstate_manager;
static ErlNifResourceType *res_block;
static ErlNifResourceType *res_block_header;
static ErlNifResourceType *res_block_hash;
static ErlNifResourceType *res_block_validation_state;
static ErlNifResourceType *res_block_tree_entry;
static ErlNifResourceType *res_chain;
static ErlNifResourceType *res_block_spent_outputs;
static ErlNifResourceType *res_transaction_spent_outputs;
static ErlNifResourceType *res_transaction;
static ErlNifResourceType *res_transaction_output;
static ErlNifResourceType *res_transaction_input;
static ErlNifResourceType *res_transaction_out_point;
static ErlNifResourceType *res_txid;
static ErlNifResourceType *res_coin;
static ErlNifResourceType *res_script_pubkey;
static ErlNifResourceType *res_precomputed_tx_data;
static ErlNifResourceType *res_consensus_params;
static ErlNifResourceType *res_logging_connection;

/* ============================================================================
 * Resource wrapper structs
 *
 * Each wraps the opaque pointer from libbitcoinkernel. We use a struct so
 * we can add flags (e.g. "owned" vs "borrowed") if needed later.
 * ============================================================================ */

typedef struct { btck_ChainParameters *ptr; } nif_chain_params_t;
typedef struct { btck_ContextOptions *ptr; } nif_context_options_t;
typedef struct { btck_Context *ptr; } nif_context_t;
typedef struct { btck_ChainstateManagerOptions *ptr; } nif_chainstate_manager_options_t;
typedef struct { btck_ChainstateManager *ptr; } nif_chainstate_manager_t;
typedef struct { btck_Block *ptr; } nif_block_t;
typedef struct { btck_BlockHeader *ptr; } nif_block_header_t;
typedef struct { btck_BlockHash *ptr; } nif_block_hash_t;
typedef struct { btck_BlockValidationState *ptr; } nif_block_validation_state_t;
typedef struct { const btck_BlockTreeEntry *ptr; } nif_block_tree_entry_t;
typedef struct { const btck_Chain *ptr; } nif_chain_t;
typedef struct { btck_BlockSpentOutputs *ptr; } nif_block_spent_outputs_t;
typedef struct { btck_TransactionSpentOutputs *ptr; } nif_transaction_spent_outputs_t;
typedef struct { btck_Transaction *ptr; } nif_transaction_t;
typedef struct { btck_TransactionOutput *ptr; } nif_transaction_output_t;
typedef struct { btck_TransactionInput *ptr; } nif_transaction_input_t;
typedef struct { btck_TransactionOutPoint *ptr; } nif_transaction_out_point_t;
typedef struct { btck_Txid *ptr; } nif_txid_t;
typedef struct { const btck_Coin *ptr; } nif_coin_t;
typedef struct { btck_ScriptPubkey *ptr; } nif_script_pubkey_t;
typedef struct { btck_PrecomputedTransactionData *ptr; } nif_precomputed_tx_data_t;
typedef struct { const btck_ConsensusParams *ptr; } nif_consensus_params_t;
typedef struct { btck_LoggingConnection *ptr; } nif_logging_connection_t;

/* ============================================================================
 * Resource destructors
 *
 * Called by the BEAM GC when a resource is no longer referenced.
 * Each calls the matching btck_*_destroy function.
 * ============================================================================ */

static void dtor_chain_params(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_chain_params_t *r = (nif_chain_params_t *)obj;
    if (r->ptr) { btck_chain_parameters_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_context_options(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_context_options_t *r = (nif_context_options_t *)obj;
    if (r->ptr) { btck_context_options_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_context(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_context_t *r = (nif_context_t *)obj;
    if (r->ptr) { btck_context_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_chainstate_manager_options(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_chainstate_manager_options_t *r = (nif_chainstate_manager_options_t *)obj;
    if (r->ptr) { btck_chainstate_manager_options_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_chainstate_manager(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_chainstate_manager_t *r = (nif_chainstate_manager_t *)obj;
    if (r->ptr) { btck_chainstate_manager_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_block(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_block_t *r = (nif_block_t *)obj;
    if (r->ptr) { btck_block_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_block_header(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_block_header_t *r = (nif_block_header_t *)obj;
    if (r->ptr) { btck_block_header_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_block_hash(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_block_hash_t *r = (nif_block_hash_t *)obj;
    if (r->ptr) { btck_block_hash_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_block_validation_state(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_block_validation_state_t *r = (nif_block_validation_state_t *)obj;
    if (r->ptr) { btck_block_validation_state_destroy(r->ptr); r->ptr = NULL; }
}

/* BlockTreeEntry is a view into ChainstateManager memory - not owned, no destroy */
static void dtor_block_tree_entry(ErlNifEnv *env, void *obj) {
    (void)env;
    (void)obj;
}

/* Chain is a view into ChainstateManager memory - not owned, no destroy */
static void dtor_chain(ErlNifEnv *env, void *obj) {
    (void)env;
    (void)obj;
}

static void dtor_block_spent_outputs(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_block_spent_outputs_t *r = (nif_block_spent_outputs_t *)obj;
    if (r->ptr) { btck_block_spent_outputs_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_transaction_spent_outputs(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_transaction_spent_outputs_t *r = (nif_transaction_spent_outputs_t *)obj;
    if (r->ptr) { btck_transaction_spent_outputs_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_transaction(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_transaction_t *r = (nif_transaction_t *)obj;
    if (r->ptr) { btck_transaction_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_transaction_output(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_transaction_output_t *r = (nif_transaction_output_t *)obj;
    if (r->ptr) { btck_transaction_output_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_transaction_input(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_transaction_input_t *r = (nif_transaction_input_t *)obj;
    if (r->ptr) { btck_transaction_input_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_transaction_out_point(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_transaction_out_point_t *r = (nif_transaction_out_point_t *)obj;
    if (r->ptr) { btck_transaction_out_point_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_txid(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_txid_t *r = (nif_txid_t *)obj;
    if (r->ptr) { btck_txid_destroy(r->ptr); r->ptr = NULL; }
}

/* Coin is a view - not owned */
static void dtor_coin(ErlNifEnv *env, void *obj) {
    (void)env;
    (void)obj;
}

static void dtor_script_pubkey(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_script_pubkey_t *r = (nif_script_pubkey_t *)obj;
    if (r->ptr) { btck_script_pubkey_destroy(r->ptr); r->ptr = NULL; }
}

static void dtor_precomputed_tx_data(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_precomputed_tx_data_t *r = (nif_precomputed_tx_data_t *)obj;
    if (r->ptr) { btck_precomputed_transaction_data_destroy(r->ptr); r->ptr = NULL; }
}

/* ConsensusParams is a view from ChainParameters - not owned */
static void dtor_consensus_params(ErlNifEnv *env, void *obj) {
    (void)env;
    (void)obj;
}

static void dtor_logging_connection(ErlNifEnv *env, void *obj) {
    (void)env;
    nif_logging_connection_t *r = (nif_logging_connection_t *)obj;
    if (r->ptr) { btck_logging_connection_destroy(r->ptr); r->ptr = NULL; }
}

/* ============================================================================
 * Helper macros
 * ============================================================================ */

#define ATOM(name) enif_make_atom(env, name)
#define OK_TUPLE(val) enif_make_tuple2(env, ATOM("ok"), val)
#define ERROR_TUPLE(reason) enif_make_tuple2(env, ATOM("error"), ATOM(reason))
#define ERROR_TUPLE_MSG(msg) enif_make_tuple2(env, ATOM("error"), \
    enif_make_string(env, msg, ERL_NIF_LATIN1))
#define BADARG enif_make_badarg(env)

/* Make a resource term and release our reference (caller keeps the term ref) */
static ERL_NIF_TERM make_resource_term(ErlNifEnv *env, void *obj) {
    ERL_NIF_TERM term = enif_make_resource(env, obj);
    enif_release_resource(obj);
    return term;
}

/* ============================================================================
 * NIF function implementations - Phase 2: Context & Chain Setup
 * ============================================================================ */

/**
 * chain_params_create(chain_type :: atom()) -> {:ok, reference()} | {:error, reason}
 *
 * chain_type: :mainnet | :testnet | :testnet4 | :signet | :regtest
 */
static ERL_NIF_TERM nif_chain_params_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;
    char atom_buf[32];

    if (!enif_get_atom(env, argv[0], atom_buf, sizeof(atom_buf), ERL_NIF_LATIN1)) {
        return BADARG;
    }

    btck_ChainType chain_type;
    if (strcmp(atom_buf, "mainnet") == 0) {
        chain_type = btck_ChainType_MAINNET;
    } else if (strcmp(atom_buf, "testnet") == 0) {
        chain_type = btck_ChainType_TESTNET;
    } else if (strcmp(atom_buf, "testnet4") == 0) {
        chain_type = btck_ChainType_TESTNET_4;
    } else if (strcmp(atom_buf, "signet") == 0) {
        chain_type = btck_ChainType_SIGNET;
    } else if (strcmp(atom_buf, "regtest") == 0) {
        chain_type = btck_ChainType_REGTEST;
    } else {
        return ERROR_TUPLE("invalid_chain_type");
    }

    btck_ChainParameters *params = btck_chain_parameters_create(chain_type);
    if (!params) {
        return ERROR_TUPLE("chain_params_creation_failed");
    }

    nif_chain_params_t *res = enif_alloc_resource(res_chain_params, sizeof(nif_chain_params_t));
    res->ptr = params;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * context_options_create() -> {:ok, reference()}
 */
static ERL_NIF_TERM nif_context_options_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;
    (void)argv;

    btck_ContextOptions *opts = btck_context_options_create();
    if (!opts) {
        return ERROR_TUPLE("context_options_creation_failed");
    }

    nif_context_options_t *res = enif_alloc_resource(res_context_options, sizeof(nif_context_options_t));
    res->ptr = opts;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * context_options_set_chainparams(opts :: reference(), params :: reference()) -> :ok | {:error, reason}
 */
static ERL_NIF_TERM nif_context_options_set_chainparams(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_context_options_t *opts_res;
    nif_chain_params_t *params_res;

    if (!enif_get_resource(env, argv[0], res_context_options, (void **)&opts_res)) {
        return BADARG;
    }
    if (!enif_get_resource(env, argv[1], res_chain_params, (void **)&params_res)) {
        return BADARG;
    }
    if (!opts_res->ptr || !params_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_context_options_set_chainparams(opts_res->ptr, params_res->ptr);

    return ATOM("ok");
}

/**
 * context_create(opts :: reference()) -> {:ok, reference()} | {:error, reason}
 */
static ERL_NIF_TERM nif_context_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_context_options_t *opts_res;

    if (!enif_get_resource(env, argv[0], res_context_options, (void **)&opts_res)) {
        return BADARG;
    }
    if (!opts_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_Context *ctx = btck_context_create(opts_res->ptr);
    if (!ctx) {
        return ERROR_TUPLE("context_creation_failed");
    }

    nif_context_t *res = enif_alloc_resource(res_context, sizeof(nif_context_t));
    res->ptr = ctx;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * context_interrupt(ctx :: reference()) -> :ok | {:error, reason}
 */
static ERL_NIF_TERM nif_context_interrupt(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_context_t *ctx_res;

    if (!enif_get_resource(env, argv[0], res_context, (void **)&ctx_res)) {
        return BADARG;
    }
    if (!ctx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    int result = btck_context_interrupt(ctx_res->ptr);
    if (result != 0) {
        return ERROR_TUPLE("interrupt_failed");
    }

    return ATOM("ok");
}

/**
 * chainstate_manager_options_create(ctx, data_dir, blocks_dir) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_chainstate_manager_options_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_context_t *ctx_res;
    ErlNifBinary data_dir_bin, blocks_dir_bin;

    if (!enif_get_resource(env, argv[0], res_context, (void **)&ctx_res)) {
        return BADARG;
    }
    if (!enif_inspect_binary(env, argv[1], &data_dir_bin)) {
        return BADARG;
    }
    if (!enif_inspect_binary(env, argv[2], &blocks_dir_bin)) {
        return BADARG;
    }
    if (!ctx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_ChainstateManagerOptions *opts = btck_chainstate_manager_options_create(
        ctx_res->ptr,
        (const char *)data_dir_bin.data, data_dir_bin.size,
        (const char *)blocks_dir_bin.data, blocks_dir_bin.size
    );

    if (!opts) {
        return ERROR_TUPLE("chainstate_manager_options_creation_failed");
    }

    nif_chainstate_manager_options_t *res = enif_alloc_resource(
        res_chainstate_manager_options, sizeof(nif_chainstate_manager_options_t));
    res->ptr = opts;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * chainstate_manager_options_set_worker_threads(opts, n) -> :ok
 */
static ERL_NIF_TERM nif_chainstate_manager_options_set_worker_threads(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_chainstate_manager_options_t *opts_res;
    int threads;

    if (!enif_get_resource(env, argv[0], res_chainstate_manager_options, (void **)&opts_res)) {
        return BADARG;
    }
    if (!enif_get_int(env, argv[1], &threads)) {
        return BADARG;
    }
    if (!opts_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_chainstate_manager_options_set_worker_threads_num(opts_res->ptr, threads);

    return ATOM("ok");
}

/**
 * chainstate_manager_create(opts) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_chainstate_manager_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_chainstate_manager_options_t *opts_res;

    if (!enif_get_resource(env, argv[0], res_chainstate_manager_options, (void **)&opts_res)) {
        return BADARG;
    }
    if (!opts_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_ChainstateManager *chainman = btck_chainstate_manager_create(opts_res->ptr);
    if (!chainman) {
        return ERROR_TUPLE("chainstate_manager_creation_failed");
    }

    nif_chainstate_manager_t *res = enif_alloc_resource(
        res_chainstate_manager, sizeof(nif_chainstate_manager_t));
    res->ptr = chainman;

    return OK_TUPLE(make_resource_term(env, res));
}

/* ============================================================================
 * NIF function implementations - Phase 3: Block & Transaction Parsing
 * ============================================================================ */

/**
 * Callback for btck_*_to_bytes serialization.
 * Appends bytes to a dynamically growing buffer.
 */
typedef struct {
    unsigned char *data;
    size_t len;
    size_t cap;
} write_buffer_t;

static int write_bytes_callback(const void *bytes, size_t size, void *userdata) {
    write_buffer_t *buf = (write_buffer_t *)userdata;
    if (buf->len + size > buf->cap) {
        size_t new_cap = (buf->cap == 0) ? 4096 : buf->cap * 2;
        while (new_cap < buf->len + size) new_cap *= 2;
        unsigned char *new_data = enif_realloc(buf->data, new_cap);
        if (!new_data) return -1;
        buf->data = new_data;
        buf->cap = new_cap;
    }
    memcpy(buf->data + buf->len, bytes, size);
    buf->len += size;
    return 0;
}

/**
 * transaction_create(raw_bytes :: binary()) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    ErlNifBinary bin;
    if (!enif_inspect_binary(env, argv[0], &bin)) {
        return BADARG;
    }

    btck_Transaction *tx = btck_transaction_create(bin.data, bin.size);
    if (!tx) {
        return ERROR_TUPLE("invalid_transaction");
    }

    nif_transaction_t *res = enif_alloc_resource(res_transaction, sizeof(nif_transaction_t));
    res->ptr = tx;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * transaction_to_bytes(tx :: reference()) -> {:ok, binary()} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_to_bytes(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_t *tx_res;
    if (!enif_get_resource(env, argv[0], res_transaction, (void **)&tx_res)) {
        return BADARG;
    }
    if (!tx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    write_buffer_t buf = {NULL, 0, 0};
    int result = btck_transaction_to_bytes(tx_res->ptr, write_bytes_callback, &buf);
    if (result != 0 || buf.data == NULL) {
        if (buf.data) enif_free(buf.data);
        return ERROR_TUPLE("serialization_failed");
    }

    ERL_NIF_TERM bin_term;
    unsigned char *out = enif_make_new_binary(env, buf.len, &bin_term);
    memcpy(out, buf.data, buf.len);
    enif_free(buf.data);

    return OK_TUPLE(bin_term);
}

/**
 * transaction_get_txid(tx :: reference()) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_get_txid(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_t *tx_res;
    if (!enif_get_resource(env, argv[0], res_transaction, (void **)&tx_res)) {
        return BADARG;
    }
    if (!tx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_Txid *txid = btck_transaction_get_txid(tx_res->ptr);
    if (!txid) {
        return ERROR_TUPLE("txid_retrieval_failed");
    }

    btck_Txid *owned = btck_txid_copy(txid);
    if (!owned) {
        return ERROR_TUPLE("txid_copy_failed");
    }

    nif_txid_t *res = enif_alloc_resource(res_txid, sizeof(nif_txid_t));
    res->ptr = owned;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * transaction_count_inputs(tx) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_transaction_count_inputs(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_t *tx_res;
    if (!enif_get_resource(env, argv[0], res_transaction, (void **)&tx_res)) {
        return BADARG;
    }
    if (!tx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    size_t count = btck_transaction_count_inputs(tx_res->ptr);
    return OK_TUPLE(enif_make_uint64(env, (ErlNifUInt64)count));
}

/**
 * transaction_count_outputs(tx) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_transaction_count_outputs(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_t *tx_res;
    if (!enif_get_resource(env, argv[0], res_transaction, (void **)&tx_res)) {
        return BADARG;
    }
    if (!tx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    size_t count = btck_transaction_count_outputs(tx_res->ptr);
    return OK_TUPLE(enif_make_uint64(env, (ErlNifUInt64)count));
}

/**
 * transaction_get_output_at(tx, index) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_get_output_at(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_t *tx_res;
    unsigned int index;

    if (!enif_get_resource(env, argv[0], res_transaction, (void **)&tx_res)) {
        return BADARG;
    }
    if (!enif_get_uint(env, argv[1], &index)) {
        return BADARG;
    }
    if (!tx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    size_t count = btck_transaction_count_outputs(tx_res->ptr);
    if (index >= count) {
        return ERROR_TUPLE("index_out_of_bounds");
    }

    const btck_TransactionOutput *output = btck_transaction_get_output_at(tx_res->ptr, (size_t)index);
    if (!output) {
        return ERROR_TUPLE("output_retrieval_failed");
    }

    /* Copy the output so we own it */
    btck_TransactionOutput *owned = btck_transaction_output_copy(output);
    if (!owned) {
        return ERROR_TUPLE("output_copy_failed");
    }

    nif_transaction_output_t *res = enif_alloc_resource(res_transaction_output, sizeof(nif_transaction_output_t));
    res->ptr = owned;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * transaction_get_input_at(tx, index) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_get_input_at(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_t *tx_res;
    unsigned int index;

    if (!enif_get_resource(env, argv[0], res_transaction, (void **)&tx_res)) {
        return BADARG;
    }
    if (!enif_get_uint(env, argv[1], &index)) {
        return BADARG;
    }
    if (!tx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    size_t count = btck_transaction_count_inputs(tx_res->ptr);
    if (index >= count) {
        return ERROR_TUPLE("index_out_of_bounds");
    }

    const btck_TransactionInput *input = btck_transaction_get_input_at(tx_res->ptr, (size_t)index);
    if (!input) {
        return ERROR_TUPLE("input_retrieval_failed");
    }

    /* Copy the input so we own it */
    btck_TransactionInput *owned = btck_transaction_input_copy(input);
    if (!owned) {
        return ERROR_TUPLE("input_copy_failed");
    }

    nif_transaction_input_t *res = enif_alloc_resource(res_transaction_input, sizeof(nif_transaction_input_t));
    res->ptr = owned;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * transaction_input_get_outpoint(input) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_input_get_outpoint(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_input_t *input_res;
    if (!enif_get_resource(env, argv[0], res_transaction_input, (void **)&input_res)) {
        return BADARG;
    }
    if (!input_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_TransactionOutPoint *outpoint = btck_transaction_input_get_out_point(input_res->ptr);
    if (!outpoint) {
        return ERROR_TUPLE("outpoint_retrieval_failed");
    }

    btck_TransactionOutPoint *owned = btck_transaction_out_point_copy(outpoint);
    if (!owned) {
        return ERROR_TUPLE("outpoint_copy_failed");
    }

    nif_transaction_out_point_t *res = enif_alloc_resource(
        res_transaction_out_point, sizeof(nif_transaction_out_point_t));
    res->ptr = owned;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * transaction_input_get_sequence(input) -> {:ok, integer()} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_input_get_sequence(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_input_t *input_res;
    if (!enif_get_resource(env, argv[0], res_transaction_input, (void **)&input_res)) {
        return BADARG;
    }
    if (!input_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    uint32_t sequence = btck_transaction_input_get_sequence(input_res->ptr);
    return OK_TUPLE(enif_make_uint(env, sequence));
}

/**
 * transaction_outpoint_get_index(outpoint) -> {:ok, integer()} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_outpoint_get_index(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_out_point_t *outpoint_res;
    if (!enif_get_resource(env, argv[0], res_transaction_out_point, (void **)&outpoint_res)) {
        return BADARG;
    }
    if (!outpoint_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    uint32_t index = btck_transaction_out_point_get_index(outpoint_res->ptr);
    return OK_TUPLE(enif_make_uint(env, index));
}

/**
 * transaction_outpoint_get_txid(outpoint) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_outpoint_get_txid(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_out_point_t *outpoint_res;
    if (!enif_get_resource(env, argv[0], res_transaction_out_point, (void **)&outpoint_res)) {
        return BADARG;
    }
    if (!outpoint_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_Txid *txid = btck_transaction_out_point_get_txid(outpoint_res->ptr);
    if (!txid) {
        return ERROR_TUPLE("txid_retrieval_failed");
    }

    btck_Txid *owned = btck_txid_copy(txid);
    if (!owned) {
        return ERROR_TUPLE("txid_copy_failed");
    }

    nif_txid_t *res = enif_alloc_resource(res_txid, sizeof(nif_txid_t));
    res->ptr = owned;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * transaction_get_locktime(tx) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_transaction_get_locktime(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_t *tx_res;
    if (!enif_get_resource(env, argv[0], res_transaction, (void **)&tx_res)) {
        return BADARG;
    }
    if (!tx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    uint32_t locktime = btck_transaction_get_locktime(tx_res->ptr);
    return OK_TUPLE(enif_make_uint(env, locktime));
}


/**
 * transaction_output_create(script_pubkey, amount) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_transaction_output_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_script_pubkey_t *script_res;
    ErlNifSInt64 amount;

    if (!enif_get_resource(env, argv[0], res_script_pubkey, (void **)&script_res)) {
        return BADARG;
    }
    if (!enif_get_int64(env, argv[1], &amount)) {
        return BADARG;
    }
    if (!script_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }
    if (amount < 0) {
        return ERROR_TUPLE("invalid_amount");
    }

    btck_TransactionOutput *output = btck_transaction_output_create(
        script_res->ptr,
        (int64_t)amount
    );
    if (!output) {
        return ERROR_TUPLE("transaction_output_creation_failed");
    }

    nif_transaction_output_t *res = enif_alloc_resource(
        res_transaction_output,
        sizeof(nif_transaction_output_t)
    );
    res->ptr = output;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * transaction_output_get_script_pubkey(output) -> {:ok, ref}
 */
static ERL_NIF_TERM nif_transaction_output_get_script_pubkey(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_output_t *out_res;
    if (!enif_get_resource(env, argv[0], res_transaction_output, (void **)&out_res)) {
        return BADARG;
    }
    if (!out_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_ScriptPubkey *spk = btck_transaction_output_get_script_pubkey(out_res->ptr);
    if (!spk) {
        return ERROR_TUPLE("script_pubkey_retrieval_failed");
    }

    /* Copy to own it */
    btck_ScriptPubkey *owned = btck_script_pubkey_copy(spk);
    if (!owned) {
        return ERROR_TUPLE("script_pubkey_copy_failed");
    }

    nif_script_pubkey_t *res = enif_alloc_resource(res_script_pubkey, sizeof(nif_script_pubkey_t));
    res->ptr = owned;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * transaction_output_get_amount(output) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_transaction_output_get_amount(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_output_t *out_res;
    if (!enif_get_resource(env, argv[0], res_transaction_output, (void **)&out_res)) {
        return BADARG;
    }
    if (!out_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    int64_t amount = btck_transaction_output_get_amount(out_res->ptr);
    return OK_TUPLE(enif_make_int64(env, (ErlNifSInt64)amount));
}

/**
 * block_create(raw_bytes :: binary()) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_block_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    ErlNifBinary bin;
    if (!enif_inspect_binary(env, argv[0], &bin)) {
        return BADARG;
    }

    btck_Block *block = btck_block_create(bin.data, bin.size);
    if (!block) {
        return ERROR_TUPLE("invalid_block");
    }

    nif_block_t *res = enif_alloc_resource(res_block, sizeof(nif_block_t));
    res->ptr = block;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_get_hash(block) -> {:ok, ref}
 */
static ERL_NIF_TERM nif_block_get_hash(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_t *block_res;
    if (!enif_get_resource(env, argv[0], res_block, (void **)&block_res)) {
        return BADARG;
    }
    if (!block_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_BlockHash *hash = btck_block_get_hash(block_res->ptr);
    if (!hash) {
        return ERROR_TUPLE("hash_retrieval_failed");
    }

    nif_block_hash_t *res = enif_alloc_resource(res_block_hash, sizeof(nif_block_hash_t));
    res->ptr = hash;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_get_header(block) -> {:ok, ref}
 */
static ERL_NIF_TERM nif_block_get_header(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_t *block_res;
    if (!enif_get_resource(env, argv[0], res_block, (void **)&block_res)) {
        return BADARG;
    }
    if (!block_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_BlockHeader *header = btck_block_get_header(block_res->ptr);
    if (!header) {
        return ERROR_TUPLE("header_retrieval_failed");
    }

    nif_block_header_t *res = enif_alloc_resource(res_block_header, sizeof(nif_block_header_t));
    res->ptr = header;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_count_transactions(block) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_block_count_transactions(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_t *block_res;
    if (!enif_get_resource(env, argv[0], res_block, (void **)&block_res)) {
        return BADARG;
    }
    if (!block_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    size_t count = btck_block_count_transactions(block_res->ptr);
    return OK_TUPLE(enif_make_uint64(env, (ErlNifUInt64)count));
}

/**
 * block_get_transaction_at(block, index) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_block_get_transaction_at(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_t *block_res;
    unsigned int index;

    if (!enif_get_resource(env, argv[0], res_block, (void **)&block_res)) {
        return BADARG;
    }
    if (!enif_get_uint(env, argv[1], &index)) {
        return BADARG;
    }
    if (!block_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    size_t count = btck_block_count_transactions(block_res->ptr);
    if (index >= count) {
        return ERROR_TUPLE("index_out_of_bounds");
    }

    const btck_Transaction *tx = btck_block_get_transaction_at(block_res->ptr, (size_t)index);
    if (!tx) {
        return ERROR_TUPLE("transaction_retrieval_failed");
    }

    /* Copy since block owns the transaction */
    btck_Transaction *owned = btck_transaction_copy(tx);
    if (!owned) {
        return ERROR_TUPLE("transaction_copy_failed");
    }

    nif_transaction_t *res = enif_alloc_resource(res_transaction, sizeof(nif_transaction_t));
    res->ptr = owned;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_to_bytes(block) -> {:ok, binary()} | {:error, reason}
 */
static ERL_NIF_TERM nif_block_to_bytes(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_t *block_res;
    if (!enif_get_resource(env, argv[0], res_block, (void **)&block_res)) {
        return BADARG;
    }
    if (!block_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    write_buffer_t buf = {NULL, 0, 0};
    int result = btck_block_to_bytes(block_res->ptr, write_bytes_callback, &buf);
    if (result != 0 || buf.data == NULL) {
        if (buf.data) enif_free(buf.data);
        return ERROR_TUPLE("serialization_failed");
    }

    ERL_NIF_TERM bin_term;
    unsigned char *out = enif_make_new_binary(env, buf.len, &bin_term);
    memcpy(out, buf.data, buf.len);
    enif_free(buf.data);

    return OK_TUPLE(bin_term);
}

/**
 * block_hash_create(raw_32_bytes :: binary()) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_block_hash_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    ErlNifBinary bin;
    if (!enif_inspect_binary(env, argv[0], &bin)) {
        return BADARG;
    }
    if (bin.size != 32) {
        return ERROR_TUPLE("invalid_hash_length");
    }

    btck_BlockHash *hash = btck_block_hash_create(bin.data);
    if (!hash) {
        return ERROR_TUPLE("block_hash_creation_failed");
    }

    nif_block_hash_t *res = enif_alloc_resource(res_block_hash, sizeof(nif_block_hash_t));
    res->ptr = hash;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_hash_to_bytes(hash) -> {:ok, binary()}
 */
static ERL_NIF_TERM nif_block_hash_to_bytes(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_hash_t *hash_res;
    if (!enif_get_resource(env, argv[0], res_block_hash, (void **)&hash_res)) {
        return BADARG;
    }
    if (!hash_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    ERL_NIF_TERM bin_term;
    unsigned char *out = enif_make_new_binary(env, 32, &bin_term);
    btck_block_hash_to_bytes(hash_res->ptr, out);

    return OK_TUPLE(bin_term);
}

/**
 * block_hash_equals(h1, h2) -> boolean()
 */
static ERL_NIF_TERM nif_block_hash_equals(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_hash_t *h1_res, *h2_res;
    if (!enif_get_resource(env, argv[0], res_block_hash, (void **)&h1_res)) {
        return BADARG;
    }
    if (!enif_get_resource(env, argv[1], res_block_hash, (void **)&h2_res)) {
        return BADARG;
    }
    if (!h1_res->ptr || !h2_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    int eq = btck_block_hash_equals(h1_res->ptr, h2_res->ptr);
    return eq ? ATOM("true") : ATOM("false");
}

/**
 * block_header_create(raw_bytes :: binary()) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_block_header_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    ErlNifBinary bin;
    if (!enif_inspect_binary(env, argv[0], &bin)) {
        return BADARG;
    }

    btck_BlockHeader *header = btck_block_header_create(bin.data, bin.size);
    if (!header) {
        return ERROR_TUPLE("invalid_block_header");
    }

    nif_block_header_t *res = enif_alloc_resource(res_block_header, sizeof(nif_block_header_t));
    res->ptr = header;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_header_get_hash(header) -> {:ok, ref}
 */
static ERL_NIF_TERM nif_block_header_get_hash(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_header_t *hdr_res;
    if (!enif_get_resource(env, argv[0], res_block_header, (void **)&hdr_res)) {
        return BADARG;
    }
    if (!hdr_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_BlockHash *hash = btck_block_header_get_hash(hdr_res->ptr);
    if (!hash) {
        return ERROR_TUPLE("hash_retrieval_failed");
    }

    nif_block_hash_t *res = enif_alloc_resource(res_block_hash, sizeof(nif_block_hash_t));
    res->ptr = hash;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_header_get_prev_hash(header) -> {:ok, ref}
 */
static ERL_NIF_TERM nif_block_header_get_prev_hash(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_header_t *hdr_res;
    if (!enif_get_resource(env, argv[0], res_block_header, (void **)&hdr_res)) {
        return BADARG;
    }
    if (!hdr_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_BlockHash *hash = btck_block_header_get_prev_hash(hdr_res->ptr);
    if (!hash) {
        return ERROR_TUPLE("hash_retrieval_failed");
    }

    /* Copy since header owns it */
    btck_BlockHash *owned = btck_block_hash_copy(hash);
    if (!owned) {
        return ERROR_TUPLE("hash_copy_failed");
    }

    nif_block_hash_t *res = enif_alloc_resource(res_block_hash, sizeof(nif_block_hash_t));
    res->ptr = owned;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_header_get_timestamp(header) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_block_header_get_timestamp(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_header_t *hdr_res;
    if (!enif_get_resource(env, argv[0], res_block_header, (void **)&hdr_res)) {
        return BADARG;
    }
    if (!hdr_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    uint32_t ts = btck_block_header_get_timestamp(hdr_res->ptr);
    return OK_TUPLE(enif_make_uint(env, ts));
}

/**
 * block_header_get_bits(header) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_block_header_get_bits(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_header_t *hdr_res;
    if (!enif_get_resource(env, argv[0], res_block_header, (void **)&hdr_res)) {
        return BADARG;
    }
    if (!hdr_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    uint32_t bits = btck_block_header_get_bits(hdr_res->ptr);
    return OK_TUPLE(enif_make_uint(env, bits));
}

/**
 * block_header_get_version(header) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_block_header_get_version(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_header_t *hdr_res;
    if (!enif_get_resource(env, argv[0], res_block_header, (void **)&hdr_res)) {
        return BADARG;
    }
    if (!hdr_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    int32_t version = btck_block_header_get_version(hdr_res->ptr);
    return OK_TUPLE(enif_make_int(env, version));
}

/**
 * block_header_get_nonce(header) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_block_header_get_nonce(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_header_t *hdr_res;
    if (!enif_get_resource(env, argv[0], res_block_header, (void **)&hdr_res)) {
        return BADARG;
    }
    if (!hdr_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    uint32_t nonce = btck_block_header_get_nonce(hdr_res->ptr);
    return OK_TUPLE(enif_make_uint(env, nonce));
}

/**
 * block_header_to_bytes(header) -> {:ok, binary()} (80 bytes)
 */
static ERL_NIF_TERM nif_block_header_to_bytes(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_header_t *hdr_res;
    if (!enif_get_resource(env, argv[0], res_block_header, (void **)&hdr_res)) {
        return BADARG;
    }
    if (!hdr_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    ERL_NIF_TERM bin_term;
    unsigned char *out = enif_make_new_binary(env, 80, &bin_term);
    int result = btck_block_header_to_bytes(hdr_res->ptr, out);
    if (result != 0) {
        return ERROR_TUPLE("serialization_failed");
    }

    return OK_TUPLE(bin_term);
}

/**
 * script_pubkey_create(raw_bytes :: binary()) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_script_pubkey_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    ErlNifBinary bin;
    if (!enif_inspect_binary(env, argv[0], &bin)) {
        return BADARG;
    }

    btck_ScriptPubkey *spk = btck_script_pubkey_create(bin.data, bin.size);
    if (!spk) {
        return ERROR_TUPLE("invalid_script_pubkey");
    }

    nif_script_pubkey_t *res = enif_alloc_resource(res_script_pubkey, sizeof(nif_script_pubkey_t));
    res->ptr = spk;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * script_pubkey_to_bytes(script) -> {:ok, binary()}
 */
static ERL_NIF_TERM nif_script_pubkey_to_bytes(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_script_pubkey_t *spk_res;
    if (!enif_get_resource(env, argv[0], res_script_pubkey, (void **)&spk_res)) {
        return BADARG;
    }
    if (!spk_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    write_buffer_t buf = {NULL, 0, 0};
    int result = btck_script_pubkey_to_bytes(spk_res->ptr, write_bytes_callback, &buf);
    if (result != 0 || buf.data == NULL) {
        if (buf.data) enif_free(buf.data);
        return ERROR_TUPLE("serialization_failed");
    }

    ERL_NIF_TERM bin_term;
    unsigned char *out = enif_make_new_binary(env, buf.len, &bin_term);
    memcpy(out, buf.data, buf.len);
    enif_free(buf.data);

    return OK_TUPLE(bin_term);
}

/**
 * txid_to_bytes(txid) -> {:ok, binary()} (32 bytes)
 */
static ERL_NIF_TERM nif_txid_to_bytes(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_txid_t *txid_res;
    if (!enif_get_resource(env, argv[0], res_txid, (void **)&txid_res)) {
        return BADARG;
    }
    if (!txid_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    ERL_NIF_TERM bin_term;
    unsigned char *out = enif_make_new_binary(env, 32, &bin_term);
    btck_txid_to_bytes(txid_res->ptr, out);

    return OK_TUPLE(bin_term);
}

/**
 * txid_equals(txid1, txid2) -> boolean()
 */
static ERL_NIF_TERM nif_txid_equals(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_txid_t *t1_res, *t2_res;
    if (!enif_get_resource(env, argv[0], res_txid, (void **)&t1_res)) {
        return BADARG;
    }
    if (!enif_get_resource(env, argv[1], res_txid, (void **)&t2_res)) {
        return BADARG;
    }
    if (!t1_res->ptr || !t2_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    int eq = btck_txid_equals(t1_res->ptr, t2_res->ptr);
    return eq ? ATOM("true") : ATOM("false");
}

/* ============================================================================
 * NIF function implementations - Phase 4: Script Verification
 * ============================================================================ */

/**
 * precomputed_transaction_data_create(tx, spent_outputs_list) -> {:ok, ref} | {:error, reason}
 *
 * spent_outputs_list: list of transaction_output resources
 */
static ERL_NIF_TERM nif_precomputed_transaction_data_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_transaction_t *tx_res;
    if (!enif_get_resource(env, argv[0], res_transaction, (void **)&tx_res)) {
        return BADARG;
    }
    if (!tx_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    /* Get the list of spent outputs */
    unsigned int list_len;
    if (!enif_get_list_length(env, argv[1], &list_len)) {
        return BADARG;
    }

    const btck_TransactionOutput **outputs = NULL;
    if (list_len > 0) {
        outputs = enif_alloc(sizeof(btck_TransactionOutput *) * list_len);
        if (!outputs) {
            return ERROR_TUPLE("allocation_failed");
        }

        ERL_NIF_TERM head, tail = argv[1];
        for (unsigned int i = 0; i < list_len; i++) {
            if (!enif_get_list_cell(env, tail, &head, &tail)) {
                enif_free(outputs);
                return BADARG;
            }
            nif_transaction_output_t *out_res;
            if (!enif_get_resource(env, head, res_transaction_output, (void **)&out_res)) {
                enif_free(outputs);
                return BADARG;
            }
            if (!out_res->ptr) {
                enif_free(outputs);
                return ERROR_TUPLE("null_resource");
            }
            outputs[i] = out_res->ptr;
        }
    }

    btck_PrecomputedTransactionData *ptd = btck_precomputed_transaction_data_create(
        tx_res->ptr,
        (const btck_TransactionOutput **)outputs,
        (size_t)list_len
    );

    if (outputs) enif_free(outputs);

    if (!ptd) {
        return ERROR_TUPLE("precomputed_data_creation_failed");
    }

    nif_precomputed_tx_data_t *res = enif_alloc_resource(res_precomputed_tx_data, sizeof(nif_precomputed_tx_data_t));
    res->ptr = ptd;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * script_pubkey_verify(script, amount, tx, precomputed, input_idx, flags)
 *   -> :ok | {:error, :invalid} | {:error, :invalid_flags} | {:error, :spent_outputs_required}
 */
static ERL_NIF_TERM nif_script_pubkey_verify(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_script_pubkey_t *spk_res;
    nif_transaction_t *tx_res;
    nif_precomputed_tx_data_t *ptd_res;
    ErlNifSInt64 amount;
    unsigned int input_idx;
    unsigned int flags;

    if (!enif_get_resource(env, argv[0], res_script_pubkey, (void **)&spk_res)) return BADARG;
    if (!enif_get_int64(env, argv[1], &amount)) return BADARG;
    if (!enif_get_resource(env, argv[2], res_transaction, (void **)&tx_res)) return BADARG;
    if (!enif_get_resource(env, argv[3], res_precomputed_tx_data, (void **)&ptd_res)) return BADARG;
    if (!enif_get_uint(env, argv[4], &input_idx)) return BADARG;
    if (!enif_get_uint(env, argv[5], &flags)) return BADARG;

    if (!spk_res->ptr || !tx_res->ptr || !ptd_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_ScriptVerifyStatus status;
    int result = btck_script_pubkey_verify(
        spk_res->ptr,
        (int64_t)amount,
        tx_res->ptr,
        ptd_res->ptr,
        input_idx,
        (btck_ScriptVerificationFlags)flags,
        &status
    );

    if (result != 0) {
        /* Script verification passed */
        return ATOM("ok");
    }

    /* Verification failed - check status for more info */
    switch (status) {
        case btck_ScriptVerifyStatus_ERROR_INVALID_FLAGS_COMBINATION:
            return ERROR_TUPLE("invalid_flags_combination");
        case btck_ScriptVerifyStatus_ERROR_SPENT_OUTPUTS_REQUIRED:
            return ERROR_TUPLE("spent_outputs_required");
        default:
            return ERROR_TUPLE("invalid_script");
    }
}

/* ============================================================================
 * NIF function implementations - Phase 5: Block Validation
 * ============================================================================ */

/**
 * block_validation_state_create() -> {:ok, ref}
 */
static ERL_NIF_TERM nif_block_validation_state_create(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;
    (void)argv;

    btck_BlockValidationState *state = btck_block_validation_state_create();
    if (!state) {
        return ERROR_TUPLE("validation_state_creation_failed");
    }

    nif_block_validation_state_t *res = enif_alloc_resource(
        res_block_validation_state, sizeof(nif_block_validation_state_t));
    res->ptr = state;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_check(block, consensus_params, flags, state) -> :ok | {:error, reason}
 */
static ERL_NIF_TERM nif_block_check(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_t *block_res;
    nif_consensus_params_t *params_res;
    unsigned int flags;
    nif_block_validation_state_t *state_res;

    if (!enif_get_resource(env, argv[0], res_block, (void **)&block_res)) return BADARG;
    if (!enif_get_resource(env, argv[1], res_consensus_params, (void **)&params_res)) return BADARG;
    if (!enif_get_uint(env, argv[2], &flags)) return BADARG;
    if (!enif_get_resource(env, argv[3], res_block_validation_state, (void **)&state_res)) return BADARG;

    if (!block_res->ptr || !params_res->ptr || !state_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    int result = btck_block_check(
        block_res->ptr,
        params_res->ptr,
        (btck_BlockCheckFlags)flags,
        state_res->ptr
    );

    if (result != 0) {
        return ATOM("ok");
    }

    return ERROR_TUPLE("block_check_failed");
}

/**
 * block_validation_state_get_mode(state) -> {:ok, atom()}
 */
static ERL_NIF_TERM nif_block_validation_state_get_mode(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_validation_state_t *state_res;
    if (!enif_get_resource(env, argv[0], res_block_validation_state, (void **)&state_res)) {
        return BADARG;
    }
    if (!state_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_ValidationMode mode = btck_block_validation_state_get_validation_mode(state_res->ptr);

    const char *mode_str;
    switch (mode) {
        case btck_ValidationMode_VALID: mode_str = "valid"; break;
        case btck_ValidationMode_INVALID: mode_str = "invalid"; break;
        case btck_ValidationMode_INTERNAL_ERROR: mode_str = "internal_error"; break;
        default: mode_str = "unknown"; break;
    }

    return OK_TUPLE(ATOM(mode_str));
}

/**
 * block_validation_state_get_result(state) -> {:ok, atom()}
 */
static ERL_NIF_TERM nif_block_validation_state_get_result(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_validation_state_t *state_res;
    if (!enif_get_resource(env, argv[0], res_block_validation_state, (void **)&state_res)) {
        return BADARG;
    }
    if (!state_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_BlockValidationResult result = btck_block_validation_state_get_block_validation_result(state_res->ptr);

    const char *result_str;
    switch (result) {
        case btck_BlockValidationResult_UNSET: result_str = "unset"; break;
        case btck_BlockValidationResult_CONSENSUS: result_str = "consensus"; break;
        case btck_BlockValidationResult_CACHED_INVALID: result_str = "cached_invalid"; break;
        case btck_BlockValidationResult_INVALID_HEADER: result_str = "invalid_header"; break;
        case btck_BlockValidationResult_MUTATED: result_str = "mutated"; break;
        case btck_BlockValidationResult_MISSING_PREV: result_str = "missing_prev"; break;
        case btck_BlockValidationResult_INVALID_PREV: result_str = "invalid_prev"; break;
        case btck_BlockValidationResult_TIME_FUTURE: result_str = "time_future"; break;
        case btck_BlockValidationResult_HEADER_LOW_WORK: result_str = "header_low_work"; break;
        default: result_str = "unknown"; break;
    }

    return OK_TUPLE(ATOM(result_str));
}

/**
 * chain_params_get_consensus_params(chain_params) -> {:ok, ref}
 */
static ERL_NIF_TERM nif_chain_params_get_consensus_params(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_chain_params_t *params_res;
    if (!enif_get_resource(env, argv[0], res_chain_params, (void **)&params_res)) {
        return BADARG;
    }
    if (!params_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_ConsensusParams *cp = btck_chain_parameters_get_consensus_params(params_res->ptr);
    if (!cp) {
        return ERROR_TUPLE("consensus_params_retrieval_failed");
    }

    nif_consensus_params_t *res = enif_alloc_resource(res_consensus_params, sizeof(nif_consensus_params_t));
    res->ptr = cp;

    return OK_TUPLE(make_resource_term(env, res));
}

/* ============================================================================
 * NIF function implementations - Phase 6: Chain Traversal
 * ============================================================================ */

/**
 * chainstate_manager_get_best_entry(chainman) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_chainstate_manager_get_best_entry(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_chainstate_manager_t *cm_res;
    if (!enif_get_resource(env, argv[0], res_chainstate_manager, (void **)&cm_res)) {
        return BADARG;
    }
    if (!cm_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_BlockTreeEntry *entry = btck_chainstate_manager_get_best_entry(cm_res->ptr);
    if (!entry) {
        return ERROR_TUPLE("no_best_entry");
    }

    nif_block_tree_entry_t *res = enif_alloc_resource(res_block_tree_entry, sizeof(nif_block_tree_entry_t));
    res->ptr = entry;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * chainstate_manager_get_active_chain(chainman) -> {:ok, ref}
 */
static ERL_NIF_TERM nif_chainstate_manager_get_active_chain(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_chainstate_manager_t *cm_res;
    if (!enif_get_resource(env, argv[0], res_chainstate_manager, (void **)&cm_res)) {
        return BADARG;
    }
    if (!cm_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_Chain *chain = btck_chainstate_manager_get_active_chain(cm_res->ptr);
    if (!chain) {
        return ERROR_TUPLE("no_active_chain");
    }

    nif_chain_t *res = enif_alloc_resource(res_chain, sizeof(nif_chain_t));
    res->ptr = chain;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * chainstate_manager_process_block(chainman, block) -> {:ok, :new | :duplicate} | {:error, reason}
 */
static ERL_NIF_TERM nif_chainstate_manager_process_block(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_chainstate_manager_t *cm_res;
    nif_block_t *block_res;

    if (!enif_get_resource(env, argv[0], res_chainstate_manager, (void **)&cm_res)) return BADARG;
    if (!enif_get_resource(env, argv[1], res_block, (void **)&block_res)) return BADARG;

    if (!cm_res->ptr || !block_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    int new_block = 0;
    int result = btck_chainstate_manager_process_block(cm_res->ptr, block_res->ptr, &new_block);

    if (result != 0) {
        return ERROR_TUPLE("block_rejected");
    }

    return OK_TUPLE(new_block ? ATOM("new") : ATOM("duplicate"));
}

/**
 * chainstate_manager_read_block(chainman, entry) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_chainstate_manager_read_block(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_chainstate_manager_t *cm_res;
    nif_block_tree_entry_t *entry_res;

    if (!enif_get_resource(env, argv[0], res_chainstate_manager, (void **)&cm_res)) return BADARG;
    if (!enif_get_resource(env, argv[1], res_block_tree_entry, (void **)&entry_res)) return BADARG;

    if (!cm_res->ptr || !entry_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    btck_Block *block = btck_block_read(cm_res->ptr, entry_res->ptr);
    if (!block) {
        return ERROR_TUPLE("block_read_failed");
    }

    nif_block_t *res = enif_alloc_resource(res_block, sizeof(nif_block_t));
    res->ptr = block;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * chain_get_height(chain) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_chain_get_height(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_chain_t *chain_res;
    if (!enif_get_resource(env, argv[0], res_chain, (void **)&chain_res)) {
        return BADARG;
    }
    if (!chain_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    int32_t height = btck_chain_get_height(chain_res->ptr);
    return OK_TUPLE(enif_make_int(env, height));
}

/**
 * chain_get_by_height(chain, height) -> {:ok, ref} | {:error, reason}
 */
static ERL_NIF_TERM nif_chain_get_by_height(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_chain_t *chain_res;
    int height;

    if (!enif_get_resource(env, argv[0], res_chain, (void **)&chain_res)) return BADARG;
    if (!enif_get_int(env, argv[1], &height)) return BADARG;
    if (!chain_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_BlockTreeEntry *entry = btck_chain_get_by_height(chain_res->ptr, (int32_t)height);
    if (!entry) {
        return ERROR_TUPLE("height_not_found");
    }

    nif_block_tree_entry_t *res = enif_alloc_resource(res_block_tree_entry, sizeof(nif_block_tree_entry_t));
    res->ptr = entry;

    return OK_TUPLE(make_resource_term(env, res));
}

/**
 * block_tree_entry_get_height(entry) -> {:ok, integer()}
 */
static ERL_NIF_TERM nif_block_tree_entry_get_height(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_tree_entry_t *entry_res;
    if (!enif_get_resource(env, argv[0], res_block_tree_entry, (void **)&entry_res)) {
        return BADARG;
    }
    if (!entry_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    int32_t height = btck_block_tree_entry_get_height(entry_res->ptr);
    return OK_TUPLE(enif_make_int(env, height));
}

/**
 * block_tree_entry_get_block_hash(entry) -> {:ok, ref}
 */
static ERL_NIF_TERM nif_block_tree_entry_get_block_hash(ErlNifEnv *env, int argc, const ERL_NIF_TERM argv[]) {
    (void)argc;

    nif_block_tree_entry_t *entry_res;
    if (!enif_get_resource(env, argv[0], res_block_tree_entry, (void **)&entry_res)) {
        return BADARG;
    }
    if (!entry_res->ptr) {
        return ERROR_TUPLE("null_resource");
    }

    const btck_BlockHash *hash = btck_block_tree_entry_get_block_hash(entry_res->ptr);
    if (!hash) {
        return ERROR_TUPLE("hash_retrieval_failed");
    }

    /* Copy since entry owns it */
    btck_BlockHash *owned = btck_block_hash_copy(hash);
    if (!owned) {
        return ERROR_TUPLE("hash_copy_failed");
    }

    nif_block_hash_t *res = enif_alloc_resource(res_block_hash, sizeof(nif_block_hash_t));
    res->ptr = owned;

    return OK_TUPLE(make_resource_term(env, res));
}

/* ============================================================================
 * NIF function table
 * ============================================================================ */

static ErlNifFunc nif_funcs[] = {
    /* Phase 2: Context & Chain Setup */
    {"nif_chain_params_create", 1, nif_chain_params_create, 0},
    {"nif_context_options_create", 0, nif_context_options_create, 0},
    {"nif_context_options_set_chainparams", 2, nif_context_options_set_chainparams, 0},
    {"nif_context_create", 1, nif_context_create, 0},
    {"nif_context_interrupt", 1, nif_context_interrupt, 0},
    {"nif_chainstate_manager_options_create", 3, nif_chainstate_manager_options_create, 0},
    {"nif_chainstate_manager_options_set_worker_threads", 2, nif_chainstate_manager_options_set_worker_threads, 0},
    {"nif_chainstate_manager_create", 1, nif_chainstate_manager_create, ERL_NIF_DIRTY_JOB_IO_BOUND},

    /* Phase 3: Block & Transaction Parsing */
    {"nif_transaction_create", 1, nif_transaction_create, 0},
    {"nif_transaction_to_bytes", 1, nif_transaction_to_bytes, 0},
    {"nif_transaction_get_txid", 1, nif_transaction_get_txid, 0},
    {"nif_transaction_count_inputs", 1, nif_transaction_count_inputs, 0},
    {"nif_transaction_count_outputs", 1, nif_transaction_count_outputs, 0},
    {"nif_transaction_get_output_at", 2, nif_transaction_get_output_at, 0},
    {"nif_transaction_get_input_at", 2, nif_transaction_get_input_at, 0},
    {"nif_transaction_input_get_outpoint", 1, nif_transaction_input_get_outpoint, 0},
    {"nif_transaction_input_get_sequence", 1, nif_transaction_input_get_sequence, 0},
    {"nif_transaction_outpoint_get_index", 1, nif_transaction_outpoint_get_index, 0},
    {"nif_transaction_outpoint_get_txid", 1, nif_transaction_outpoint_get_txid, 0},
    {"nif_transaction_get_locktime", 1, nif_transaction_get_locktime, 0},
    {"nif_transaction_output_create", 2, nif_transaction_output_create, 0},
    {"nif_transaction_output_get_script_pubkey", 1, nif_transaction_output_get_script_pubkey, 0},
    {"nif_transaction_output_get_amount", 1, nif_transaction_output_get_amount, 0},
    {"nif_block_create", 1, nif_block_create, 0},
    {"nif_block_to_bytes", 1, nif_block_to_bytes, 0},
    {"nif_block_get_hash", 1, nif_block_get_hash, 0},
    {"nif_block_get_header", 1, nif_block_get_header, 0},
    {"nif_block_count_transactions", 1, nif_block_count_transactions, 0},
    {"nif_block_get_transaction_at", 2, nif_block_get_transaction_at, 0},
    {"nif_block_hash_create", 1, nif_block_hash_create, 0},
    {"nif_block_hash_to_bytes", 1, nif_block_hash_to_bytes, 0},
    {"nif_block_hash_equals", 2, nif_block_hash_equals, 0},
    {"nif_block_header_create", 1, nif_block_header_create, 0},
    {"nif_block_header_get_hash", 1, nif_block_header_get_hash, 0},
    {"nif_block_header_get_prev_hash", 1, nif_block_header_get_prev_hash, 0},
    {"nif_block_header_get_timestamp", 1, nif_block_header_get_timestamp, 0},
    {"nif_block_header_get_bits", 1, nif_block_header_get_bits, 0},
    {"nif_block_header_get_version", 1, nif_block_header_get_version, 0},
    {"nif_block_header_get_nonce", 1, nif_block_header_get_nonce, 0},
    {"nif_block_header_to_bytes", 1, nif_block_header_to_bytes, 0},
    {"nif_script_pubkey_create", 1, nif_script_pubkey_create, 0},
    {"nif_script_pubkey_to_bytes", 1, nif_script_pubkey_to_bytes, 0},
    {"nif_txid_to_bytes", 1, nif_txid_to_bytes, 0},
    {"nif_txid_equals", 2, nif_txid_equals, 0},

    /* Phase 4: Script Verification */
    {"nif_precomputed_transaction_data_create", 2, nif_precomputed_transaction_data_create, 0},
    {"nif_script_pubkey_verify", 6, nif_script_pubkey_verify, 0},

    /* Phase 5: Block Validation */
    {"nif_block_validation_state_create", 0, nif_block_validation_state_create, 0},
    {"nif_block_check", 4, nif_block_check, 0},
    {"nif_block_validation_state_get_mode", 1, nif_block_validation_state_get_mode, 0},
    {"nif_block_validation_state_get_result", 1, nif_block_validation_state_get_result, 0},
    {"nif_chain_params_get_consensus_params", 1, nif_chain_params_get_consensus_params, 0},

    /* Phase 6: Chain Traversal */
    {"nif_chainstate_manager_get_best_entry", 1, nif_chainstate_manager_get_best_entry, 0},
    {"nif_chainstate_manager_get_active_chain", 1, nif_chainstate_manager_get_active_chain, 0},
    {"nif_chainstate_manager_process_block", 2, nif_chainstate_manager_process_block, ERL_NIF_DIRTY_JOB_IO_BOUND},
    {"nif_chainstate_manager_read_block", 2, nif_chainstate_manager_read_block, ERL_NIF_DIRTY_JOB_IO_BOUND},
    {"nif_chain_get_height", 1, nif_chain_get_height, 0},
    {"nif_chain_get_by_height", 2, nif_chain_get_by_height, 0},
    {"nif_block_tree_entry_get_height", 1, nif_block_tree_entry_get_height, 0},
    {"nif_block_tree_entry_get_block_hash", 1, nif_block_tree_entry_get_block_hash, 0},
};

/* ============================================================================
 * NIF initialization
 * ============================================================================ */

#define OPEN_RESOURCE(name, dtor) \
    res_##name = enif_open_resource_type(env, NULL, #name, dtor, ERL_NIF_RT_CREATE, NULL); \
    if (!res_##name) return -1;

static int load(ErlNifEnv *env, void **priv_data, ERL_NIF_TERM load_info) {
    (void)priv_data;
    (void)load_info;

    OPEN_RESOURCE(chain_params, dtor_chain_params);
    OPEN_RESOURCE(context_options, dtor_context_options);
    OPEN_RESOURCE(context, dtor_context);
    OPEN_RESOURCE(chainstate_manager_options, dtor_chainstate_manager_options);
    OPEN_RESOURCE(chainstate_manager, dtor_chainstate_manager);
    OPEN_RESOURCE(block, dtor_block);
    OPEN_RESOURCE(block_header, dtor_block_header);
    OPEN_RESOURCE(block_hash, dtor_block_hash);
    OPEN_RESOURCE(block_validation_state, dtor_block_validation_state);
    OPEN_RESOURCE(block_tree_entry, dtor_block_tree_entry);
    OPEN_RESOURCE(chain, dtor_chain);
    OPEN_RESOURCE(block_spent_outputs, dtor_block_spent_outputs);
    OPEN_RESOURCE(transaction_spent_outputs, dtor_transaction_spent_outputs);
    OPEN_RESOURCE(transaction, dtor_transaction);
    OPEN_RESOURCE(transaction_output, dtor_transaction_output);
    OPEN_RESOURCE(transaction_input, dtor_transaction_input);
    OPEN_RESOURCE(transaction_out_point, dtor_transaction_out_point);
    OPEN_RESOURCE(txid, dtor_txid);
    OPEN_RESOURCE(coin, dtor_coin);
    OPEN_RESOURCE(script_pubkey, dtor_script_pubkey);
    OPEN_RESOURCE(precomputed_tx_data, dtor_precomputed_tx_data);
    OPEN_RESOURCE(consensus_params, dtor_consensus_params);
    OPEN_RESOURCE(logging_connection, dtor_logging_connection);

    return 0;
}

static int upgrade(ErlNifEnv *env, void **priv_data, void **old_priv_data, ERL_NIF_TERM load_info) {
    (void)old_priv_data;
    return load(env, priv_data, load_info);
}

ERL_NIF_INIT(Elixir.BitcoinKernel.Nif, nif_funcs, load, NULL, upgrade, NULL)
