#!/bin/sh
# Local checks for the mise dotfiles setup: syntax-check scripts, validate
# static JSON/TOML when python3 (+ tomllib/tomli) is available, and run the two
# isolated behavior tests (skip with exit 77 when their tools are absent).
# Run before committing.
set -eu

cd "$(dirname "$0")"

fail=0
check() {
    desc="$1"; shift
    if "$@" >/dev/null 2>&1; then
        echo "ok   $desc"
    else
        echo "FAIL $desc"
        fail=1
    fi
}

# sh -n for POSIX scripts; bash -n for files declaring bash (dash on Linux
# rejects bash arrays, so sh -n fails CI on valid bash).
for f in dotfiles/bin/rex-pane.sh tests/mise-smoke.sh; do
    if [ -f "$f" ]; then
        check "sh -n $f" sh -n "$f"
    else
        echo "FAIL missing $f"
        fail=1
    fi
done

for f in dotfiles/.config/borders/bordersrc scripts/*.sh; do
    if [ -f "$f" ]; then
        check "bash -n $f" bash -n "$f"
    else
        echo "FAIL missing $f"
        fail=1
    fi
done

# Prefer a real python3 binary over PATH: python3 may be a mise shim, and a
# shim reading this project's mise.toml fails while the checkout is untrusted.
PY=
for cand in /opt/homebrew/bin/python3 /usr/bin/python3 python3; do
    case "$cand" in
        */*) [ -x "$cand" ] || continue ;;
    esac
    if "$cand" -c 'import sys' >/dev/null 2>&1; then
        PY=$cand
        break
    fi
done

if [ -n "$PY" ]; then
    for f in dotfiles/.config/stablebar/config.json \
        dotfiles/.config/karabiner/karabiner.json \
        dotfiles/.config/oh-my-posh/shell_theme.omp.json \
        dotfiles/.config/tinycast/settings.json \
        dotfiles/.config/opencode/cli.json; do
        if [ -f "$f" ]; then
            check "json $f" "$PY" -m json.tool "$f"
        else
            echo "FAIL missing $f"
            fail=1
        fi
    done
    # tomllib is 3.11+; fall back to tomli, else skip with a warning
    # rather than failing valid TOML on older Pythons.
    if "$PY" -c 'import tomllib' >/dev/null 2>&1 || "$PY" -c 'import tomli' >/dev/null 2>&1; then
        for f in mise.toml mise.macos.toml mise.linux.toml \
            mise.personal.toml mise.dev.toml fnox.toml .miserc.toml; do
            check "toml $f" "$PY" -c "import sys
try: import tomllib
except ModuleNotFoundError: import tomli as tomllib
tomllib.load(open(sys.argv[1],'rb'))" "$f"
        done
    else
        echo "warn TOML checks skipped: no tomllib/tomli (need Python 3.11+ or tomli)"
    fi
else
    echo "warn JSON/TOML checks skipped: python3 not found"
fi

# Behavior tests exit 77 when a prerequisite is missing (skip, not fail);
# keep their output on failure instead of hiding it behind check().
run_behavior_test() {
    name="$1"; script="$2"
    if [ ! -f "$script" ]; then
        echo "FAIL missing $script"
        fail=1
        return
    fi
    out=$(bash "$script" 2>&1) && rc=0 || rc=$?
    if [ "$rc" -eq 0 ]; then
        echo "ok   $name"
    elif [ "$rc" -eq 77 ]; then
        echo "skip $name: $out"
    else
        echo "FAIL $name"
        printf '%s\n' "$out"
        fail=1
    fi
}

run_behavior_test "update-all alias behavior" tests/update-all.sh
run_behavior_test "mise prototype smoke" tests/mise-smoke.sh

echo
if [ "$fail" -eq 0 ]; then
    echo "all listed checks passed"
else
    echo "some checks FAILED"
fi
exit "$fail"
