#!/bin/sh
# Isolated smoke test for the mise bootstrap prototype (mise.toml + dotfiles/).
#
# Runs mise in throwaway HOME/XDG/MISE state directories with dummy secrets, so
# it never touches the real machine or config. Exit 77 when mise is not
# installed, mirroring tests/update-all.sh's skip convention.
set -eu

if ! command -v mise >/dev/null 2>&1; then
    echo "mise not found; skipping mise prototype smoke test"
    exit 77
fi

repo=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
sb=$(mktemp -d "${TMPDIR:-/tmp}/mise-dotfiles-smoke.XXXXXX")
trap 'rm -rf "$sb"' EXIT

PY=
for cand in /opt/homebrew/bin/python3 /usr/bin/python3 python3; do
    case "$cand" in
        */*) [ -x "$cand" ] || continue ;;
    esac
    if "$cand" -c 'import json' >/dev/null 2>&1; then
        PY=$cand
        break
    fi
done

fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

OS=$(uname -s)
case "$OS" in
    Darwin) platform=macos ;;
    Linux) platform=linux ;;
    *) platform=other ;;
esac

run_mise() {
    _rm_profile=$1
    shift
    env \
        HOME="$HOME_SB" \
        XDG_CONFIG_HOME="$sb/config" \
        XDG_DATA_HOME="$sb/data" \
        XDG_STATE_HOME="$sb/state" \
        XDG_CACHE_HOME="$sb/cache" \
        MISE_CONFIG_DIR="$sb/config/mise" \
        MISE_DATA_DIR="$sb/data/mise" \
        MISE_STATE_DIR="$sb/state/mise" \
        MISE_CACHE_DIR="$sb/cache/mise" \
        MISE_TMP_DIR="$sb/tmp" \
        MISE_CEILING_PATHS="$(dirname "$repo")" \
        MISE_YES=1 \
        MISE_ENV="$_rm_profile" \
        GIT_EMAIL="dummy@example.invalid" \
        SSH_CERT_EMAIL="dummy-cert@example.invalid" \
        STEP_CA_URL="https://step-ca.invalid" \
        mise "$@"
}

assert_mode() {
    [ -n "$PY" ] || return 0
    if "$PY" - "$1" "$2" <<'PY'
import os, sys
path, want = sys.argv[1], int(sys.argv[2], 8)
got = os.stat(path).st_mode & 0o777
sys.exit(0 if got == want else 1)
PY
    then
        : # quiet per-file pass; the profile summary below reports it
    else
        bad "mode $2 $1"
    fi
}

check_jsonc() {
    "$PY" - "$1" "$platform" "$2" <<'PY'
import json, re, sys
path, platform, profile = sys.argv[1:4]
text = open(path).read()
text = re.sub(r"(?m)^\s*//.*$", "", text)
d = json.loads(text)
servers = d["mcp"]["servers"]
assert "mise" in servers and "atuin" in servers, sorted(servers)
assert ("browse" in servers) == (platform == "macos"), sorted(servers)
assert ("context7" in servers) == (not (platform == "linux" and profile == "dev")), sorted(servers)
PY
}

cd "$repo"

