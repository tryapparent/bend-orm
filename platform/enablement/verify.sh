#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
node "$ROOT/platform/enablement/git/pre-commit.mjs" --tree HEAD
node "$ROOT/platform/enablement/git/verify.mjs"
exec node "$ROOT/platform/enablement/bend/verify.mjs" --stream platform "$@"
