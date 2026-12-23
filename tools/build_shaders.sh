#!/usr/bin/env bash
# Builds assets/shaders/*.shaderbundle from shaders/ and records what they were
# built from. Run it after changing a shader or upgrading Flutter, and commit
# the results. Usage:
#   bash tools/build_shaders.sh          rebuild
#   bash tools/build_shaders.sh --check  fail if the bundles are out of date
set -euo pipefail
cd "$(dirname "$0")/.."

stamp=tools/shader_bundles.sha256
engine="$(dirname "$(command -v flutter)")/cache/engine.stamp"

# The engine rejects bundles from a Flutter with another bundle format, so the
# engine version counts as a source.
fingerprint() {
  echo "engine $(tr -d '\r\n' < "$engine")"
  find shaders assets/shaders -type f | LC_ALL=C sort |
    while read -r file; do
      echo "$(sha256sum < "$file" | cut -d' ' -f1) $file"
    done
}

case "${1:-}" in
  --check)
    if ! diff <(tr -d '\r' < "$stamp") <(fingerprint); then
      echo "Shader bundles are out of date. Run: bash tools/build_shaders.sh" >&2
      exit 1
    fi
    echo "Shader bundles are up to date."
    ;;
  "")
    bash tools/dart.sh run flame_3d:build_shaders
    fingerprint > "$stamp"
    ;;
  *)
    echo "Usage: bash tools/build_shaders.sh [--check]" >&2
    exit 2
    ;;
esac