for profile in base personal dev; do
    case "$profile" in
        base) profile_env="" ;;
        *) profile_env=$profile ;;
    esac
    HOME_SB="$sb/home-$profile"
    mkdir -p "$HOME_SB"

    if ! run_mise "$profile_env" trust mise.toml >/dev/null 2>"$sb/trust.log"; then
        bad "trust ($profile): $(head -1 "$sb/trust.log")"
        continue
    fi

    cfg=$(run_mise "$profile_env" config ls 2>&1 || true)
    case "$platform" in
        macos) expect_os=mise.macos.toml ;;
        linux) expect_os=mise.linux.toml ;;
        *) expect_os= ;;
    esac
    if [ -n "$expect_os" ]; then
        printf '%s\n' "$cfg" | grep -q "$expect_os" || bad "config env auto-load $expect_os ($profile)"
    fi
    if [ -n "$profile_env" ]; then
        printf '%s\n' "$cfg" | grep -q "mise.$profile_env.toml" || bad "config env load mise.$profile_env.toml"
    fi

    # Two applies: .zshenv gains ~/bin once rex-pane.sh has been deployed.
    for pass in 1 2; do
        if ! run_mise "$profile_env" dot apply -y >"$sb/apply.log" 2>&1; then
            bad "dot apply pass $pass ($profile)"
            head -20 "$sb/apply.log"
            break
        fi
    done
    if [ "$fail" -eq 0 ]; then
        if run_mise "$profile_env" dot diff >"$sb/diff.log" 2>&1; then
            grep -qE '^(dotfile|edit|would|[-+]{3})' "$sb/diff.log" &&
                bad "dot diff reports pending changes ($profile): $(head -1 "$sb/diff.log")"
        else
            bad "dot diff exit ($profile)"
        fi
    fi
    run_mise "$profile_env" dot apply --dry-run >/dev/null 2>&1 || bad "dot apply --dry-run ($profile)"
    run_mise "$profile_env" tasks validate >/dev/null 2>&1 || bad "tasks validate ($profile)"
    run_mise "$profile_env" bootstrap --only dotfiles --dry-run >/dev/null 2>&1 ||
        bad "bootstrap --only dotfiles --dry-run ($profile)"

    for f in .zshrc .aliases .zshenv .config/git/config .config/mise/config.toml .config/atuin/config.toml .config/oh-my-posh/shell_theme.omp.json .config/tinycast/settings.json bin/rex-pane.sh; do
        [ -f "$HOME_SB/$f" ] || bad "missing $f ($profile)"
    done
    assert_mode "$HOME_SB/.config/git/config" 600
    assert_mode "$HOME_SB/bin/rex-pane.sh" 755

    if [ "$platform" = macos ]; then
        [ -f "$HOME_SB/.zprofile" ] || bad "missing .zprofile ($profile)"
    else
        [ ! -e "$HOME_SB/.zprofile" ] || bad ".zprofile should only deploy on macOS ($profile)"
    fi

    if command -v zsh >/dev/null 2>&1; then
        for shell_file in "$HOME_SB/.zshrc" "$HOME_SB/.aliases" "$HOME_SB/.zshenv"; do
            zsh -n "$shell_file" || bad "zsh -n $shell_file ($profile)"
        done
        [ ! -f "$HOME_SB/.zprofile" ] ||
            zsh -n "$HOME_SB/.zprofile" || bad "zsh -n .zprofile ($profile)"
    fi
    if command -v git >/dev/null 2>&1; then
        git config -f "$HOME_SB/.config/git/config" --list >/dev/null 2>&1 ||
            bad "git config renders/parses ($profile)"
    fi

    case "$profile:$platform" in
        base:macos|personal:macos|dev:macos|dev:linux)
            [ -f "$HOME_SB/.config/opencode/opencode.jsonc" ] || bad "missing opencode config ($profile)"
            [ -f "$HOME_SB/.config/opencode/cli.json" ] || bad "missing opencode cli.json ($profile)"
            assert_mode "$HOME_SB/.config/opencode/cli.json" 600
            if [ -n "$PY" ] && [ -f "$HOME_SB/.config/opencode/opencode.jsonc" ]; then
                check_jsonc "$HOME_SB/.config/opencode/opencode.jsonc" "$profile" ||
                    bad "opencode.jsonc invalid JSONC ($profile)"
            fi
            ;;
        base:linux|personal:linux)
            [ ! -e "$HOME_SB/.config/opencode/opencode.jsonc" ] || bad "opencode config should be absent on $profile:$platform"
            ;;
    esac

    case "$profile:$platform" in
        base:macos)
            [ ! -e "$HOME_SB/.ssh/authorized_keys" ] || bad "personal file deployed in base profile"
            [ ! -e "$HOME_SB/.config/tmux/tmux.conf" ] || bad "personal tmux config deployed in base profile"
            ;;
        base:linux)
            [ -f "$HOME_SB/.hushlogin" ] || bad "missing .hushlogin on Linux"
            [ ! -s "$HOME_SB/.hushlogin" ] || bad ".hushlogin not empty"
            grep -q 'export LANG=C.UTF-8' "$HOME_SB/.zshenv" || bad "Linux locale in .zshenv"
            ;;
        personal:macos)
            [ -f "$HOME_SB/.ssh/config" ] || bad "missing personal .ssh/config"
            assert_mode "$HOME_SB/.ssh/config" 600
            [ -f "$HOME_SB/.ssh/authorized_keys" ] || bad "missing personal authorized_keys"
            assert_mode "$HOME_SB/.ssh/authorized_keys" 600
            for f in .config/tmux/tmux.conf .config/ghostty/config .config/karabiner/karabiner.json raycast-commands/dismiss-notifications.applescript; do
                [ -f "$HOME_SB/$f" ] || bad "missing personal macOS file $f"
            done
            assert_mode "$HOME_SB/.config/karabiner/karabiner.json" 600
            assert_mode "$HOME_SB/raycast-commands/dismiss-notifications.applescript" 755
            ;;
        personal:linux)
            [ -f "$HOME_SB/.ssh/authorized_keys" ] || bad "missing personal authorized_keys (linux)"
            [ -f "$HOME_SB/.config/tmux/tmux.conf" ] || bad "missing personal tmux config (linux)"
            [ ! -e "$HOME_SB/.config/ghostty/config" ] || bad "macOS GUI file deployed on Linux personal"
            grep -q 'export LANG=C.UTF-8' "$HOME_SB/.zshenv" || bad "Linux locale in .zshenv (personal)"
            ;;
        dev:macos|dev:linux)
            grep -q 'export HISTSIZE=200000' "$HOME_SB/.zshrc" || bad "dev .zshrc history branch"
            grep -q 'oh-my-posh init' "$HOME_SB/.zshrc" && bad "dev .zshrc kept oh-my-posh init"
            [ ! -e "$HOME_SB/.ssh/authorized_keys" ] || bad "personal file deployed in dev profile"
            ;;
    esac

    if [ "$profile" = personal ]; then
        run_mise "$profile_env" bootstrap --only files --dry-run >"$sb/files-dry.log" 2>&1 ||
            bad "bootstrap --only files --dry-run (personal)"
    fi
    if [ "$profile" = base ] && [ "$platform" = macos ]; then
        run_mise "$profile_env" bootstrap --dry-run --only task >"$sb/task-dry.log" 2>&1 ||
            bad "bootstrap --only task --dry-run (base macOS)"
        grep -q 'macos-setup.sh' "$sb/task-dry.log" || bad "macos-setup.sh task missing"
        grep -q -- '--personal' "$sb/task-dry.log" && bad "base macOS task got --personal"
    fi
    if [ "$profile" = personal ] && [ "$platform" = macos ]; then
        run_mise "$profile_env" bootstrap --dry-run --only task >"$sb/task-dry.log" 2>&1 ||
            bad "bootstrap --only task --dry-run (personal macOS)"
        grep -q -- '--personal' "$sb/task-dry.log" || bad "personal macOS task missing --personal"
    fi

    ok "profile $profile ($platform)"
done

# Static TOML files should parse where a tomllib-capable Python is available.
if [ -n "$PY" ] && "$PY" -c 'import tomllib' >/dev/null 2>&1; then
    if ! "$PY" - "$repo/mise.toml" "$repo/mise.macos.toml" "$repo/mise.linux.toml" \
        "$repo/mise.personal.toml" "$repo/mise.dev.toml" "$repo/fnox.toml" "$repo/.miserc.toml" <<'PY'
import sys, tomllib
for path in sys.argv[1:]:
    with open(path, "rb") as fh:
        tomllib.load(fh)
PY
    then
        bad "TOML parse"
    fi
fi

if [ "$fail" -eq 0 ]; then
    echo "mise prototype smoke test passed"
else
    echo "mise prototype smoke test FAILED"
fi
exit "$fail"
