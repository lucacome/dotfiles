#!/bin/sh

set -eu

# mise is needed before the source state is read. bws is needed by the secret
# templates, so install it here and put it on PATH for this chezmoi process:
# the hook runs in a child shell, so installing only a mise shim is not enough.
if ! type mise >/dev/null 2>&1; then
case "$(uname -s)" in
Darwin)
    brew install mise
    ;;
Linux)
    apt-get update -y && apt-get install -y curl
    install -dm 755 /etc/apt/keyrings
    curl -fSs https://mise.jdx.dev/gpg-key.pub | tee /etc/apt/keyrings/mise-archive-keyring.asc 1>/dev/null
    echo "deb [signed-by=/etc/apt/keyrings/mise-archive-keyring.asc] https://mise.jdx.dev/deb stable main" | tee /etc/apt/sources.list.d/mise.list
    apt-get update -y
    apt-get install -y mise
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
        ln -sf "$bws_path" /usr/local/bin/bws
        ;;
    esac
fi
