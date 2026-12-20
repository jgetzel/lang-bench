leaner_toolchain() {
  [ -n "${LEANER_TC:-}" ] || LEANER_TC=$(cd "$HPL_ROOT" && lake query leanercc)
}
leaner_link() {
  local o=$1 here=${BASH_SOURCE%/*}
  leaner_toolchain || return 1
  (
    export PATH=$LEANER_TC/bin:$PATH LEAN_CC=$LEANER_TC/bin/leaner-cc
    leanc -O3 -DNDEBUG ${LEANER_CFLAGS:-} -c "$o.c" -o "$o.o" &&
    { leanc "$o.o" -o "$o" || { leanc -c "$here/annot_stub.c" -o "$o.stub.o" && leanc "$o.o" "$o.stub.o" -o "$o"; }; }
  )
}
