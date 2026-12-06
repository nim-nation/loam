#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
nimony=${NIMONY:-nimony}
cd "$root"
"$nimony" c -o:"$root/nimcache/loam-example" examples/app/main.nim
"$nimony" c -o:"$root/nimcache/loam-core-example" examples/core/main.nim
echo "examples: ok"