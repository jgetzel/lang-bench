hplcc_use() {
  local g
  g=$(cd "$1" && shift && if [ $# -gt 0 ]; then lake -R "$@" query leanercc; else lake query leanercc; fi) || { echo "hplcc.sh: lake query leanercc failed in $1" >&2; return 1; }
  export PATH=$g/bin:$PATH LEAN_CC=$g/bin/leaner-cc
  hplcc_dir=$g
  hplcc_cc=$(sed -n 's/^cc=//p' "$g/config.sh")
  hplcc_rel_cflags=$(. "$g/config.sh"; echo "${rel_cflags[*]}")
}
hplcc_stamp() { sha256sum < "$hplcc_dir/config.sh" | cut -c1-16; }
hpl_fresh() { local d s; s=$(hplcc_stamp); for d in "$@"; do
  [ "$(cat "$d/.lake/cc-stamp" 2> /dev/null)" = "$s" ] || { rm -rf "$d/.lake/build"; mkdir -p "$d/.lake"; echo "$s" > "$d/.lake/cc-stamp"; }
done; }
hplcc_use "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || return 1
