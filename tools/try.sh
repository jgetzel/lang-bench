#!/usr/bin/env bash
# try.sh PROGRAM ARGS...: runs every binary built for PROGRAM (after ./run.sh --build-only PROGRAM) once with ARGS and prints
#   <build> <seconds> <peak MB> <sha256 of stdout>     one line each; use it to pick a size and to get the sha256 for the spec.
cd "$(dirname "$0")/../$1" || exit 2; stack_kb=8192; . ./spec; ulimit -S -s $stack_kb; B=../build/$1; shift
for b in c-O2 c-O3 rust go haskell lean hpl lean-hand hpl-hand lean-fn hpl-fn cs/aot/out/p "dotnet $B/cs/jit/out/p.dll"; do
  cmd=$b; [[ $b == dotnet* ]] || { [ -x "$B/$b" ] || continue; cmd=$B/$b; }
  sha=$(/usr/bin/env time -o "$B/try.time" -f '%e %M' $cmd "$@" 2>/dev/null | sha256sum | cut -d' ' -f1)
  read -r sec kb < <(tail -1 "$B/try.time")
  [[ $kb =~ ^[0-9]+$ ]] || { printf '%s\tFAILED: %s\n' "${b##* }" "$(head -1 "$B/try.time")"; continue; }
  printf '%s\t%ss\t%sMB\t%s\n' "${b##* }" "$sec" "$((kb / 1024))" "$sha"
done
