#!/usr/bin/env bash
# Run in example/ with the macOS window visible on a 120 Hz display.
set -euo pipefail
cd "$(dirname "$0")/.."
flutter build macos --release --no-pub -t lib/pan_benchmark.dart
app=build/macos/Build/Products/Release/megasprite_example.app/Contents/MacOS/megasprite_example
out=build/light-results
mkdir -p "$out"

run_sweep() {
  local name=$1
  if [[ "$suite" == "final" ]]; then
    [[ "$name" == final-* ]] || return 0
  elif [[ -n "$suite" && "$suite" != "$name" ]]; then
    return 0
  fi
  echo "Running $name"
  CASES=$2 SPEED=$3 SAMPLES=$4 CUT=$5 DIAGONAL=$6 SIDE=480 \
    LEAD_MS=65 TRAIL_MS=12 "$app" |
    sed -n 's/^PAN_RESULT //p' | tee "$out/pan-$name.jsonl"
  local expected
  expected=$(awk -F, '{print NF}' <<< "$2")
  [[ $(wc -l < "$out/pan-$name.jsonl") -eq "$expected" ]]
}

suite=${1:-}
case "$suite" in
  ''|a|b|edited-a|edited-b|diagonal|fast|hold|crossings|final) ;;
  *) echo "Unknown suite $suite" >&2; exit 2 ;;
esac
run_sweep a stream,predict,cycle,combined 12 480 0 0
run_sweep b combined,cycle,predict,stream 12 480 0 0
run_sweep edited-a cycle,combined 12 480 1 0
run_sweep edited-b combined,cycle 12 480 1 0
run_sweep diagonal cycle,combined 12 480 0 1
run_sweep fast cycle,combined 24 480 0 0
run_sweep hold combined 12 1200 0 0
run_sweep crossings cycle,combined 12 1200 1 0
run_sweep final-edited reuse,optimized 12 1200 1 0
run_sweep final-fast optimized,reuse 24 480 1 0
run_sweep final-diagonal optimized 12 480 1 1
run_sweep final-hold optimized 12 1200 0 0
