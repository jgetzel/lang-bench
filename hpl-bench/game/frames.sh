#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
all=0; [ "${1:-}" = "--all" ] && { all=1; shift; }
args=("${@:-10000}"); [ $# -ge 3 ] || args=(10000 1000 100)
K=${args[2]}
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
for l in ${LANGS:-lean hpl}; do
  for r in $(seq "${RUNS:-5}"); do ./cascade.sh $l "${args[@]}" 2>&1 >/dev/null | grep '^game frame ' > "$T/$l.$r"; done
  cat "$T"/$l.* | awk -v l=$l -v K=$K -v all=$all '
    { for (i = 3; i <= NF; i++) { split($i, kv, "="); v[kv[1]] = kv[2] + 0 }
      f = v["f"]; if (!(f in ns) || v["ns"] < ns[f]) ns[f] = v["ns"]; if (!(f in cns) || v["cascade_ns"] < cns[f]) cns[f] = v["cascade_ns"]
      al[f] = v["allocs"]; fr[f] = v["frees"]; cm[f] = v["cascade_max"]; rs[f] = v["rss_kb"]; if (f > nf) nf = f }
    function out(name, sel,   f, n, s, c, a, b, m, xs, i, r) {
      n = 0; for (f = 0; f <= nf; f++) if (sel == (((f + 1) % K == 0) && f >= K)) { n++; xs[n] = ns[f]; c += cns[f]; a += al[f]; b += fr[f]; if (cm[f] > m) m = cm[f]; if (rs[f] > r) r = rs[f] }
      if (n == 0) return; asort(xs)
      printf "game %s frames %s count=%d p50_ns=%d max_ns=%d mean_cascade_ns=%d mean_allocs=%d mean_frees=%d cascade_max=%d max_rss_kb=%d\n", l, name, n, xs[int((n + 1) / 2)], xs[n], c / n, a / n, b / n, m, r }
    END { out("rebuild", 1); out("other", 0)
      if (all) for (f = 0; f <= nf; f++) printf "game %s frame f=%d ns=%d cascade_ns=%d allocs=%d frees=%d cascade_max=%d rss_kb=%d\n", l, f, ns[f], cns[f], al[f], fr[f], cm[f], rs[f] }'
done
echo "game load $(cut -d' ' -f1-3 /proc/loadavg)"
