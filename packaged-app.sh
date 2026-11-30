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
mkdir -p "$out"
old_version=2026.11.4
prefix=/tmp/pr201741-old
cli="$prefix/bin/openclaw"
profile=proof201741
app="$RUNNER_TEMP/pr201741-built/OpenClaw.app"
phase="$2"
if [[ "$phase" == gateway ]]; then
  export OPENCLAW_STATE_DIR="$HOME/.openclaw-$profile"
  db="$OPENCLAW_STATE_DIR/state/openclaw.sqlite"
  npm install --global --prefix "$prefix" --allow-scripts=openclaw "openclaw@$old_version"
  "$cli" --version
  run_gateway() {
    name="$1"
    shift
    echo "Older CLI: $name"
    if ! "$cli" --profile "$profile" "$@" > "$RUNNER_TEMP/$name.log" 2>&1; then
      echo "Gateway preparation failed at $name"
      python3 - "$RUNNER_TEMP/$name.log" <<'PY'
import re, sys
from pathlib import Path
lines = Path(sys.argv[1]).read_text(errors="replace").splitlines()
for line in lines[-15:]:
    if re.search(r"token|secret|private.key|bearer|password|device.id|api.key|BEGIN |cookie|https?://", line, re.I):
        continue
    line = re.sub(r"\x1b\[[0-9;]*[a-zA-Z]|[\w+/=-]{22,}|/[^\s]*|[\w.%-]+@[\w.-]+|\b(?:\d+\.){3}\d+\b", "[...]", line)
    print(line[:300])
PY
      return 1
    fi
  }
  run_gateway setup setup --baseline --workspace "$RUNNER_TEMP/test-workspace"
  run_gateway install gateway install --force --json
  if [[ ! -s "$db" ]]; then
    run_gateway prepare doctor --client-credentials --fix --non-interactive || true
  fi
  label="ai.openclaw.$profile"
  plist="$HOME/Library/LaunchAgents/$label.plist"
  if [[ ! -f "$plist" ]]; then
    echo "The older CLI did not leave the expected service definition."
    node -e 'const fs=require("node:fs");try{const v=JSON.parse(fs.readFileSync(process.argv[1]));for(const k of ["result","status","action","ok"])if(typeof v[k]==="boolean" || /^[a-z-]{1,40}$/.test(String(v[k])))console.log(k,String(v[k]))}catch{}' "$RUNNER_TEMP/install.log"
    exit 1
  fi
  # Keep the authentic service definition and let the owner finish opening its state.
  for _ in {1..30}; do [[ -s "$db" ]] && break; sleep 1; done
  if [[ ! -s "$db" ]]; then
    echo "Old owner did not initialize the shared SQLite database"
    run_gateway status gateway status || true
    exit 1
  fi
  target="gui/$(id -u)/$label"
  if launchctl print "$target" >/dev/null 2>&1; then launchctl bootout "$target"; fi
  for _ in {1..20}; do launchctl print "$target" >/dev/null 2>&1 || break; sleep 1; done
  if launchctl print "$target" >/dev/null 2>&1; then echo "Old service still loaded"; exit 1; fi
  if [[ ! -f "$plist" ]]; then echo "Service definition missing after bootout"; exit 1; fi
  schema=$(/usr/bin/sqlite3 -readonly "$db" 'PRAGMA user_version;')
  echo "Old owner database user_version=$schema; launch agent definition present"
  exit 0
fi
if [[ "$phase" == build ]]; then
  git init -q source
  cd source
  git fetch -q --depth=1 https://github.com/MertBasar0/openclaw.git "$sha"
  git checkout -q --detach "$sha"
  bash ../apply-build-fix.sh "$out/upstream-209400.patch"
  if [[ ! -d "$app" ]]; then
    npm install --global pnpm@12.15.0
    export BUILD_CONFIG=debug OPENCLAW_SKIP_MLX_TTS=1 SIGN_IDENTITY=- BUILD_ARCHS=arm64
    bash scripts/package-mac-app.sh
    mkdir -p "$(dirname "$app")"
    mv dist/OpenClaw.app "$app"
  fi
  codesign --verify --deep --strict "$app"
fi
info="$app/Contents/Info.plist"
app_sha=$(/usr/libexec/PlistBuddy -c 'Print :OpenClawGitCommit' "$info")
[[ "$sha" == "$app_sha" ]]
app_version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$info")
if [[ "$phase" == build ]]; then
  { echo "App commit $app_sha"; echo "App version $app_version"; echo "Older npm Gateway $old_version"; sw_vers; xcodebuild -version; } | tee "$out/build.txt"
  exit 0
fi
[[ "$phase" == observe || "$phase" == control ]]
swiftc capture-alert.swift -o "$RUNNER_TEMP/capture-alert"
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
  observed=0
  "$RUNNER_TEMP/capture-alert" "$app_pid" "$RUNNER_TEMP/$label.png" 'credentials need recovery' "$@" && observed=1
  /usr/bin/log show --last 6m --style compact --predicate "processIdentifier == $app_pid AND category == 'credentials'" > "$RUNNER_TEMP/$label-oslog"
  if [[ "$observed" != 1 ]]; then
    grep -Eio 'Refusing a forward database schema migration|schema does not match version|Credential startup failed|openclaw doctor --fix|Could not prepare local client credentials|credentials need recovery|app update required|SQLITE_[A-Z_]+|permission denied|operation not permitted|cannot find module' "$RUNNER_TEMP/$label-oslog" "$RUNNER_TEMP/$label.log" | cut -d: -f2- | sort -u || true
    stop_app
    return 1
  fi
  case "$label" in
    base|head) cause='Refusing a forward database schema migration' ;;
    native-control) cause='schema does not match version 1' ;;
  esac
  if ! grep -Fiq "$cause" "$RUNNER_TEMP/$label-oslog"; then
    echo "Missing matching credential log for $label"
    stop_app
    return 1
  fi
  cp "$RUNNER_TEMP/$label.png" "$RUNNER_TEMP/$label.txt" "$out/"
  echo "Observed $label alert. Matching text in this app process's credentials log: $cause" >> "$out/build.txt"
  stop_app
}
if [[ "$phase" == control ]]; then
  # The generic control uses a clean default profile independent of the named service.
  # The unnamed profile uses a separate native identity root on this fresh runner.
  profile=""
  root="$HOME/Library/Application Support/OpenClaw"
  if [[ -e "$root" ]]; then mv "$root" "$RUNNER_TEMP/identity-before-control"; fi
  mkdir -m 700 -p "$root/client"
  /usr/bin/sqlite3 "$root/client/credentials.sqlite" 'CREATE TABLE incompatible(value TEXT); PRAGMA user_version=1;'
  chmod 600 "$root/client/credentials.sqlite"
  observe native-control 'doctor' 'restore' 'backup'
elif [[ "$lane" == base ]]; then
  observe base 'doctor' 'restore' 'backup'
else
  observe head 'refusing a forward database schema migration' "$app_version" "$old_version" 'pr201741-old' 'openclaw update'
fi
