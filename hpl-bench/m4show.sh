#!/usr/bin/env bash
. "$(dirname "$0")/../tests/Harness/memcap.sh"
cd "$(dirname "$0")/annotated" && awk -v re="$2" '/^[A-Za-z_].*\) *\{$/ {p = ($0 ~ re)} p' ".lake/build/ir/hpl/$1.c"
