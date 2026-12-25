#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
LIMIT=${GATE_TIMEOUT:-600}
RSS_THRESHOLD=${GATE_RSS_THRESHOLD:-10}
RSS_MIN_KB=${GATE_RSS_MIN_KB:-8192}
THRESHOLD=${GATE_THRESHOLD:-3}
REAL="json:20000 regex:3000 interp:12 dijkstra:40000 bytecodevm:300000 csv:500000 ray:1000 kruskal:300000"
NET="textstats:20000 deriv:2000 queens:9 sim:300000 pretty:12 rules:300000"
COMM="comm_json:8000 comm_bat:200000 comm_csv:20000"
GAME="game:10000,1000,100 game_allocs:10000,1000,100 game_cascade_max:10000,1000,100"
FG="10000 300"
STARTUP="comm_json_startup:0"
SWARM="swarm_board:300 swarm_rebuild:late swarm_noop:-"
FGAME="fgame_hand:${FG// /,} fgame_nat:${FG// /,} fgame_hand_allocs:${FG// /,} fgame_nat_allocs:${FG// /,} fgame_hand_allocs_max:${FG// /,} fgame_nat_allocs_max:${FG// /,} fgame_hand_cascade_max:${FG// /,} fgame_nat_cascade_max:${FG// /,}"
SHAPES="flat tuple grid hashmap sum option tree list string hof task flat+task"
SPECS="nbody:5000000 parser:10000000 sha256:16777216 hashmap:10000000 matmul:512 qsort:1000000 binarytrees:16 spectral:1000 persistent:1000000 tokenizer:2000000 prefix:16777216 pipeline:1000000 zipdot:1000000 fannkuch:9"
WHOLE="whole_csv:500000 whole_json:20000 whole_interp:12"
REBUILD="rebuild_csv rebuild_json rebuild_interp"
allow_reason() {
  local f d b; f=$(readlink -f gate.allow); d=$(dirname "$f")
  b=$(git -C "$d" rev-parse -q --verify HEAD^ 2>/dev/null || git -C "$d" hash-object -t tree /dev/null)
  git -C "$d" diff -U0 "$b" -- "$f" 2>/dev/null | awk -F'\t' -v b="$1" '/^\+\+\+/{next} /^\+/{if (substr($1,2)==b) {print $2; exit}}'
}
json=0; record=0; fail=0; ended=; name=; lines=(); E=$(mktemp -d)
declare -A lost broken
finish() {
  local rc=$?
  [ ${#lines[@]} = 0 ] || printf '%s\n' "${lines[@]}"
  rm -rf "$E"
  [ -n "$ended" ] || echo "gate: stopped at ${name:-the builds} (exit $rc)" >&2
}
lose() {
  fail=1; [ -z "${lost[$1]:-}" ] || return 0
  lost[$1]=$2
  local why; why=$(tr '"\\\n\t' "'/  " <<< "$3" | cut -c1-300 | sed 's/ *$//')
  echo "gate: $1 $2: $why" >&2
  if [ "$json" = 1 ]; then lines+=("{\"bench\":\"$1\",\"status\":\"$2\",\"reason\":\"$why\"}")
  else lines+=("gate bench=$1 status=$2 reason=\"$why\""); fi
}
reason_in() { { grep -aE 'error|FAIL|MISMATCH|DIFFER|refused|failed|[Kk]illed' "$1" || grep -a . "$1" | tail -n 1; } | head -n 1; }
group() {
  local var=$1 p=$2 rc=0 out; shift 2
  out=$("$@" 2> "$E/log") || rc=$?
  printf -v "$var" %s "$out"
  [ $rc != 0 ] || return 0
  tail -n 20 "$E/log" >&2
  if [ $rc = 90 ]; then lose "$p" WRONG "bench/$p/run.sh: $(reason_in "$E/log")"
  else lose "$p" FAILED "bench/$p/run.sh, exit $rc: $(reason_in "$E/log")"; fi
}
program() { case $1 in swarm_*) echo swarm;; shapes_*) echo shapes;; fgame_*) echo fgame;; game_*) echo game;; comm_json_startup) echo comm_json;; *) echo "$1";; esac; }
built() {
  local flags=; [ "$1" != game/hpl ] || flags=-R
  [ -n "${broken[$1]:-}" ] || return 0
  (cd "$1" && lake build $flags "$2") > "$E/log" 2>&1 || { tail -n 20 "$E/log" >&2; return 1; }
}
trap finish EXIT
for a in "$@"; do case $a in --json) json=1;; --record) record=1;; *) echo "usage: $0 [--json] [--record]" >&2; exit 2;; esac; done
HPL_PROJECTS=(lean hpl real/hpl game/hpl community/hpl)
declare -A HPL_BUILD_ARGS=([game/hpl]=-R [community/hpl]='cjson batdata parsercsv')
. ../bench/hplcc.sh; hpl_fresh "${HPL_PROJECTS[@]}"
. ./hwc.sh
[ -n "${NOBUILD:-}" ] || for p in "${HPL_PROJECTS[@]}"; do (cd "$p" && lake build ${HPL_BUILD_ARGS[$p]:-}) >&2 || broken[$p]=1; done
[ -n "${NOBUILD:-}" ] || for p in Csv Json Interp; do
  w=$PWD/../.lake/whole; mkdir -p "$w"
  (cd real/lean && ../../../.lake/build/bin/leaner $p.lean -o "$w/$p.c" 2> "$w/$p.log") && leanc -O3 -DNDEBUG -c "$w/$p.c" -o "$w/$p.o" && leanc "$w/$p.o" -o "$w/whole_${p,,}" \
    || lose "whole_${p,,}" FAILED "the whole build of bench/real/lean/$p.lean failed: $(reason_in "$w/$p.log")"
