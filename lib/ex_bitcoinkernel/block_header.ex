defmodule ExBitcoinkernel.BlockHeader do
  @moduledoc """
  Parse and inspect Bitcoin block headers.

  Block headers are 80-byte structures containing version, prev_hash,
  merkle_root, timestamp, bits (difficulty target), and nonce.

  ## Examples

      {:ok, header} = ExBitcoinkernel.BlockHeader.new(raw_80_bytes)
      {:ok, 1231006505} = ExBitcoinkernel.BlockHeader.timestamp(header)
      {:ok, hash_bytes} = ExBitcoinkernel.BlockHeader.hash_bytes(header)
  """

  alias ExBitcoinkernel.Nif

  @type t :: reference()

  @doc "Create a block header from raw serialized bytes."
  @spec new(binary()) :: {:ok, t()} | {:error, atom()}
  defdelegate new(raw_bytes), to: Nif, as: :nif_block_header_create

  @doc "Get the block hash of this header as a resource."
  @spec get_hash(t()) :: {:ok, reference()} | {:error, atom()}
  defdelegate get_hash(header), to: Nif, as: :nif_block_header_get_hash

  @doc "Get the block hash as a 32-byte binary."
  @spec hash_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  def hash_bytes(header) do
    with {:ok, hash_ref} <- Nif.nif_block_header_get_hash(header),
         {:ok, bytes} <- Nif.nif_block_hash_to_bytes(hash_ref) do
      {:ok, bytes}
    end
  end

  @doc "Get the previous block hash as a resource."
  @spec get_prev_hash(t()) :: {:ok, reference()} | {:error, atom()}
  defdelegate get_prev_hash(header), to: Nif, as: :nif_block_header_get_prev_hash

  @doc "Get the timestamp (Unix epoch seconds)."
  @spec timestamp(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  defdelegate timestamp(header), to: Nif, as: :nif_block_header_get_timestamp

  @doc "Get the difficulty target (compact encoding)."
  @spec bits(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  defdelegate bits(header), to: Nif, as: :nif_block_header_get_bits

  @doc "Get the block version."
  @spec version(t()) :: {:ok, integer()} | {:error, atom()}
  defdelegate version(header), to: Nif, as: :nif_block_header_get_version

  @doc "Get the nonce."
  @spec nonce(t()) :: {:ok, non_neg_integer()} | {:error, atom()}
  defdelegate nonce(header), to: Nif, as: :nif_block_header_get_nonce

  @doc "Serialize the header to 80 bytes."
  @spec to_bytes(t()) :: {:ok, binary()} | {:error, atom()}
  defdelegate to_bytes(header), to: Nif, as: :nif_block_header_to_bytes
end
