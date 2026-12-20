{
  description = "lang-bench: hpl against C, Rust, Go, C# and Haskell. Toolchains pinned by flake.lock.";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/f9a75f41be3a74eab55d3a7679d34ad6cc0da977";
  outputs = { self, nixpkgs }:
    let pkgs = nixpkgs.legacyPackages.x86_64-linux; in {
      devShells.x86_64-linux.default = pkgs.mkShell {
        packages = with pkgs; [
          elan gcc                       # Lean v4.35.0 (lean-toolchain); gcc: glibc headers and the linker for leanc
          llvmPackages.clang rustc go ghc dotnet-sdk_10
          perf python3
          cmake gnumake zstd binutils git curl gnupatch   # runtime/leanrt/leanrt.sh (hpl-ship/runtime/leanrt) builds Lean's runtime as bitcode
          mimalloc jemalloc              # run.sh --alloc: C and Rust with another malloc
          zlib                           # NativeAOT links it
        ];
        DOTNET_CLI_TELEMETRY_OPTOUT = "1";  # local only: nothing is sent
        DOTNET_NOLOGO = "1";
      };
    };
}
