#!/usr/bin/env bash
# Run from the example directory on a Mac with a 120 Hz display.
set -euo pipefail
cd "$(dirname "$0")/.."

flutter build macos --release --no-pub -t lib/light_benchmark.dart
app=build/macos/Build/Products/Release/megasprite_example.app/Contents/MacOS/megasprite_example
out=build/light-results
mkdir -p "$out"

run_light_cases() {
  local name=$1
  if [[ -n "$suite" && "$suite" != "$name" && "$suite" != "edits" && "$suite" != "materials" && "$suite" != "reflections" ]]; then return; fi
  echo "Running $name"
  WARMUP=$2 SAMPLES=$3 STRESS=$4 CUT=$5 CASES=$6 SIDE=480 \
    CUT_PATTERN=${7:-small} CUT_EVERY=${8:-60} WORKERS=${9:-8} "$app" |
    sed -n 's/^LIGHT_RESULT //p' | tee "$out/$name.jsonl"
  # The app exits nonzero on a failed generation. Check for missing cases too.
  local expected
  expected=$(awk -F, '{print NF}' <<< "$6")
  [[ $(wc -l < "$out/$name.jsonl") -eq "$expected" ]]
}

suite=${1:-}
case "$suite" in
  reflections)
    # Two live lights throughout. Reverse the order of all three pairs in B.
    # Every cut case measures four pillar cuts followed by four undos.
    run_light_cases reflections-a 96 480 true false \
      'analytic:2,traced:2,analytic-cuts:0,traced-cuts:0,analytic-cuts:384,traced-cuts:384' pillar
    run_light_cases reflections-b 96 480 true false \
      'traced-cuts:384,analytic-cuts:384,traced-cuts:0,analytic-cuts:0,traced:2,analytic:2' pillar
    exit 0
    ;;
  materials)
    # Reverse both workload order and which shading path goes first.
    run_light_cases materials-a 96 300 true false \
      'live:1,pbr-live:1,live:4,pbr-live:4,mixed:6144,pbr-mixed:6144'
    run_light_cases materials-b 96 300 true false \
      'pbr-mixed:6144,mixed:6144,pbr-live:4,live:4,pbr-live:1,live:1'
    exit 0
    ;;
  edits)
    # Reverse both trial order and brush order in the second pass.
    for brush in small medium pillar; do
      run_light_cases "cuts-a-$brush" 96 480 true false \
        'rebuild:6144,spatial:6144,split:6144' "$brush"
    done
    for brush in pillar medium small; do
      run_light_cases "cuts-b-$brush" 96 480 true false \
        'split:6144,spatial:6144,rebuild:6144' "$brush"
    done
    run_light_cases cuts-hold-small 96 1200 true false 'split:6144' small
    run_light_cases cuts-hold-medium 96 1200 true false 'split:6144' medium
    run_light_cases cuts-burst-small 96 120 true false \
      'split:6144,spatial:6144,rebuild:6144' small 1
    exit 0
    ;;
  ''|adaptive-a|adaptive-b|staggered|hold|cut) ;;
  *) echo "Unknown suite $suite" >&2; exit 2 ;;
esac
run_light_cases adaptive-a 48 300 true false \
  'tiled:1024,tiled:6144,delta:8192,tiled:8192,tiled:9216,tiled:10240,tiled:12288,tiled:16384,uncached:384,uncached:416,uncached:448,uncached:1024,full:160,full:192,full:1024,live:4,baked:1024'
run_light_cases adaptive-b 48 300 true false \
  'baked:1024,live:4,full:1024,full:192,full:160,uncached:1024,uncached:416,uncached:384,uncached:320,tiled:10240,tiled:9216,tiled:8192,delta:8192,tiled:6144,tiled:1024'
run_light_cases staggered 240 300 false false \
  'live:4,uncached:1024,uncached:2048,uncached:3072,tiled:1024,tiled:8192,tiled:16384,tiled:16384,uncached:2048'
run_light_cases hold 48 1200 true false \
  'tiled:1024,tiled:6144,tiled:7168,tiled:8192,uncached:384,uncached:416,full:192'
run_light_cases cut 1 24 true true \
  'tiled:1024,tiled:6144,tiled:8192,tiled:6144,tiled:1024'
