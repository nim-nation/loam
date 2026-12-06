#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

for id in $(grep -o -E 'G[0-9]+' docs/grammar.md | sort -u); do
  if ! grep -q -E "# $id([^0-9]|$)" tests/test_grammar.nim; then
    echo "FAIL: doc rule $id has no fixture in tests/test_grammar.nim"
    exit 1
  fi
done

for id in $(grep -o -E 'I[0-9]+' docs/grammar.md | sort -u); do
  if ! grep -q -E "# $id([^0-9]|$)" tests/test_interpolation.nim; then
    echo "FAIL: doc rule $id has no fixture in tests/test_interpolation.nim"
    exit 1
  fi
done

echo "grammar coverage: ok"