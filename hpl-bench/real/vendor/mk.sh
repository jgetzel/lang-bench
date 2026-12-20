#!/usr/bin/env bash
# Writes CsvV/JsonV/InterpV.lean: ../lean/{Csv,Json,Interp}.lean with Init calls replaced by the copies in Vendor.lean (pasted into the module).
# SET="toNat split repr" (env) picks the families vendored; a program a family does not touch is unchanged.
set -euo pipefail
cd "$(dirname "$0")"
rule() { # file-in file-out sed-expr
  sed -E "$3" "../lean/$1.lean" > "$2.tmp"
  cmp -s "../lean/$1.lean" "$2.tmp" && echo "mk.sh: note: no rule changed $1 (SET=${SET:-})" >&2
  # Vendor.lean goes into the module itself (hpl compiles per module: a cross-module call would not inline)
  n=$(grep -n "^import " "$2.tmp" | tail -1 | cut -d: -f1 || true); n=${n:-0}
  { head -n "$n" "$2.tmp"; cat Vendor.lean; tail -n +"$((n+1))" "$2.tmp"; } > "$2.lean"; rm "$2.tmp"
}
# SET (env, default "toNat split repr"): which families are vendored
SET=${SET:-toNat split repr}
has() { [[ " $SET " == *" $1 "* ]]; }
rules() { # program -> sed script for SET
  has toNat && printf '%s\n' 's/String\.toNat\?/V.toNat?/g' 's/\b([a-z]+)\.toNat\?/(V.toNat? \1)/g'
  has split && [ "$1" != Interp ] && printf '%s\n' 's/\b([a-z]+)\.splitOn ("[^"]*")/(V.splitOn \1 \2)/g'
  if has repr; then case $1 in
    Csv) printf '%s\n' 's/toString /V.natRepr /g' ;;
    Json) printf '%s\n' 's/("[^"]*")\.intercalate/V.intercalate \1/g' 's/\| num n => toString n/| num n => V.intRepr n/' 's/\+\+ toString i/++ V.natRepr i/' ;;
    Interp) printf '%s\n' 's/toString \(([0-9]+) \* n\)/V.natRepr (\1 * n)/g' 's/toString \(14 \+ n\)/V.natRepr (14 + n)/' ;;
  esac; fi
}
for p in Csv Json Interp; do rule $p ${p}V "$(rules $p)"; done
