#!/bin/bash
set -euo pipefail
lane="$1"
base=39607dbb88223eebb4e2e31492da99abbd35bb43
head=4de47abe7a24519d3a60124757ba57a2e3fd62e2
out="$PWD/receipts"
mkdir -p "$out"
git init -q source
cd source
git remote add origin https://github.com/MertBasar0/openclaw.git
git fetch -q --depth=1 origin "$base" "$head"
case "$lane" in
  base|head) git checkout -q --detach "${!lane}" ;;
  *) exit 2 ;;
esac
bash ../apply-build-fix.sh "$out/upstream-209400.patch"
if [[ "$lane" == base ]]; then
  testfile=apps/macos/Tests/OpenClawIPCTests/ClientCredentialStartupTests.swift
  git diff --no-color "$base" "$head" -- "$testfile" > "$RUNNER_TEMP/tests.diff"
  awk '/^@@ / { if (++h == 2) exit } {print}' "$RUNNER_TEMP/tests.diff" > "$out/regression.patch"
  git apply "$out/regression.patch"
fi
export DEVELOPER_DIR=/Applications/Xcode_26.4.1.app/Contents/Developer
{ git rev-parse HEAD; sw_vers; xcodebuild -version; swift --version; node --version; df -h .; } | tee "$out/environment.txt"
npm install --global pnpm@12.15.0
pnpm --filter '@openclaw/mermaid-renderer...' --filter '@openclaw/gateway-protocol...' install --frozen-lockfile
node scripts/prepare-apple-mermaid.mjs
swift build --package-path apps/macos --build-system native --enable-code-coverage --disable-index-store -Xswiftc -gline-tables-only --build-tests
set +e
node scripts/test-macos-native.mts named --package-path apps/macos --build-system native --enable-code-coverage --skip-build --filter ClientCredentialStartupTests > "$out/test.log" 2>&1
rc=$?
set -e
cat "$out/test.log"
printf '%s\n' "$rc" > "$out/exit-code.txt"
python3 - "$lane" "$rc" "$out/test.log" <<'PY'
import pathlib, re, sys
lane, status, path = sys.argv[1:]
log = pathlib.Path(path).read_text()
name = "settled CLI schema refusal carries its recovery suggestion"
if lane == "head":
    passed = status == "0" and re.search(re.escape(name) + r"[^\n]*passed", log) and re.search(r"Test run with [1-9]\d* tests?[^\n]*passed", log)
    passed = passed and re.search(r'app-owned service keeps generic recovery when replacement is ineligible[^\n]*2 test cases passed', log)
else:
    passed = status != "0" and re.search(re.escape(name) + r"[^\n]*failed", log) and "localizedRecoverySuggestion" in log and re.search(r"with 1 issue", log) and "Expectation failed" in log
if not passed:
    sys.exit(f"{lane}: evidence did not meet the acceptance criteria")
print(f"{lane}: expected behavior confirmed")
PY
