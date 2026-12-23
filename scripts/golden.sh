#!/usr/bin/env bash
# Visual regression tests for generated art.
#   bash scripts/golden.sh           compare against test/goldens/*.png
#   bash scripts/golden.sh --update  accept intentional visual changes
set -euo pipefail
cd "$(dirname "$0")/.."

if [ "${1:-}" = "--update" ]; then
  flutter test --tags golden --update-goldens test/goldens
else
  flutter test --tags golden test/goldens
fi
