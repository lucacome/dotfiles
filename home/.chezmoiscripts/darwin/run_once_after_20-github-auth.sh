#!/bin/bash
# One-shot GitHub setup for this machine: create a dedicated GitHub SSH key,
# log in with gh if needed, and register that key with the account.
#
# The key is ~/.ssh/id_ed25519_github, selected by the "Host github.com" block
# in ~/.ssh/config (managed by chezmoi). The default ~/.ssh/id_ed25519 is never
# read, generated, or uploaded, so a personal key for other hosts stays out of
# your GitHub account.
#
# Re-run after cancelling or rotating the key:
#   chezmoi state delete-bucket --bucket=scriptState && chezmoi apply
set -eufo pipefail

if ! command -v gh >/dev/null 2>&1; then
	echo "github-auth: gh not installed yet; re-run 'chezmoi apply'" >&2
	exit 0
fi
if [ ! -t 0 ]; then
	echo "github-auth: no terminal, skipping" >&2
	exit 0
fi

short=$(hostname -s)
title=$(scutil --get ComputerName 2>/dev/null || printf '%s' "$short")
key="$HOME/.ssh/id_ed25519_github"

if [ ! -f "$key.pub" ]; then
	echo "github-auth: generating $key" >&2
	mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
	ssh-keygen -t ed25519 -C "github.com:$short" -f "$key"
fi

if ! gh auth status >/dev/null 2>&1; then
	echo "github-auth: logging in to GitHub" >&2
	# --skip-ssh-key: never let gh upload a default key; this script does that.
	gh auth login --hostname github.com --git-protocol ssh --skip-ssh-key \
		--scopes admin:public_key
fi

# Load the key so ssh (and the check at the end) works without a prompt.
# macOS keeps it in the keychain; everywhere else the agent holds it.
ssh-add --apple-use-keychain "$key" 2>/dev/null ||
	ssh-add "$key" 2>/dev/null ||
	true

blob=$(awk '{print $2}' "$key.pub")
if ! gh api --paginate user/keys --jq '.[].key' 2>/dev/null |
	awk '{print $2}' | grep -qxF "$blob"; then
	if gh ssh-key add "$key.pub" --title "$title (github.com)"; then
		echo "github-auth: registered $key as \"$title (github.com)\"" >&2
	else
		echo "github-auth: could not add the key; run: gh auth refresh -h github.com -s admin:public_key" >&2
		exit 0
	fi
fi

if ssh -T git@github.com 2>&1 | grep -q 'successfully authenticated'; then
	echo "github-auth: ok" >&2
else
	echo "github-auth: ssh to github.com failing; run: ssh-add ~/.ssh/id_ed25519_github, then check ~/.ssh/config" >&2
fi
