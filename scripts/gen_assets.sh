#!/usr/bin/env bash
# Regenerates every generated asset. Deterministic: same code -> same files.
set -euo pipefail
cd "$(dirname "$0")/.."

if find tool/asset_gen -name '*_test.dart' | grep -q .; then
  echo "== images (dart:ui via flutter test) =="
  flutter test tool/asset_gen
fi
if [ -f tool/sfx_gen/sfx_gen.dart ]; then
  echo "== sounds =="
  bash scripts/dart.sh run tool/sfx_gen/sfx_gen.dart
fi
if [ -f tool/level_gen/level_gen.dart ]; then
  echo "== level packs =="
  bash scripts/dart.sh run tool/level_gen/level_gen.dart
fi
echo "Assets generated."
