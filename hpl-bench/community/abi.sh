#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
. ../../bench/hplcc.sh
o=out; mkdir -p $o
SPECS="json:cjson:8000:1500 bat:batdata:200000:40000 csv:parsercsv:20000:4000"
for cfg in noclone default; do
  rm -rf hpl/.lake/build
  case $cfg in noclone) k=(-Kargs="-Z disable=clone");; default) k=();; esac
  (cd hpl && lake build -R "${k[@]}" 2>&1) > $o/build.$cfg.log
  grep 'note:' $o/build.$cfg.log | sed 's#^[^ ]*/\([A-Za-z0-9]*\.lean\):#\1:#' | sort > $o/notes.$cfg.txt || true
  [ $cfg = default ] && cp $o/notes.$cfg.txt reports/abi-notes.txt
  for spec in $SPECS; do
    IFS=: read -r prog exe n cn <<<"$spec"; bin=hpl/.lake/build/bin/$exe
    $bin $n > $o/abi.$prog.$cfg.out 2>/dev/null
    cmp -s $o/abi.$prog.noclone.out $o/abi.$prog.$cfg.out || { echo "OUTPUT MISMATCH $prog $cfg" >&2; exit 1; }
    ins=$(perf stat -x, -e instructions:u $bin $n 2>&1 >/dev/null | awk -F, '/instructions/{print $1}')
    printf 'abi\t%s\t%s\t%s\t%s\n' "$prog" "$cfg" "$n" "$ins"
    valgrind --tool=callgrind --callgrind-out-file=$o/abi.$prog.$cfg.cg $bin $cn >/dev/null 2>$o/abi.$prog.$cfg.vg
    callgrind_annotate --threshold=100 $o/abi.$prog.$cfg.cg | tr -d ',' | awk -v p=$prog -v c=$cfg '
      /PROGRAM TOTALS/ {tot=$1}
      $1 ~ /^[0-9]+$/ && $0 ~ /[: ]hpl_([satv][0-9]+_(un)?boxm?|cv_[a-z]+)( |$|\x27)/ {s+=$1}
      END {printf "conv\t%s\t%s\t%s\t%d\n", p, c, tot, s}'
  done
done
