#!/bin/bash
# macOS bootstrap task: install the browse CLI (all macOS hosts) and, with
# --personal, set up the GitHub SSH key + gh login. Guarded so repeated
# bootstrap runs are cheap; failures retry on the next bootstrap.
set -eufo pipefail

if [ "$(uname -s)" != Darwin ]; then
    exit 0
fi

personal=0
if [ "${1:-}" = "--personal" ]; then
    personal=1
fi

# --- browse CLI for the opencode browse MCP server ---
# Non-interactive install: -a none prints the MCP entry instead of editing
# agent configs (mise manages opencode.jsonc).
if [ ! -x "$HOME/.local/bin/browse" ]; then
    # Node comes from brew on macOS (installed by the packages step), but
    # Homebrew's bin directory may not be on this process's PATH on a fresh
    # machine; fall back to mise's node.
    if command -v npx >/dev/null 2>&1; then
        npx -y @opencode/browse install -a none --no-open --no-wait --no-modify-path </dev/null
    elif command -v mise >/dev/null 2>&1; then
        mise exec node@latest -- npx -y @opencode/browse install -a none --no-open --no-wait --no-modify-path </dev/null
    else
        echo "install-browse: npx and mise not found; retrying on next bootstrap" >&2
        exit 1
    fi
fi

# --- personal GitHub setup ---
# Creates ~/.ssh/id_ed25519_github (selected by the "Host github.com" block in
# ~/.ssh/config), logs in with gh if needed, registers the key, and verifies
# ssh. The default ~/.ssh/id_ed25519 is never touched. Set
# FORCE_GITHUB_AUTH=1 to re-run after rotating the key.
if [ "$personal" != 1 ]; then
    exit 0
fi

state_dir="${XDG_STATE_HOME:-$HOME/.local/state}"
stamp="$state_dir/mise-github-auth-ok"
if [ -f "$stamp" ] && [ "${FORCE_GITHUB_AUTH:-0}" != 1 ]; then
    exit 0
fi

if ! command -v gh >/dev/null 2>&1; then
    echo "github-auth: gh not installed; retrying on next bootstrap" >&2
    exit 1
fi
if [ ! -t 0 ]; then
    # Exit non-zero so the stamp is not written and the next bootstrap retries.
    echo "github-auth: no terminal; run 'mise bootstrap --only task' from a terminal" >&2
    exit 1
fi

short=$(hostname -s)
title=$(scutil --get ComputerName 2>/dev/null || printf '%s' "$short")
key="$HOME/.ssh/id_ed25519_github"

if [ ! -f "$key" ]; then
    rm -f "$key.pub"
    echo "github-auth: generating $key" >&2
    ssh-keygen -t ed25519 -C "github.com:$short" -f "$key"
elif [ ! -f "$key.pub" ]; then
    echo "github-auth: deriving missing $key.pub" >&2
    tmp=$(mktemp "$key.pub.XXXXXX")
    if ssh-keygen -y -f "$key" >"$tmp"; then
        mv "$tmp" "$key.pub"
    else
        rm -f "$tmp"
        exit 1
    fi
fi

if ! gh auth status --hostname github.com >/dev/null 2>&1; then
    echo "github-auth: logging in to GitHub" >&2
    # --skip-ssh-key: never let gh upload a default key; this script does that.
    gh auth login --hostname github.com --git-protocol ssh --skip-ssh-key \
        --scopes admin:public_key
fi

# Load the key so ssh (and the check at the end) works without a prompt.
# macOS keeps it in the keychain.
ssh-add --apple-use-keychain "$key" 2>/dev/null ||
    ssh-add "$key" 2>/dev/null ||
    true

blob=$(awk '{print $2}' "$key.pub")
if ! gh api --hostname github.com --paginate user/keys --jq '.[].key' 2>/dev/null |
    awk '{print $2}' | grep -qxF "$blob"; then
    if GH_HOST=github.com gh ssh-key add "$key.pub" --title "$title (github.com)"; then
        echo "github-auth: registered $key as \"$title (github.com)\"" >&2
    else
        echo "github-auth: could not add the key; run 'gh auth refresh -h github.com -s admin:public_key', then bootstrap again" >&2
        exit 1
    fi
fi

# ssh -T exits 1 even on successful GitHub auth; with pipefail a direct
# pipeline would fail the test, so capture output and grep that instead.
ssh_out=$(ssh -T git@github.com 2>&1 || true)
if printf '%s' "$ssh_out" | grep -q 'successfully authenticated'; then
    echo "github-auth: ok" >&2
else
    echo "github-auth: ssh to github.com failing; run: ssh-add ~/.ssh/id_ed25519_github, then check ~/.ssh/config" >&2
    exit 1
fi

mkdir -p "$state_dir"
touch "$stamp"
