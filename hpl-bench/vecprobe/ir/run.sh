#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")"
T=$(dirname "$(dirname "$(cd ../../ceiling/lean && lake env which lean)")")
SYS="-isystem $T/include/clang $(echo | cc -E -v -x c - 2>&1 | sed -n '/^#include <...>/,/^End/p' | grep '^ /.*glibc' | sed 's/^ /-isystem /' | tr '\n' ' ')"
R=(-Rpass=loop-vectorize -Rpass-missed=loop-vectorize -Rpass-analysis=loop-vectorize)
show() { grep -E "remark|error" | sed -E 's/; allow reordering by specifying.*//; s/ \[-R[^]]*\]//; s/^[^ ]* remark: //' | sort -u | sed 's/^/    /'; }
for f in "" "-DREASSOC" "-DBC -DREASSOC" "-DBC -DREASSOC -DDEREF" "-DSIGNED -DREASSOC" "-DSIGNED -DBC -DREASSOC -DDEREF"; do
  echo "C   [$f]"; $T/bin/clang -O3 -ffp-contract=off $SYS "${R[@]}" $f -c dot_c.c -o /dev/null 2>&1 | show
done
mkdir -p /tmp/vp_ir
for fn in dot_ir dot_ir_bc dot_ir_bc_deref; do
  { sed -n '1,/^$/p' dot.ll | grep -v '^;' | grep '^declare'; awk -v f="$fn" '$0 ~ "^define .*@"f"\\(" {p=1} p{print} p&&/^}/{p=0}' dot.ll; echo '!0 = !{!"branch_weights", i32 1, i32 2000}'; } > /tmp/vp_ir/$fn.ll
  echo "IR  [$fn]"; $T/bin/clang -O3 "${R[@]}" -x ir -c /tmp/vp_ir/$fn.ll -o /dev/null 2>&1 | show
done
echo "---- matmul inner loop (stores)"
for f in "" "-DBC" "-DSIGNED" "-DSIGNED -DBC"; do
  echo "C   [$f]"; $T/bin/clang -O3 -ffp-contract=off $SYS "${R[@]}" $f -c mm_c.c -o /dev/null 2>&1 | show
done
for fn in mm_ir mm_ir_bc; do
  { grep '^declare' mm.ll; awk -v f="$fn" '$0 ~ "^define .*@"f"\\(" {p=1} p{print} p&&/^}/{p=0}' mm.ll; echo '!0 = !{!"branch_weights", i32 1, i32 2000}'; } > /tmp/vp_ir/$fn.ll
  echo "IR  [$fn]"; $T/bin/clang -O3 "${R[@]}" -x ir -c /tmp/vp_ir/$fn.ll -o /dev/null 2>&1 | show
done
