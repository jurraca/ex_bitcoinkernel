defmodule ExBitcoinkernel.MixProject do
  use Mix.Project

  @version "0.1.0"
  @source_url "https://github.com/yourorg/ex_bitcoinkernel"
  @bitcoin_core_commit "f1344e6c7fd0e32e825f11859bc6dcf4286dc4c5"

  def project do
    [
      app: :ex_bitcoinkernel,
      version: @version,
      elixir: "~> 1.19",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      compilers: [:elixir_make] ++ Mix.compilers(),
      make_targets: ["all"],
      make_clean: ["clean"],
      make_env: %{
        "MIX_ENV" => to_string(Mix.env()),
        "ERTS_INCLUDE_DIR" => erts_include_dir(),
        "BITCOIN_VERSION" => @bitcoin_core_commit
      },

      # Hex package metadata
      description: "Elixir NIF bindings to Bitcoin Core's libbitcoinkernel consensus engine",
      package: package(),
      source_url: @source_url
    ]
  end

  def application do
    [
      extra_applications: [:logger]
    ]
  end

  defp deps do
    [
      {:elixir_make, "~> 0.9", runtime: false}
    ]
  end

  defp package do
    [
      name: "ex_bitcoinkernel",
      licenses: ["MIT"],
      links: %{
        "GitHub" => @source_url,
        "Bitcoin Core" => "https://github.com/bitcoin/bitcoin"
      },
      # Include C source and Makefile, but NOT the bitcoin submodule.
      # The Makefile will fetch it at build time for hex users.
      files: ~w(
        lib c_src/ex_bitcoinkernel_nif.c Makefile
        mix.exs README.md LICENSE .formatter.exs
      )
    ]
  end

  defp erts_include_dir do
    Path.join([:code.root_dir(), "erts-#{:erlang.system_info(:version)}", "include"])
  end
end
