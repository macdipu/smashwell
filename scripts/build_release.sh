#!/usr/bin/env bash
# Builds the signed Android App Bundle for Play. Needs config/prod.json and android/key.properties (both gitignored).
set -euo pipefail
cd "$(dirname "$0")/.."

[ -f config/prod.json ] || { echo "Missing config/prod.json (copy config/dev.json, put real values)" >&2; exit 1; }
[ -f android/key.properties ] || { echo "Missing android/key.properties (release signing)" >&2; exit 1; }

bash scripts/check.sh
flutter build appbundle --release --dart-define-from-file=config/prod.json --obfuscate --split-debug-info=build/symbols
echo "AAB: build/app/outputs/bundle/release/app-release.aab"
