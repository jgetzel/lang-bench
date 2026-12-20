#!/usr/bin/env bash
. "$(dirname "$0")/../../tests/Harness/memcap.sh"
set -euo pipefail
cd "$(dirname "$0")/lean"
cat parts/FlatU64.lean parts/HashMapMain.lean > HashMapFlat.lean
{ echo "import Std.Data.HashMap"; cat parts/FlatMap.lean parts/CsvMain.lean; } > CsvFlat.lean
