#!/bin/sh
# run-ui-tests.sh — the automated checklist shakedown + accessibility audit, on this Mac, as the Mac's iCloud account
# (the Sysop), against the PRODUCTION database (his OK 2026-11-02). Looks only: never posts, saves or deletes.
# Needs: the Mac awake and unlocked; it takes over the screen for ~5 minutes.
# Output: UITestResults/<date-time>/RESULTS.md (checklist rows), ACCESSIBILITY.md (Apple's audit), *.txt (screens seen).
cd "$(dirname "$0")/.." || exit 1
D="$HOME/Library/Containers/com.sandbox.legendapp.uitests.xctrunner/Data/tmp/LegendUITestTrees"
rm -rf "$D"
caffeinate -dimsu xcodebuild test -project Legend.xcodeproj -scheme Legend -destination 'platform=macOS' \
  -allowProvisioningUpdates LEGEND_MAC_ENTITLEMENTS=Legend-macUITest.entitlements -only-testing:LegendUITests \
  > /tmp/legend-uitests.log 2>&1
OUT="UITestResults/$(date +%Y-%m-%d-%H%M)"
mkdir -p "$OUT" && cp "$D"/* "$OUT"/ 2>/dev/null
tail -3 /tmp/legend-uitests.log
echo "PASS: $(grep -c 'PASS' "$OUT/RESULTS.md")  FAIL: $(grep -c 'FAIL' "$OUT/RESULTS.md")  → $OUT"
grep FAIL "$OUT/RESULTS.md"
