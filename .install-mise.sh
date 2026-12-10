#!/bin/sh

set -eu

# Root (rpi/pve already run as root) needs no sudo; a desktop user does.
if [ "$(id -u)" -eq 0 ]; then
    SUDO=""
elif command -v sudo >/dev/null 2>&1; then
    SUDO="sudo "
else
    echo "need root or sudo to install mise" >&2
    exit 1
fi

# mise is needed before the source state is read. bws is needed by the secret
# templates, so install it here and put it on PATH for this chezmoi process:
# the hook runs in a child shell, so installing only a mise shim is not enough.
if ! type mise >/dev/null 2>&1; then
case "$(uname -s)" in
Darwin)
    if ! type brew >/dev/null 2>&1; then
        /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    fi
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
    fi
    brew install mise
    ;;
Linux)
    ${SUDO}apt-get update -y && ${SUDO}apt-get install -y curl git
    ${SUDO}install -dm 755 /etc/apt/keyrings
    curl -fSs https://mise.jdx.dev/gpg-key.pub | ${SUDO}tee /etc/apt/keyrings/mise-archive-keyring.asc 1>/dev/null
    [ -s /etc/apt/keyrings/mise-archive-keyring.asc ] || {
        echo "mise GPG key download failed (empty keyring)" >&2
        exit 1
    }
    echo "deb [signed-by=/etc/apt/keyrings/mise-archive-keyring.asc] https://mise.jdx.dev/deb stable main" | ${SUDO}tee /etc/apt/sources.list.d/mise.list
    ${SUDO}apt-get update -y
    ${SUDO}apt-get install -y mise
    ;;
*)
    echo "unsupported OS" >&2
    exit 1
    ;;
esac
fi

if ! command -v bws >/dev/null 2>&1 || ! bws --version >/dev/null 2>&1; then
    mise use -g bitwarden-secrets-manager@latest
    bws_path=$(mise which bws)
    case "$(uname -s)" in
    Darwin)
        ln -sf "$bws_path" "$(brew --prefix)/bin/bws"
        ;;
    Linux)
        ${SUDO}ln -sf "$bws_path" /usr/local/bin/bws
        ;;
    esac
fi
