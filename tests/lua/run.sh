#!/usr/bin/env bash
# Lua tests (ot-client#207): client Lua (mods/, modules/) loaded into LuaJIT
# with a mocked client and a fake server. Each *_test.lua takes the
# repository root, prints PASS/FAIL per check and exits 1 when one fails.
#
#   tests/lua/run.sh [name_test.lua ...]
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
root="$(cd "$here/../.." && pwd)"
cd "$here"
if [ $# -eq 0 ]; then set -- *_test.lua; fi
failed=()
for test in "$@"; do
    echo "=== ${test}"
    if ! luajit "$test" "$root"; then
        failed+=("$test")
    fi
done
echo
if [ ${#failed[@]} -gt 0 ]; then
    echo "FAILED: ${failed[*]}"
    exit 1
fi
echo "all $# Lua tests passed"
