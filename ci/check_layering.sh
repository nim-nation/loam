#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

# Leaf invariant: loam only knows std, and the core never imports schema.
if grep -R -E "import (vessel|stratus|siphon|breeze|anchor|helm|jot|pulse|sigil|glyph|aegis|oath)" src >/dev/null 2>&1; then
  echo "FAIL: loam/src must not depend on the rest of the stack"
  exit 1
fi

if grep -E "^[[:space:]]*import .*loam/schema" src/loam.nim src/loam/errors.nim \
    src/loam/values.nim src/loam/parse.nim src/loam/load.nim >/dev/null 2>&1; then
  echo "FAIL: the loam core must not import loam/schema"
  exit 1
fi

echo "layering: ok"