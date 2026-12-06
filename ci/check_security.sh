#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
cd "$root"

# `Env` must never have a `$`: echo env would leak every value. EnvError's
# `$` is safe (it only prints file/line/key/reason) and is allowed.
if grep -R -E '`\$`\*\([^)]*: Env\)' src/loam >/dev/null 2>&1; then
  echo "FAIL: Env must not have a \$ proc"
  exit 1
fi

echo "security: ok"