#!/usr/bin/env bash
# Runs the Dart SDK bundled with the active Flutter (fvm), not an older Dart on PATH.
# Usage: bash scripts/dart.sh <dart args...>
set -euo pipefail

flutter_bin="$(dirname "$(command -v flutter)")"
if [ -x "$flutter_bin/dart" ]; then
  exec "$flutter_bin/dart" "$@"
elif [ -f "$flutter_bin/dart.bat" ]; then
  exec cmd.exe //c "$(cygpath -w "$flutter_bin/dart.bat")" "$@"
else
  echo "Flutter-bundled dart not found next to $(command -v flutter)" >&2
  exit 1
fi
