#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
exec node "$ROOT/platform/enablement/bend/verify.mjs" --stream compiler "$@"
