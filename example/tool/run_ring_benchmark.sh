#!/usr/bin/env bash
# From example/ on a Mac with a 120 Hz display. Leave the window visible.
set -euo pipefail
cd "$(dirname "$0")/.."

if [[ ${SKIP_BUILD:-0} != 1 ]]; then
  flutter build macos --release --no-pub -t lib/ring_benchmark.dart
fi
app=build/macos/Build/Products/Release/megasprite_example.app/Contents/MacOS/megasprite_example
out=build/ring-results
mkdir -p "$out"
if [[ ${LARGE:-0} == 1 ]]; then
  export LOADS=${LOADS:-120}
else
  export LOADS=${LOADS:-0,256,512,880,1024,1152,1400}
fi
export WARMUP=${WARMUP:-72} SAMPLES=${SAMPLES:-480}
name=${1:-flight}
files=()
for pass in a b; do
  file="$out/$name-$pass.jsonl"
  echo "Ring Miner $pass, loads $LOADS" >&2
  reverse=0
  if [[ $pass == b ]]; then reverse=1; fi
  REVERSE=$reverse "$app" | sed -ln 's/^RING_RESULT //p' | tee "$file"
  [[ $(wc -l < "$file") -eq $(awk -F, '{print 3*NF}' <<< "$LOADS") ]]
  files+=("$file")
done
dart tool/summarize_ring.dart "${files[@]}"