done
CPU=${CPU:-$(taskset -pc $$ | sed 's/.*: //; s/.*[,-]//')}
H=history.tsv
if git rev-parse --verify -q HEAD >/dev/null 2>&1; then
  commit=$(git rev-parse --short=10 HEAD); dirty=0; [ -n "$(git status --porcelain -- .. ':(top,exclude)bench')" ] && dirty=1
  anc() { git merge-base --is-ancestor "$1" main 2>/dev/null; }
else
  [ -n "${GATE_COMMIT:-}" ] && [ -n "${GATE_ANCESTORS:-}" ] || { echo "gate: not a git checkout; set GATE_COMMIT=\$(git rev-parse --short=10 HEAD) and GATE_ANCESTORS=\$(git rev-list --abbrev-commit --abbrev=10 main) in the caller" >&2; exit 2; }
  commit=$GATE_COMMIT; dirty=${GATE_DIRTY:-0}
  anc() { [[ " $GATE_ANCESTORS " == *" ${1:0:10} "* ]]; }
fi
declare -A baseI baseM basec baseR
while IFS=$'\t' read -r c _ d b be _ ms ins _ _ _ _ _ rss _; do
  [ "$be" = hpl ] && [ "$d" = 0 ] && [ "$ins" != NA ] && anc "$c" || continue
  baseR[$b]=${rss:-}; baseI[$b]=$ins; baseM[$b]=$ms; basec[$b]=$c
