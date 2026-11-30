#!/bin/bash
set -euo pipefail
lane="$1"
case "$lane" in
  base) sha=39607dbb88223eebb4e2e31492da99abbd35bb43 ;;
  head) sha=211c313166bd7c1427c244727d1a79314d9fad1f ;;
  *) exit 2 ;;
esac
[[ "$GITHUB_ACTIONS" == true && "$RUNNER_OS" == macOS ]]
out="$PWD/verified"
mkdir "$out"
swiftc capture-alert.swift -o "$RUNNER_TEMP/capture-alert"
git init -q source
cd source
git fetch -q --depth=1 https://github.com/MertBasar0/openclaw.git "$sha"
git checkout -q --detach "$sha"
bash ../apply-build-fix.sh "$out/upstream-209400.patch"
npm install --global pnpm@12.15.0
export BUILD_CONFIG=debug OPENCLAW_SKIP_MLX_TTS=1 SIGN_IDENTITY=- BUILD_ARCHS=arm64
bash scripts/package-mac-app.sh
app=dist/OpenClaw.app
info="$app/Contents/Info.plist"
app_sha=$(/usr/libexec/PlistBuddy -c 'Print :OpenClawGitCommit' "$info")
[[ "$sha" == "$app_sha" ]]
app_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info")
{ echo "App commit $app_sha"; echo "App version $app_version"; sw_vers; xcodebuild -version; } | tee "$out/build.txt"
old_version=2026.11.4
prefix=/tmp/pr201741-old
npm install --prefix "$prefix" "openclaw@$old_version" --allow-scripts=openclaw
cli="$prefix/node_modules/.bin/openclaw"
profile=proof201741
"$cli" --profile "$profile" setup --baseline --workspace "$RUNNER_TEMP/test-workspace" > "$RUNNER_TEMP/setup.log" 2>&1
"$cli" --profile "$profile" gateway install --force > "$RUNNER_TEMP/install.log" 2>&1
"$cli" --profile "$profile" gateway stop > "$RUNNER_TEMP/stop.log" 2>&1
app_pid=
stop_app() {
  if [[ -n "$app_pid" ]] && kill -0 "$app_pid" 2>/dev/null; then
    kill "$app_pid" || true
    for _ in {1..15}; do kill -0 "$app_pid" 2>/dev/null || break; sleep 1; done
    if kill -0 "$app_pid" 2>/dev/null; then kill -KILL "$app_pid"; fi
    wait "$app_pid" || true
  fi
  app_pid=
}
trap stop_app EXIT
observe() {
  label="$1"
  shift
  OPENCLAW_PROFILE="$profile" "$app/Contents/MacOS/OpenClaw" > "$RUNNER_TEMP/$label.log" 2>&1 &
  app_pid=$!
  "$RUNNER_TEMP/capture-alert" "$app_pid" "$RUNNER_TEMP/$label.png" 'credentials need recovery' "$@"
  /usr/bin/log show --last 6m --style compact --predicate "processIdentifier == $app_pid AND category == 'credentials'" > "$RUNNER_TEMP/$label-oslog"
  case "$label" in
    base|head) grep -Fiq 'Refusing a forward database schema migration' "$RUNNER_TEMP/$label-oslog" ;;
    native-control) grep -Eiq 'schema does not match version|incompatible' "$RUNNER_TEMP/$label-oslog" ;;
  esac
  cp "$RUNNER_TEMP/$label.png" "$RUNNER_TEMP/$label.txt" "$out/"
  echo "Observed $label alert and matching failure in app credential logs." >> "$out/build.txt"
  stop_app
}
if [[ "$lane" == base ]]; then
  observe base 'doctor' 'restore' 'backup'
else
  observe head 'refusing a forward database schema migration' "$app_version" "$old_version" 'pr201741-old' 'openclaw update'
  "$cli" --profile "$profile" gateway uninstall > "$RUNNER_TEMP/uninstall.log" 2>&1
  root="$HOME/Library/Application Support/OpenClaw"
  if [[ -e "$root" ]]; then mv "$root" "$RUNNER_TEMP/identity-before-control"; fi
  mkdir -m 700 -p "$root/client"
  /usr/bin/sqlite3 "$root/client/credentials.sqlite" 'CREATE TABLE incompatible(value TEXT); PRAGMA user_version=1;'
  chmod 600 "$root/client/credentials.sqlite"
  observe native-control 'doctor' 'restore' 'backup'
fi
