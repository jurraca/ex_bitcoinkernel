defmodule BitcoinKernel.HashUtils do
  @moduledoc false

  @spec to_display_hex(binary()) :: String.t()
  def to_display_hex(bytes) when is_binary(bytes) do
    bytes
    |> reverse()
    |> Base.encode16(case: :lower)
  end

  @spec from_display_hex(String.t()) :: {:ok, binary()} | {:error, atom()}
  def from_display_hex(hex) when is_binary(hex) do
    case Base.decode16(hex, case: :mixed) do
      {:ok, bytes} when byte_size(bytes) == 32 -> {:ok, reverse(bytes)}
      {:ok, _} -> {:error, :invalid_hash_length}
      :error -> {:error, :invalid_hex}
    end
  end

  def from_display_hex(_), do: {:error, :invalid_hex}

  defp reverse(bytes) do
    bytes
    |> :binary.bin_to_list()
    |> Enum.reverse()
    |> :binary.list_to_bin()
  end
end