done < <(tail -n +2 $H)
group fg fgame env NORUST=1 fgame/run.sh $FG
group sh shapes shapes/run.sh
group sw swarm swarm/run.sh
SH=; for m in $SHAPES; do SH+=" shapes_${m/+/_}_allocs:- shapes_${m/+/_}_instr:-"; done
for spec in $SPECS $REAL $WHOLE $NET $COMM $STARTUP $GAME $FGAME $SWARM $REBUILD $SH; do
  [ -z "${GATE_ONLY:-}" ] || [[ ${spec%%:*} =~ $GATE_ONLY ]] || continue
  name=${spec%%:*}; prog=$(program "$name")
  case $prog in swarm|shapes|fgame) [ "${lost[$prog]:-}" != WRONG ] || continue;; *) [ -z "${lost[$prog]:-}" ] || continue;; esac
  n=${spec##*:}; n=${n//,/ }; hw=(NA NA NA NA NA NA NA); bin=hpl/.lake/build/bin/$name; kernel=1
  [[ " $REAL $NET " == *" $spec "* ]] && { bin=real/hpl/.lake/build/bin/$name; kernel=0; }
  case $name in comm_json|comm_json_startup) bin=community/hpl/.lake/build/bin/cjson; kernel=0;; comm_bat) bin=community/hpl/.lake/build/bin/batdata; kernel=0;; comm_csv) bin=community/hpl/.lake/build/bin/parsercsv; kernel=0;; esac
  [ "${name%%_*}" = game ] && { bin=game/hpl/.lake/build/bin/game; kernel=0; }
  [ "${name%%_*}" = whole ] && { bin=../.lake/whole/$name; kernel=0; }
  case $name in fgame_hand*) fv=hand;; fgame_nat*) fv=natural;; *) fv=;; esac
  [ -z "$fv" ] || { bin=../.lake/fgame/$fv-hpl; kernel=0; }
  if [ $kernel = 1 ] && [ "$prog" = "$name" ] && [[ $name != rebuild_* ]]; then
    built lean "$name" || { lose "$name" FAILED "Lean's build of $name failed: $(reason_in "$E/log")"; continue; }
  fi
  if [[ $bin == */hpl/.lake/build/bin/* || $bin == hpl/.lake/build/bin/* ]] && [[ $prog != swarm && $prog != shapes && $name != rebuild_* ]]; then
    built "${bin%%/.lake/*}" "${bin##*/}" || { lose "$prog" FAILED "the build failed: $(reason_in "$E/log")"; continue; }
  fi
  if [ "$name" = game_allocs ] || [ "$name" = game_cascade_max ]; then
    fld=mean_allocs; [ "$name" = game_cascade_max ] && fld=cascade_max
    ins=$(RUNS=1 LANGS=hpl game/frames.sh $n | awk -v f="$fld" '$1=="game"&&$2=="hpl"&&$4=="other"{for(i=5;i<=NF;i++)if(index($i,f"=")==1){sub(/.*=/,"",$i);print $i}}') \
      || { lose "$name" FAILED "game/frames.sh failed; fix the game build"; continue; }
    [[ "$ins" =~ ^[0-9]+$ ]] || { lose "$name" FAILED "no mean_allocs for the game's ordinary frames; see bench/game/frames.sh output"; continue; }
    ms=; sys=NA; rss=NA; flt=NA
  elif [[ $name == rebuild_* ]]; then
    ins=$(PROGS=${name#rebuild_} PROFILES=rel-O3 STEPS=stmt ./buildprofiles.sh 2>/dev/null | awk -F'\t' '$1=="prof"&&$4=="stmt"{print $11}') \
      || { lose "$name" FAILED "bench/buildprofiles.sh failed for ${name#rebuild_}; run PROGS=${name#rebuild_} PROFILES=rel-O3 STEPS=stmt bench/buildprofiles.sh"; continue; }
    [[ "$ins" =~ ^[0-9]+$ ]] || { lose "$name" FAILED "no stmt record from bench/buildprofiles.sh for ${name#rebuild_}"; continue; }
    ms=; sys=NA; rss=NA; flt=NA
  elif [ "$name" = swarm_rebuild ]; then
    ins=$(awk -F'\t' '$2=="swarm-rebuild"&&$3=="hpl"{print $5}' <<<"$sw")
    [[ "$ins" =~ ^[0-9]+$ ]] || { lose "$prog" FAILED "no swarm-rebuild record in the output of bench/swarm/run.sh (perf stat around lake build)"; continue; }
    ms=; sys=NA; rss=NA; flt=NA
  elif [ "$name" = swarm_noop ]; then
    ins=$(awk -F'\t' '$2=="swarm-noop"&&$3=="hpl"{print $5}' <<<"$sw")
    [[ "$ins" =~ ^[0-9]+$ ]] || { lose "$prog" FAILED "no swarm-noop record in the output of bench/swarm/run.sh (perf stat around lake build)"; continue; }
    ms=; sys=NA; rss=NA; flt=NA
  elif [ "$name" = swarm_board ]; then
    ins=$(awk -F'\t' '$2=="swarm-board-net"&&$3=="hpl"{print $5}' <<<"$sw")
    [[ "$ins" =~ ^[0-9]+$ ]] || { lose "$prog" FAILED "no swarm-board-net record for hpl in the output of bench/swarm/run.sh"; continue; }
    ms=; sys=NA; rss=NA; flt=NA
  elif [[ $name == shapes_* ]]; then
    ins=$(awk -v m="$(sed 's/^shapes_//; s/_[a-z]*$//; s/^flat_task$/flat+task/' <<<"$name")" -v k="${name##*_}" '$1=="shapes"&&$2=="mode="m&&$3=="backend=hpl"{for(i=4;i<=NF;i++){if(k=="allocs"&&$i~/^allocs_step=/){split(substr($i,13),a,",");print a[2]} if(k=="instr"&&$i~/^instr_step=/)print substr($i,12)}}' <<<"$sh")
    [[ "$ins" =~ ^[0-9]+$ ]] || { lose "$prog" FAILED "no $name in the output of bench/shapes/run.sh"; continue; }
    ms=; sys=NA; rss=NA; flt=NA; hw=(NA NA NA NA NA NA NA)
  elif [[ $name == fgame_*_allocs || $name == fgame_*_allocs_max || $name == fgame_*_cascade_max ]]; then
    fk=allocs_p50; [[ $name == *_allocs_max ]] && fk=allocs_max; [[ $name == *_cascade_max ]] && fk=cascade_max
    ins=$(sed -n "s/^fgame variant=$fv backend=hpl .* $fk=\\([0-9]*\\) .*/\\1/p" <<<"$fg")
    [[ "$ins" =~ ^[0-9]+$ ]] || { lose "$prog" FAILED "no allocs_p50 for $fv/hpl in the output of bench/fgame/run.sh $FG"; continue; }
    ms=; sys=NA; rss=NA; flt=NA; hw=(NA NA NA NA NA NA NA)
  else
  if [ $kernel = 1 ]; then read -r ref _ < <(timeout "$LIMIT" lean/.lake/build/bin/$name "$n") || { lose "$name" FAILED "Lean's $name failed or exceeded ${LIMIT}s; fix the lean build"; continue; }; fi
  out=$(perf stat -x, -e "$HWC_EV" timeout "$LIMIT" taskset -c "$CPU" "$bin" $n 2>&1) || { rc=$?; lose "$name" FAILED "$name failed to run or perf unavailable (perf_event_paranoid<=2 needed); fix the build or run inside the nix shell in the header; benchmark exited $rc"; continue; }
  ins=$(awk -F, '/instructions:u/{print $1}' <<<"$out"); ms=; hw=($(hwc_raw <<<"$out"))
  if [ $kernel = 1 ]; then
    ms=$(awk 'NF==2&&$2~/^[0-9]+$/{printf "%.1f",$2/1e6}' <<<"$out")
    ck=$(awk 'NF==2&&$2~/^[0-9]+$/{print $1}' <<<"$out")
    [ "$ck" = "$ref" ] || { lose "$name" WRONG "hpl printed '$ck', Lean printed '$ref'; the hpl binary is wrong, fix the build before timing"; continue; }
  fi
  if [[ " $NET $COMM " == *" $spec "* ]]; then
    ins0=$(perf stat -x, -e instructions:u timeout "$LIMIT" taskset -c "$CPU" "$bin" 0 2>&1 >/dev/null | awk -F, '/instructions:u/{print $1}') || true
    [[ "$ins0" =~ ^[0-9]+$ ]] && [ "$ins" -gt "$ins0" ] || { lose "$name" FAILED "$name 0 gave '$ins0' instructions against '$ins' at n=$n; run '$bin 0' and fix the build"; continue; }
    ins=$((ins - ins0))
  fi
  [[ "$ins" =~ ^[0-9]+$ ]] || { lose "$name" FAILED "no instruction count for $name; perf cannot count user instructions here"; continue; }
  ru=$(mktemp); python3 -I rusage.py "$ru" taskset -c "$CPU" "$bin" $n >/dev/null; read -r sys rss flt <"$ru"; rm -f "$ru"
  fi
  if [ "$record" = 1 ]; then
    [ "$dirty" = 0 ] || { echo "gate: refusing --record on a dirty tree; commit first" >&2; exit 2; }
    printf '%s\t%s\t0\t%s\thpl\t%s\t%s\t%s\t%s\tNA\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$commit" "$(date +%F)" "$name" "${n// /,}" "${ms:-NA}" "$ins" "${hw[0]}" "${hw[5]}" "${hw[4]}" "$sys" "$rss" "$flt" "${hw[2]}" "${hw[3]}" >> $H
  fi
  b=${baseI[$name]:-}
  if [ -z "$b" ]; then status=nobase; pct=NA
  else
    pct=$(awk -v a="$b" -v b="$ins" 'BEGIN{if (a == 0) { print (b == 0 ? "+0.00" : "+100.00"); exit }  # a base of 0 (allocations): any is a regression
      printf "%+.2f",(b-a)/a*100}')
    if awk -v p="$pct" -v t="$THRESHOLD" 'BEGIN{exit !(p>t)}'; then
      reason=$(allow_reason "$name")
      if [ -n "$reason" ]; then status=allowed; else status=REGRESSED; fail=1; fi
    else status=ok; fi
  fi
  br=${baseR[$name]:-}
  if [[ "$br" =~ ^[0-9]+$ ]] && [ "$status" != REGRESSED ] && awk -v a="$br" -v b="$rss" -v t="$RSS_THRESHOLD" -v m="$RSS_MIN_KB" 'BEGIN{exit !((b-a)/a*100>t && b-a>m)}'; then
    reason=$(allow_reason "$name")
    if [ -n "$reason" ]; then status=allowed; else status=REGRESSED_RSS; fail=1; fi
  fi
  hwl=$(hwc_line "${hw[@]}" | cut -d' ' -f3,8-)
  if [ "$json" = 1 ]; then
    lines+=("$(printf '{"bench":"%s","status":"%s","instructions":%s,"base_instructions":%s,"delta_pct":%s,"ms":%s,"sys_ms":%s,"max_rss_kb":%s,"base_max_rss_kb":%s,"minor_faults":%s,"base_ms":%s,"base_commit":"%s","threshold_pct":%s,"reason":"%s",%s}' \
      "$name" "$status" "$ins" "${b:-null}" "$(sed "s/^+//;s/^NA$/null/" <<<"$pct")" "${ms:-null}" "$(sed 's/^NA$/null/' <<<"$sys")" "$(sed 's/^NA$/null/' <<<"$rss")" "$(sed 's/^NA$/null/' <<<"${br:-null}")" "$(sed 's/^NA$/null/' <<<"$flt")" "$(sed 's/^NA$/null/' <<<"${baseM[$name]:-null}")" "${basec[$name]:-}" "$THRESHOLD" "${reason:-}" "$(sed 's/\([a-z0-9_]*\)=\([^ ]*\)/"\1":\2/g; s/ /,/g; s/:NA/:null/g' <<<"$hwl")")")
  else
    lines+=("gate bench=$name status=$status instructions=$ins base_instructions=${b:-NA} delta_pct=$pct threshold_pct=$THRESHOLD ms=${ms:-NA} sys_ms=$sys max_rss_kb=$rss base_max_rss_kb=${br:-NA} minor_faults=$flt base_ms=${baseM[$name]:-NA} base_commit=${basec[$name]:-NA} $hwl${reason:+ allowed=\"$reason\"}")
  fi
  reason=
done
ended=1
printf '%s\n' "${lines[@]}"; lines=()
[ "$fail" = 0 ] || { echo "gate: FAIL; a FAILED program didn't build or run, a WRONG one printed something else than Lean's; for a REGRESSED row fix the regression, or add '<bench><TAB><reason>' to lang-bench's hpl-bench/gate.allow in the commit under test if intended" >&2; exit 1; }
