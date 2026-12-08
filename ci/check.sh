#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
"$root/ci/check_layering.sh"
"$root/ci/check_security.sh"
"$root/ci/check_grammar.sh"
# Tests (incl. examples/run-all.sh) live in run-tests.sh, a separate CI job.
