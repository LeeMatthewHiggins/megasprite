#!/usr/bin/env bash
# Compare eager and streamed residency in separate macOS release processes.
set -euo pipefail
cd "$(dirname "$0")/.."

flutter build macos --release --no-pub -t lib/grid_benchmark.dart
app=build/macos/Build/Products/Release/megasprite_example.app/Contents/MacOS/megasprite_example
mkdir -p build/light-results
out=build/light-results/grid.jsonl
for mode in resident stream stream resident; do
  RESIDENCY="$mode" "$app" | sed -n 's/^GRID_RESULT //p'
done | tee "$out"
[[ $(wc -l < "$out") -eq 4 ]]
