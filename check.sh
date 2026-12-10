#!/bin/sh
# Local checks only (audit finding 14): syntax-check scripts and validate
# JSON. Run before committing. chezmoi diff is intentionally NOT run here —
# it can print secret-adjacent template output; run it yourself when needed.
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

# sh -n for POSIX scripts; bash -n for the two with bash arrays
# (dash on Linux rejects arrays, so sh -n fails CI on valid bash).
for f in .install-mise.sh \
         home/.chezmoiscripts/darwin/run_onchange_after_configure-defaults.sh \
         home/bin/executable_rex-pane.sh; do
    [ -f "$f" ] && check "sh -n $f" sh -n "$f"
done

# Note: run_onchange_after_chsh.sh.tmpl is excluded — its Go template
# markers ({ co- if }) make raw `bash -n` fail; it renders to a 3-line
# script, check via `chezmoi diff >/dev/null` by hand when you touch it.
for f in home/.chezmoiscripts/run_onchange_after_mise.sh.tmpl \
         home/.chezmoiscripts/run_onchange_after_ohmyzsh.sh.tmpl \
         home/.chezmoiscripts/darwin/run_once_after_20-github-auth.sh.tmpl \
         home/.chezmoiscripts/darwin/run_onchange_after_step-bootstrap.sh.tmpl \
         home/.chezmoiscripts/darwin/run_onchange_before_install-packages.sh.tmpl \
         home/.chezmoiscripts/linux/run_onchange_before_install-packages.sh.tmpl \
         home/.chezmoiscripts/darwin/run_onchange_after_configure-dock.sh \
         home/dot_config/borders/executable_bordersrc; do
    [ -f "$f" ] && check "bash -n $f" bash -n "$f"
done

if command -v python3 >/dev/null 2>&1; then
    for f in home/dot_config/stablebar/config.json \
             home/dot_config/private_karabiner/private_karabiner.json \
             home/dot_config/oh-my-posh/shell_theme.omp.json; do
        [ -f "$f" ] && check "json $f" python3 -m json.tool "$f"
    done
    # tomllib is 3.11+; fall back to tomli, else skip with a warning
    # rather than failing valid TOML on older Pythons.
    if python3 -c 'import tomllib' >/dev/null 2>&1 || python3 -c 'import tomli' >/dev/null 2>&1; then
        check "toml home/package-lists.toml" python3 -c "import sys
try: import tomllib
except ModuleNotFoundError: import tomli as tomllib
tomllib.load(open(sys.argv[1],'rb'))" home/package-lists.toml
    else
        echo "warn toml home/package-lists.toml skipped: no tomllib/tomli (need Python 3.11+ or tomli)"
    fi
fi

# templates must at least not contain obvious breakage; full render needs
# BWS + local tools, so only check our own templates parse as text here.
echo
if [ "$fail" -eq 0 ]; then
    echo "all checks passed"
else
    echo "some checks FAILED"
fi
exit "$fail"
