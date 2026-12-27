#!/bin/bash
# Scrolls through all emoji in the simulator, as pictures and as text, and prints the memory that
# takes. Every measurement gets a process of its own. Needs the generated Xcode project.
# DEVICE picks the simulator (default: the first available iPhone Pro, which has a 3x screen).
set -euo pipefail
cd "$(dirname "$0")/.."

report=/tmp/umlaut-emoji-memory.txt
rm -rf /tmp/umlaut-emoji-memory
: > "$report"
trap 'rm -rf /tmp/umlaut-emoji-memory' EXIT

device=${DEVICE:-$(xcrun simctl list devices available | sed -nE 's/^ +iPhone [0-9]+ Pro \(([0-9A-F-]{36})\).*/\1/p' | tail -1)}
[[ -n "$device" ]] || { echo "no iPhone Pro simulator" >&2; exit 1; }
xcrun simctl list devices | grep "$device" >> "$report"

xcode() {
  xcodebuild -project Umlaut.xcodeproj -scheme UmlautKeyboardTests -destination "platform=iOS Simulator,id=$device" \
    -derivedDataPath build/Measure -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO -quiet "$@"
}

xcode build-for-testing
status=0
for test in EmojiMemoryTests/testDrawPictures EmojiMemoryTests/testScrollAsText EmojiMemoryTests/testScrollAsPictures EmojiPanelTests; do
  if xcode test-without-building -only-testing:"UmlautKeyboardTests/$test"; then
    echo "passed: $test" >> "$report"
  else
    echo "FAILED: $test" >> "$report"
    status=1
  fi
done
cat "$report"
exit $status
