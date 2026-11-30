"""Extract the specific cause and presentation text from the launched process's logs."""
import json
import re
import sys
from pathlib import Path

label, app_version, old_version, source, output = sys.argv[1:]
entries = json.loads(Path(source).read_text())
lines = [entry["eventMessage"] for entry in entries if isinstance(entry.get("eventMessage"), str)]
title = "OpenClaw client credentials need recovery. "
generic = ("Quit OpenClaw, run openclaw doctor --fix with the matching CLI, then reopen OpenClaw. "
           "If you restored a backup, restore its matching client credentials too.")
causes = [line for line in lines if "Credential startup failed:" in line]
presentations = [line.split(title, 1)[1].strip() for line in lines if title in line]
if causes:
    excerpt = causes[0].split("Credential startup failed:", 1)[1].strip()
    if not re.search(r"token|secret|bearer|password|api.key|private.key|https?://", excerpt, re.I):
        print("Credential failure class:", re.sub(r"/[^\s]+|[\w+/=-]{24,}|\b(?:\d+\.){3}\d+\b", "[...]", excerpt)[:400])
if label == "native-control":
    cause = "Local client credential schema does not match version 1"
    if not any(cause in line for line in causes):
        sys.exit("Missing native schema error")
else:
    pattern = (rf"Refusing a forward database schema migration: this CLI is {re.escape(app_version)} "
               rf"but the Gateway service runs {re.escape(old_version)} from "
               r"((?:/private)?/tmp/pr201741-old/lib/node_modules/openclaw); "
               r"run openclaw update \(or the CLI from \1\)\.")
    matches = [re.search(pattern, line) for line in causes]
    cause = next((match.group() for match in matches if match), None)
    if not cause:
        sys.exit("Missing real older-service refusal with both versions, install root and recovery command")
expected = cause if label == "head" else generic
if expected not in presentations:
    sys.exit("Missing matching presentation text in the credentials log")
Path(output).write_text(f"Underlying failure (excerpt): {cause}\nAlert presentation log: {title}{expected}\n")
