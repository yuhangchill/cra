#!/bin/bash
# For a clean GitHub Actions macOS desktop only. All content is synthetic.
set -euo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && "${RUNNER_OS:-}" == macOS ]] || exit 2
out="$PWD/evidence"
work="$(mktemp -d "$RUNNER_TEMP/overview.XXXXXXXX")"
data="$work/profile"
mkdir -p "$out" "$data"
cmd="$work/commands"
log="$data/cra.log"
app="$RUNNER_TEMP/Cra.app/Contents/MacOS/Cra"
clang -fobjc-arc -framework AppKit scripts/hid-click/click.m -o "$work/move"
clang -fobjc-arc -framework AppKit scripts/cover-window/cover.m -o "$work/cover"
clang -fobjc-arc -framework AppKit probe/keys.m -o "$work/keys"
motion() {
  osascript -l JavaScript -e 'ObjC.import("AppKit"); $.NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion' || echo unknown
}
# CRA_TEST_REDUCE only changes the app. Check what the disposable desktop actually uses.
echo "Desktop Reduce Motion before: $(motion)"
if defaults write com.apple.universalaccess reduceMotion -bool false; then
  killall Dock || true
  sleep 4
fi
echo "Desktop Reduce Motion after: $(motion)"
# Same Notion favorite, history and active page arrangement as the app's own test.
for f in settings.json sidebar.json history.json; do
  sed -n "s/^seed $f //p" Tests/Scenarios/recent-pages-preview.scenario > "$data/$f"
  test -s "$data/$f"
done
printf '<!doctype html><title>Probe</title><style>body{background:#163d66;color:white;font:32px system-ui;text-align:center;padding-top:26vh}</style>Cra 1.0.6' > "$work/test.html"
CRA_DATA_DIR="$data" CRA_COMMAND_FILE="$cmd" CRA_TEST_BACKGROUND=0 CRA_TEST_SCREEN=main CRA_TEST_REDUCE=off \
  "$app" --disable-software-updater -ApplePersistenceIgnoreState YES >"$work/app.log" 2>&1 &
pid=$!
cover=''
cleanup() {
  if [[ -f "$log" ]]; then
    grep -E 'preview card|mission control:|row point:|drawn shadow start:|Mission Control' "$log" | tail -50 || true
  fi
  if [[ -n "$cover" ]]; then kill "$cover" 2>/dev/null || true; fi
  kill "$pid" 2>/dev/null || true
}
trap cleanup EXIT
for i in {1..240}; do [[ ! -e "$cmd" ]] || break; sleep 0.2; done
[[ -e "$cmd" ]] || { echo "Cra did not start"; exit 1; }
debug() { echo "cra://debug?$1" >> "$cmd"; }
await_log() {
  for i in {1..80}; do grep -qE "$1" "$log" 2>/dev/null && return 0; sleep 0.1; done
  echo "Missing $1"; return 1
}
snap() { /usr/sbin/screencapture -x -m "$out/$1.png" || echo "No screenshot for $1"; }
echo "cra://open?url=file://$work/test.html" >> "$cmd"
sleep 3
debug 'mainFrame=40,36,940,600'
sleep 1
# Another large window makes the browser shrink even on an otherwise empty desktop.
"$work/cover" "$pid" >"$work/cover.log" 2>&1 &
cover=$!
sleep 1
debug 'activate=1'
sleep 1
debug 'drawnShadow=start'
debug 'rowPoint=E0000000-0000-0000-0000-000000000003'
await_log 'drawn shadow start:'
await_log 'row point: [0-9]+ [0-9]+'
main=$(sed -nE 's/.*drawn shadow start:.* window=([0-9]+).*/\1/p' "$log" | tail -1)
read -r x y <<< "$(sed -nE 's/.*row point: ([0-9]+) ([0-9]+).*/\1 \2/p' "$log" | tail -1)"
echo "Browser $main, favorite at $x $y"
move() { "$work/move" "$pid" "$1" "$2" 0 || true; }
hover() {
  move "$x" "$y"
  sleep 1
  debug "previewShown=$1Pointer"
  sleep 0.5
  if ! grep -q "preview card ${1}Pointer: shown on the window" "$log"; then
    echo "Real pointer did not open a preview. Using Cra's FavoriteTileView hover hook for $1."
    debug 'hover=FavoriteTileView,0'
    sleep 1
  fi
  debug "previewShown=${1}Ready"
  await_log "preview card ${1}Ready: shown on the window"
}
move 700 440
sleep 0.5
snap plain
hover control
snap control
move 700 440
sleep 1
debug 'previewShown=away'
sleep 0.5
snap away
if ! grep -q 'preview card away: none' "$log"; then echo "Pointer-away control inconclusive"; fi
debug 'previewDismiss=1'
sleep 0.3
for mode in ${PROBE_MODES:-shortcut application pending swipe}; do
  debug 'activate=1'
  sleep 0.5
  if [[ "$mode" != pending ]]; then hover "$mode"; fi
  snap "$mode-before"
  python3 -u probe/cra_hover.py --pid "$pid" --main-id "$main" --seconds 5.0 > "$out/$mode.txt" &
  tracker=$!
  sleep 0.55
  if [[ "$mode" == swipe ]]; then
    # A sent gesture is not evidence it worked. Look for the desktop and
    # the Cra window moving in the screenshots and WindowServer records.
    "$work/keys" swipe &
    gesture=$!
    for i in {1..6}; do
      sleep 0.32
      snap "$mode-$i" &
      if [[ $i == 3 || $i == 5 ]]; then
        debug 'missionControl=state'
        debug "previewShown=swipe$i"
      fi
    done
    wait "$gesture"
    wait "$tracker"
    cat "$out/$mode.txt"
    snap "$mode-after"
    debug 'missionControl=state'
    debug "previewShown=swipeAfter"
    "$work/keys" escape
    sleep 1
    move 700 440
    sleep 0.7
    debug 'previewDismiss=1'
    sleep 0.3
    continue
  fi
  if [[ "$mode" == pending ]]; then
    # Enter while Cra's 250 ms timer is still pending. The helper itself
    # spends 150 ms after posting the mouse movement, so run it in parallel.
    move "$x" "$y" &
    sleep 0.07
    "$work/keys" up &
  elif [[ "$mode" == shortcut ]]; then
    "$work/keys" up &
  else
    debug 'missionControl=open'
  fi
  sleep 0.08
  snap "$mode-early" &
  sleep 0.06
  snap "$mode-1" &
  sleep 0.08
  snap "$mode-2" &
  sleep 0.13
  snap "$mode-3" &
  sleep 0.35
  snap "$mode-4" &
  sleep 0.65
  debug 'missionControl=state'
  debug "previewShown=${mode}During"
  snap "$mode-5"
  sleep 1
  snap "$mode-6"
  wait "$tracker"
  cat "$out/$mode.txt"
  "$work/keys" escape
  sleep 1.5
  debug 'missionControl=state'
  debug "previewShown=${mode}After"
  snap "$mode-after"
  move 700 440
  sleep 0.7
  debug 'previewDismiss=1'
  sleep 0.3
done
