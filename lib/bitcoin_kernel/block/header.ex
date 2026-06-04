defmodule BitcoinKernel.Block.Header do
  @moduledoc """
  Parse and inspect Bitcoin block headers.

  Block headers are 80-byte structures containing version, previous hash,
  merkle root, timestamp, bits (difficulty target), and nonce.
  """

  alias BitcoinKernel.Nif
  alias BitcoinKernel.Block.Hash

  defstruct [:ref]

  @opaque t :: %__MODULE__{ref: reference()}

  @doc false
  @spec wrap(reference()) :: t()
  def wrap(ref) when is_reference(ref), do: %__MODULE__{ref: ref}

  @doc false
  @spec unwrap(t()) :: reference()
  def unwrap(%__MODULE__{ref: ref}), do: ref

  @doc "Create a block header from raw serialized bytes."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  def new(raw_bytes) when is_binary(raw_bytes) do
    case Nif.nif_block_header_create(raw_bytes) do
      {:ok, ref} -> {:ok, wrap(ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def new(_), do: {:error, :invalid_block_header_bytes}

  @doc "Get the block hash of this header."
  @spec hash(t()) :: {:ok, Hash.t()} | {:error, atom()}
  def hash(%__MODULE__{ref: ref}) do
    case Nif.nif_block_header_get_hash(ref) do
      {:ok, hash_ref} -> {:ok, Hash.wrap(hash_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def hash(_), do: {:error, :invalid_block_header}

  @doc "Get the block hash as a 32-byte binary."
  @spec hash_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def hash_bytes(header) do
    case hash(header) do
      {:ok, hash} -> Hash.to_bytes(hash)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Get the block hash as user-facing Bitcoin display hex."
  @spec hash_hex(t()) :: {:ok, String.t()} | {:error, atom()}
  def hash_hex(header) do
    case hash(header) do
      {:ok, hash} -> Hash.to_hex(hash)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Get the previous block hash."
  @spec previous_hash(t()) :: {:ok, Hash.t()} | {:error, atom()}
  def previous_hash(%__MODULE__{ref: ref}) do
    case Nif.nif_block_header_get_prev_hash(ref) do
      {:ok, hash_ref} -> {:ok, Hash.wrap(hash_ref)}
      {:error, reason} -> {:error, reason}
    end
  end

  def previous_hash(_), do: {:error, :invalid_block_header}

  @doc "Get the previous block hash as user-facing Bitcoin display hex."
  @spec previous_hash_hex(t()) :: {:ok, String.t()} | {:error, atom()}
  def previous_hash_hex(header) do
    case previous_hash(header) do
      {:ok, hash} -> Hash.to_hex(hash)
      {:error, reason} -> {:error, reason}
    end
  end

  @doc "Get the timestamp (Unix epoch seconds)."
  @spec timestamp(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  def timestamp(%__MODULE__{ref: ref}), do: Nif.nif_block_header_get_timestamp(ref)
  def timestamp(_), do: {:error, :invalid_block_header}

  @doc "Get the difficulty target (compact encoding)."
  @spec bits(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  def bits(%__MODULE__{ref: ref}), do: Nif.nif_block_header_get_bits(ref)
  def bits(_), do: {:error, :invalid_block_header}

  @doc "Get the block version."
  @spec version(t()) :: {:ok, integer()} | {:error, atom()}
  def version(%__MODULE__{ref: ref}), do: Nif.nif_block_header_get_version(ref)
  def version(_), do: {:error, :invalid_block_header}

  @doc "Get the nonce."
  @spec nonce(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  def nonce(%__MODULE__{ref: ref}), do: Nif.nif_block_header_get_nonce(ref)
  def nonce(_), do: {:error, :invalid_block_header}

  @doc "Serialize the header to 80 bytes."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def to_bytes(%__MODULE__{ref: ref}), do: Nif.nif_block_header_to_bytes(ref)
  def to_bytes(_), do: {:error, :invalid_block_header}
end
