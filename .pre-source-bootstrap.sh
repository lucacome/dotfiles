#!/bin/sh

set -eu

# Root (rpi/pve already run as root) needs no sudo; a desktop user does —
# but only when a system install/link is actually needed. If mise+bws are
# already present, a non-root user without sudo must not abort here.
SUDO=""
if [ "$(id -u)" -ne 0 ] && command -v sudo >/dev/null 2>&1; then
    SUDO="sudo "
fi

require_sudo() {
    if [ "$(id -u)" -ne 0 ] && [ -z "$SUDO" ]; then
        echo "need root or sudo to $1" >&2
        exit 1
    fi
}

# Darwin only: ensure brew is on PATH before any brew use (mise install or
# the bws link below), even when mise already exists. Try the known install
# prefixes FIRST: the hook's PATH may lack brew while brew is already
# installed, and the official installer aborts (non-zero) on an existing
# install — under set -e that would kill the bootstrap before shellenv.
ensure_brew() {
    if type brew >/dev/null 2>&1; then
        return 0
    fi
    if [ -x /opt/homebrew/bin/brew ]; then
        eval "$(/opt/homebrew/bin/brew shellenv)"
        return 0
    fi
    if [ -x /usr/local/bin/brew ]; then
        eval "$(/usr/local/bin/brew shellenv)"
        return 0
    fi
    /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
    if ! type brew >/dev/null 2>&1; then
        if [ -x /opt/homebrew/bin/brew ]; then
            eval "$(/opt/homebrew/bin/brew shellenv)"
        elif [ -x /usr/local/bin/brew ]; then
            eval "$(/usr/local/bin/brew shellenv)"
        fi
    fi
}

# mise is needed before the source state is read. bws is needed by the secret
# templates, so install it here and put it on PATH for this chezmoi process:
# the hook runs in a child shell, so installing only a mise shim is not enough.
if ! type mise >/dev/null 2>&1; then
case "$(uname -s)" in
Darwin)
    ensure_brew
    brew install mise
    ;;
Linux)
    require_sudo "install mise"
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
        ensure_brew
        ln -sf "$bws_path" "$(brew --prefix)/bin/bws"
        ;;
    Linux)
        require_sudo "link bws into /usr/local/bin"
        ${SUDO}ln -sf "$bws_path" /usr/local/bin/bws
        ;;
    esac
fi
