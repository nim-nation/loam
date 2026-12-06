#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
"$root/ci/check_layering.sh"
"$root/ci/check_security.sh"
"$root/ci/check_grammar.sh"
"$root/run-tests.sh"
"$root/examples/run-all.sh"