#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")"
[ $# -eq 2 ] || { echo "usage: $0 <commitA> <commitB>" >&2; exit 2; }
a=$(git rev-parse --short=10 "$1"); b=$(git rev-parse --short=10 "$2")
awk -F'\t' -v a="$a" -v b="$b" '
NR>1 && ($1==a || $1==b) { k=$4 "\t" $5; v[$1,k]=$7 " " $8; if(!(k in seen)){seen[k]=1; order[++m]=k} }
function pct(x,y){ return (x=="NA"||y=="NA"||x==0)?"NA":sprintf("%+.1f%%",(y-x)/x*100) }
END{
  printf "%-12s %-5s %12s %12s %9s %9s %9s\n","bench","be","instr A","instr B","d instr","d ms",""
  for(i=1;i<=m;i++){ k=order[i]; split(k,p,"\t")
    if(!((a,k) in v) || !((b,k) in v)) continue
    split(v[a,k],x," "); split(v[b,k],y," ")
    printf "%-12s %-5s %12s %12s %9s %9s\n",p[1],p[2],x[2],y[2],pct(x[2],y[2]),pct(x[1],y[1]) }
}' history.tsv
