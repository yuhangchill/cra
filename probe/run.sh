#!/bin/bash
# Zooms a Cra by a double click on the strip above its page, on each screen and in Dark and Light, and measures the screen's
# edges with edge-probe; a plain AppKit window zoomed the same way goes first, as the control.
#   probe/run.sh <Cra.app> <label> <output folder> <screen name>…
set -uo pipefail
APP="$1"; LABEL="$2"; OUT="$3"; shift 3
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
EXE="$APP/Contents/MacOS/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Contents/Info.plist")"
PROBE="$OUT/edge-probe"
swiftc -O "$HERE/edge-probe.swift" -o "$PROBE" || exit 1
printf '<!doctype html><title>edge</title><style>html{background:#00c800}</style>' > "$OUT/page.html"
WORK="$(mktemp -d /tmp/cra-edge.XXXXXX)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
PIDS=()
stop() { for p in ${PIDS[@]+"${PIDS[@]}"}; do kill "$p" 2>/dev/null; wait "$p" 2>/dev/null; done; PIDS=(); }
trap 'stop; rm -rf "$WORK"' EXIT
FAILED=0

# until_line <file> <regex> <seconds>
until_line() {
  for _ in $(seq $(($3 * 5))); do grep -qE "$2" "$1" 2>/dev/null && return 0; sleep 0.2; done
  echo "PROBE FAILED: no '$2' in $1 after $3 s"; tail -20 "$1" 2>/dev/null; FAILED=1; return 1
}

cra() { # <screen> <case> <settings.json>
  local screen="$1" name="$2" data="$WORK/$2" cmd="$WORK/$2.commands" log pid
  mkdir -p "$data"
  printf '%s' "$3" > "$data/settings.json"
  printf '{"sidebarWidth": 281.609375}' > "$data/windows.json"
  sed "s/\"appearance\": \"dark\"/\"appearance\": \"$(tr '[:upper:]' '[:lower:]' <<< "$appearance")\"/g" "$HERE/sidebar.json" > "$data/sidebar.json"
  log="$data/cra.log"
  CRA_DATA_DIR="$data" CRA_COMMAND_FILE="$cmd" CRA_TEST_BACKGROUND=0 CRA_TEST_SCREEN="$screen" CRA_TEST_REDUCE=off \
    "$EXE" --disable-software-updater -ApplePersistenceIgnoreState YES > "$OUT/$name.stdout.log" 2>&1 &
  pid=$!; PIDS+=("$pid")
  for _ in $(seq 300); do [ -e "$cmd" ] && break; sleep 0.2; done
  [ -e "$cmd" ] || { echo "PROBE FAILED: $name did not start"; tail -20 "$OUT/$name.stdout.log"; FAILED=1; return; }
  echo "cra://open?url=file://$OUT/page.html" >> "$cmd"
  sleep 3
  # The window's line follows macOS's Dark, not the space's; a default written under a running session doesn't reach it.
  { echo "cra://debug?systemAppearance=$(tr '[:upper:]' '[:lower:]' <<< "$appearance")"; echo "cra://debug?activate=1"; } >> "$cmd"
  sleep 1
  # The strip above the card, or edge to edge the top of the page (8 pt down), as the pointer finds them.
  if [ "${2##*-}" = edge ]; then
    echo "cra://debug?mainFrame=100,100,1000,700" >> "$cmd"
    sleep 1
    echo "cra://debug?windowDoubleClick=$name&at=600,8" >> "$cmd"
    until_line "$log" "window double click $name:" 15
  else
    echo "cra://debug?stripDoubleClick=$name" >> "$cmd"
    until_line "$log" "strip double click $name:" 15
  fi
  { echo "cra://debug?shadowMacOS=0"; echo "cra://debug?activate=1"; } >> "$cmd"
  sleep 1.5
  { echo "cra://debug?windowRim=$name"; echo "cra://debug?drawnShadow=$name"; } >> "$cmd"
  until_line "$log" "drawn shadow $name:" 10
  grep -hE "(strip double click|window double click|window rim|drawn shadow) $name:" "$log" | sed "s/^/[$name] cra.log /"
  local window; window="$(sed -nE "s/.*drawn shadow $name:.* window=([0-9]+).*/\1/p" "$log" | tail -1)"
  "$PROBE" measure "$screen" "$pid" "$name" "$OUT/$name.png" "$window" || FAILED=1
  # 1.0.4 draws the shadow and the line itself again from macOS 27.3 on (#2266), which no runner has: played on 27.0.
  # 1.0.3 has no such rule and can't read a minor version there.
  if [ "$(sw_vers -productVersion | cut -d. -f1)" = 27 ] && [ "$VERSION" != 1.0.3 ]; then
    { echo "cra://debug?shadowMacOS=27.3"; echo "cra://debug?activate=1"; } >> "$cmd"
    sleep 1.5
    echo "cra://debug?windowRim=as27.3-$name" >> "$cmd"
    until_line "$log" "window rim as27.3-$name:" 10
    grep -h "window rim as27.3-$name:" "$log" | sed "s/^/[as27.3-$name] cra.log /"
    "$PROBE" measure "$screen" "$pid" "as27.3-$name" "$OUT/as27.3-$name.png" "$window" || FAILED=1
  fi
  cp "$log" "$OUT/$name.cra.log"
  local now; now="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Contents/Info.plist")"
  [ "$now" = "$VERSION" ] || { echo "PROBE FAILED: $APP was $VERSION and is $now now"; FAILED=1; }
}

BEFORE="$(defaults read -g AppleInterfaceStyle 2>/dev/null)"
for appearance in Dark Light; do
  if [ "$appearance" = Dark ]; then defaults write -g AppleInterfaceStyle Dark; else defaults delete -g AppleInterfaceStyle 2>/dev/null; fi
  for screen in "$@"; do
    tag="$LABEL-$appearance-$([ "$screen" = main ] && echo main || echo 4k)"
    echo "=== $tag"
    "$PROBE" screen "$screen"
    "$PROBE" backdrop "$screen" > "$WORK/backdrop.log" 2>&1 & PIDS+=("$!")
    until_line "$WORK/backdrop.log" "backdrop ready" 10
    "$PROBE" control "$screen" "$appearance" > "$WORK/control.log" 2>&1 & control=$!; PIDS+=("$control")
    until_line "$WORK/control.log" "control ready" 10 && cat "$WORK/control.log"
    "$PROBE" measure "$screen" "$control" "$tag-control" "$OUT/$tag-control.png" || FAILED=1
    kill "$control"
    cra "$screen" "$tag-margin" '{"hasSeenImportPrompt": true, "toolbarDefaultMigrated": true, "warnBeforeQuitting": false, "warnBeforeQuittingDefaultMigrated": true}'
    kill "${PIDS[${#PIDS[@]}-1]}" 2>/dev/null; sleep 1
    cra "$screen" "$tag-edge" '{"hasSeenImportPrompt": true, "toolbarDefaultMigrated": true, "warnBeforeQuitting": false, "warnBeforeQuittingDefaultMigrated": true, "edgeToEdgeContent": true}'
    stop
    : > "$WORK/backdrop.log"; : > "$WORK/control.log"
  done
done
[ -n "$BEFORE" ] && defaults write -g AppleInterfaceStyle "$BEFORE"
exit "$FAILED"
