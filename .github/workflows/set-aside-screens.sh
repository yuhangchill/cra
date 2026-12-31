#!/bin/bash
set -euo pipefail
shots="$PWD/build/collect-shots"
mkdir -p "$shots"
if [ -n "${CRA_TEST_SCREEN:-}" ]; then
  echo "Using $CRA_TEST_SCREEN"
elif scripts/virtual-display.sh; then
  export CRA_TEST_SCREEN="Cra Test Display"
else
  echo "Using the runner's display"
fi
export CRA_SCENARIO_VM=1 CRA_TEST_REDUCE=off CRA_BUDGETS=report
failed=()
for lang in zh-Hans en; do
  for state in off on; do
    name="settings-aside-$lang-$state"
    toggle=false
    if [ "$state" = on ]; then toggle=true; fi
    cat > "Tests/Scenarios/$name.scenario" <<EOF
env CRA_L10N_LANGUAGE=$lang
arg -AppleLanguages
arg ($lang)
seed settings.json {"hasSeenImportPrompt":true,"toolbarDefaultMigrated":true,"showToolbar":false,"tidyTabs":false,"setTabsAside":$toggle}
cra://debug?activate=1
wait 0.5
cra://debug?settingsPane=tabs/behavior
wait 2
cra://debug?windowPicture=$shots/$name.png&target=settings
wait 0.5
cra://debug?settingsSwitches=$name
cra://debug?settingsLayout=tabs/behavior
cra://debug?settingsTitle=$name
cra://debug?settingsRows=$name&find=Set tabs aside for later
wait 0.5
EOF
    scripts/scenario.sh "$name" || failed+=("$name")
    log="build/scenarios/$name/cra.log"
    grep 'settings layout tabs/behavior:' "$log" || failed+=("layout-missing-$name")
    if grep -q 'settings layout tabs/behavior:.*Set tabs aside for later:' "$log"; then failed+=("wrapped-$name"); fi
    if [ -s "$shots/$name.png" ]; then sips -g pixelWidth -g pixelHeight "$shots/$name.png"; else failed+=("no-$name"); fi
  done
done
if [ "${#failed[@]}" -gt 0 ]; then echo "Failed: ${failed[*]}"; exit 1; fi
