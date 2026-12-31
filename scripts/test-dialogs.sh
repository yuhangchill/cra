#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
TEST_DIR="$(mktemp -d "${TMPDIR:-/tmp/}cra-dialog-tests.XXXXXX")"
trap 'rm -rf "$TEST_DIR"' EXIT
source scripts/harness-cracore.sh
# Carry the harness coverage and sanitizer modes through both compilers.
swift_flags=(-swift-version 5 -parse-as-library)
clang_flags=(-fobjc-arc)
for flag in ${CRA_TEST_SWIFTC_FLAGS:-}; do
  swift_flags+=("$flag")
  case "$flag" in
    -profile-generate) clang_flags+=(-fprofile-instr-generate) ;;
    -profile-coverage-mapping) clang_flags+=(-fcoverage-mapping) ;;
    -sanitize=*) clang_flags+=("-f${flag#-}") ;;
  esac
done
xcrun swiftc "${swift_flags[@]}" \
  "${CRACORE[@]}" \
  Sources/Cra/UI/Colors.swift Sources/Cra/UI/BrandMark.swift \
  Sources/Cra/UI/Windows/DialogComponents.swift Sources/Cra/UI/Windows/AppDialog.swift Sources/Cra/UI/Windows/DialogClick.swift \
  Sources/Cra/Services/Scheduler.swift Sources/Cra/Services/ExtensionInstallPrompts.swift Sources/Cra/Services/PasswordSavePrompts.swift Tests/Support/ManualScheduler.swift \
  Sources/Cra/UI/Settings/ProfileActions.swift Sources/Cra/UI/Settings/ProfileCopySheet.swift Sources/Cra/UI/Settings/ProfileExtensionPicker.swift Sources/Cra/UI/Onboarding/ImportList.swift \
  Tests/DialogTests.swift -o "$TEST_DIR/dialog-tests"
dialog="$TEST_DIR/dialog-tests"
if [ -n "${CRA_DIALOG_SNAPSHOTS:-}" ]; then
  # BrandMark looks in Bundle.main, just as in the shipping app.
  app="$TEST_DIR/DialogTests.app/Contents"
  mkdir -p "$app/MacOS" "$app/Resources/brand"
  cp resources/brand/cra-mark@2x.png resources/brand/cra-mark-mono.png "$app/Resources/brand/"
  cp "$dialog" "$app/MacOS/DialogTests"
  plutil -create xml1 "$app/Info.plist"
  plutil -insert CFBundleExecutable -string DialogTests "$app/Info.plist"
  plutil -insert CFBundlePackageType -string APPL "$app/Info.plist"
  dialog="$app/MacOS/DialogTests"
fi
"$dialog"
xcrun clang++ -std=c++17 "${clang_flags[@]}" -Iengine/chromium -framework AppKit \
  engine/chromium/cra/page_dialog_sheet.mm Tests/PageDialogSheetTests.mm -o "$TEST_DIR/page-dialog-sheet-tests"
"$TEST_DIR/page-dialog-sheet-tests"
[ -z "${CRA_TEST_KEEP:-}" ] || cp "$TEST_DIR/dialog-tests" "$TEST_DIR/page-dialog-sheet-tests" "$CRA_TEST_KEEP/"
