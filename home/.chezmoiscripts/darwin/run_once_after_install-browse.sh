#!/bin/bash

set -eufo pipefail

# Non-interactive npx install: -a none prints the MCP entry instead of
# editing agent configs (chezmoi manages opencode.jsonc.tmpl). Browser
# extension pairing stays manual per machine.
if [ -x "$HOME/.local/bin/browse" ]; then
    exit 0
fi

# Node is declared in mise tools, but this script can run before
# run_onchange_after_mise installs it; fall back to ephemeral mise exec.
if command -v npx >/dev/null 2>&1; then
    npx -y @opencode/browse install -a none --no-open --no-wait --no-modify-path </dev/null
elif command -v mise >/dev/null 2>&1; then
    mise exec node@latest -- npx -y @opencode/browse install -a none --no-open --no-wait --no-modify-path </dev/null
else
    echo "install-browse: npx and mise not found; retrying on next apply" >&2
    exit 1
fi
