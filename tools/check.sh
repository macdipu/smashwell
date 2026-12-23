#!/usr/bin/env bash
# Format, analyze and test the app and smashwell_core. Stops at the first
# failure with a non-zero exit code. Usage: bash tools/check.sh
set -euo pipefail
cd "$(dirname "$0")/.."

dart=(bash "$PWD/tools/dart.sh")
core=packages/smashwell_core

# --enforce-lockfile fails if a pubspec and its lock file disagree.
echo "== packages =="
flutter pub get --enforce-lockfile
(cd "$core" && "${dart[@]}" pub get --enforce-lockfile)

echo "== format =="
"${dart[@]}" format --output=none --set-exit-if-changed lib test "$core/lib" "$core/test"

echo "== shaders =="
bash tools/build_shaders.sh --check

echo "== analyze app =="
flutter analyze --no-pub

echo "== analyze core =="
(cd "$core" && "${dart[@]}" analyze --fatal-infos)

echo "== core tests =="
(cd "$core" && "${dart[@]}" test)

echo "== app tests =="
flutter test --no-pub

# These read back real pixels. Plain `flutter test` skips them.
echo "== GPU tests =="
flutter test --no-pub --enable-impeller --enable-flutter-gpu \
  --dart-define=GPU_TESTS=true test/render/gpu

echo "All checks passed."
