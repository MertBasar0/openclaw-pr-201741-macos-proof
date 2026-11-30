#!/bin/bash
# Run inside either pinned checkout. Save the exact upstream-only build fix.
set -euo pipefail
patch_path="$1"
commit=6c41f24c09118f0f37381bbebf7e26d4768518da
source_file=apps/shared/OpenClawKit/Sources/OpenClawChatUI/ChatTypingIndicatorBubble.swift
git fetch -q --depth=2 https://github.com/openclaw/openclaw.git "$commit"
git diff --no-ext-diff "$commit^" "$commit" -- "$source_file" > "$patch_path"
git apply --check "$patch_path"
git apply "$patch_path"
echo "Applied build-only upstream PR 209400 ($commit) to the test checkout."
