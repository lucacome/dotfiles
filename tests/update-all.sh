#!/usr/bin/env bash
# Behavior test for the rendered `update-all` git alias. Builds a throwaway
# repo with merged, squash-merged, unmerged, dirty and checked-out worktrees,
# then asserts what survives. Renders dotfiles/.config/git/config.tera through
# mise dot apply in its own throwaway HOME/MISE sandbox. Exits 77 (skip) when
# git/wt/jq/mise/GNU xargs are unavailable or the template does not render.
# Fixture repos disable commit signing locally: global commit.gpgsign may name
# a missing key.
set -u

skip() {
    echo "SKIP: $*"; exit 77
}

for tool in git wt jq mise; do
    command -v "$tool" >/dev/null 2>&1 || skip "no $tool"
done
if [ "$(uname -s)" = "Darwin" ]; then
    command -v gxargs >/dev/null 2>&1 || skip "no gxargs"
elif ! printf '' | xargs -r true >/dev/null 2>&1; then
    skip "xargs without -r"
fi

repo_root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/update-all-test.XXXXXX") || exit 1
trap 'case "$tmp" in */update-all-test.*) rm -rf "$tmp" ;; esac' EXIT

sandbox="$tmp/mise-home"
render() {
    env \
        HOME="$sandbox/home" \
        XDG_CONFIG_HOME="$sandbox/config" \
        XDG_DATA_HOME="$sandbox/data" \
        XDG_STATE_HOME="$sandbox/state" \
        XDG_CACHE_HOME="$sandbox/cache" \
        MISE_CONFIG_DIR="$sandbox/config/mise" \
        MISE_DATA_DIR="$sandbox/data/mise" \
        MISE_STATE_DIR="$sandbox/state/mise" \
        MISE_CACHE_DIR="$sandbox/cache/mise" \
        MISE_TMP_DIR="$sandbox/tmp" \
        MISE_CEILING_PATHS="$(dirname "$repo_root")" \
        MISE_YES=1 \
        MISE_ENV="" \
        GIT_EMAIL="dummy@example.invalid" \
        SSH_CERT_EMAIL="dummy-cert@example.invalid" \
        mise "$@"
}
mkdir -p "$sandbox/home"
if ! (
    cd "$repo_root" &&
        render trust mise.toml >/dev/null 2>&1 &&
        render dot apply -y >/dev/null 2>&1
); then
    skip "gitconfig template did not render"
fi
rendered="$sandbox/home/.config/git/config"
alias=$(git config --file "$rendered" --get alias.update-all) || skip "no update-all alias rendered"

fail=0
chk() { if eval "$2"; then echo "PASS: $1"; else
    echo "FAIL: $1"
    fail=1
fi; }
gone() { ! git -C "$tmp/main-wt" rev-parse -q --verify "refs/heads/$1" >/dev/null 2>&1; }
kept() { git -C "$tmp/main-wt" rev-parse -q --verify "refs/heads/$1" >/dev/null 2>&1; }
run_alias() { git -C "$tmp/main-wt" -c alias.update-all="$alias" update-all; }

git init -q --bare "$tmp/remote.git" || exit 1
git clone -q "$tmp/remote.git" "$tmp/main-wt" 2>/dev/null || exit 1
cd "$tmp/main-wt" || exit 1
git config user.email t@t
git config user.name t
git config commit.gpgsign false
git checkout -qb main
echo base >f.txt
git add .
git commit -qm base
git push -q -u origin main || exit 1

# Fast-forward-merged branch + worktree, remote branch deleted (PR merged).
git checkout -qb merged-ff
echo ff >ff.txt
git add .
git commit -qm ff
git push -q -u origin merged-ff && git checkout -q main && git merge -q --ff-only merged-ff || exit 1
git push -q origin main && git push -q origin --delete merged-ff || exit 1
git worktree add -q "$tmp/wt-merged-ff" merged-ff || exit 1

# Squash-merged branch + worktree; main then advances on another file.
git checkout -qb squash-br
echo sq >sq.txt
git add .
git commit -qm sq
git push -q -u origin squash-br && git checkout -q main && git merge -q --squash squash-br || exit 1
git commit -qm "squash merge squash-br"
echo later >later.txt
git add .
git commit -qm later
git push -q origin main && git push -q origin --delete squash-br || exit 1
git worktree add -q "$tmp/wt-squash" squash-br || exit 1

# Unmerged branch, remote deleted (closed PR): must be kept.
git checkout -qb unmerged
echo un >un.txt
git add .
git commit -qm unmerged-work
git push -q -u origin unmerged && git push -q origin --delete unmerged && git checkout -q main || exit 1
git worktree add -q "$tmp/wt-unmerged" unmerged || exit 1

# Integrated branch with no worktree.
git checkout -qb integrated-only
echo io >io.txt
git add .
git commit -qm io
git checkout -q main && git merge -q --ff-only integrated-only && git push -q origin main || exit 1

# Dirty worktree sitting on main's commit: must be kept.
git worktree add -q -b dirty-wt "$tmp/wt-dirty" main || exit 1
echo dirty >>"$tmp/wt-dirty/f.txt"

# origin/main advances via a second clone, to test fast-forward of current.
git clone -q "$tmp/remote.git" "$tmp/other" 2>/dev/null || exit 1
git -C "$tmp/other" config user.email t@t
git -C "$tmp/other" config user.name t
git -C "$tmp/other" config commit.gpgsign false
git -C "$tmp/other" checkout -q main
echo adv >"$tmp/other/adv.txt"
git -C "$tmp/other" add .
git -C "$tmp/other" commit -qm advance
git -C "$tmp/other" push -q origin main || exit 1
cd "$tmp/main-wt" || exit 1
pre=$(git rev-parse main)

run_alias >"$tmp/run.log" 2>&1
rc=$?
chk "alias exits 0" "[ $rc -eq 0 ]"
chk "merged worktree removed" "[ ! -e '$tmp/wt-merged-ff' ]"
chk "merged branch deleted" "gone merged-ff"
chk "squash worktree removed" "[ ! -e '$tmp/wt-squash' ]"
chk "squash branch deleted" "gone squash-br"
chk "worktree-less integrated branch deleted" "gone integrated-only"
chk "unmerged branch kept" "kept unmerged"
chk "unmerged worktree kept" "[ -f '$tmp/wt-unmerged/un.txt' ]"
chk "dirty worktree kept" "[ -f '$tmp/wt-dirty/f.txt' ]"
chk "dirty branch kept" "kept dirty-wt"
chk "current branch fast-forwarded" "[ \"\$(git rev-parse main)\" != '$pre' ] && [ -f adv.txt ]"

# Failing wt must warn and skip cleanup, not exit 0 silently.
mkdir -p "$tmp/shim-fail"
printf '#!/bin/sh\nexit 1\n' >"$tmp/shim-fail/wt"
chmod +x "$tmp/shim-fail/wt"
git checkout -qb merged2
echo m2 >m2.txt
git add .
git commit -qm m2
git push -q -u origin merged2 && git checkout -q main && git merge -q --ff-only merged2 || exit 1
git push -q origin main && git push -q origin --delete merged2 || exit 1
git worktree add -q "$tmp/wt-merged2" merged2 || exit 1
PATH="$tmp/shim-fail:$PATH" run_alias >"$tmp/run-fail.log" 2>&1
rc=$?
chk "failing wt still exits 0" "[ $rc -eq 0 ]"
chk "failing wt warns" "grep -q 'wt list/jq failed; skipping cleanup' '$tmp/run-fail.log'"
chk "failing wt keeps branch" "kept merged2"
chk "failing wt keeps worktree" "[ -f '$tmp/wt-merged2/m2.txt' ]"

# Fallback (no wt in PATH): merged gone branches safe-deleted with -d,
# unmerged gone branches kept, dotted names not confused with similar ones.
git checkout -qb gone-merged
echo gm >gm.txt
git add .
git commit -qm gm
git push -q -u origin gone-merged && git push -q origin --delete gone-merged && git checkout -q main || exit 1
git merge -q --ff-only gone-merged || exit 1
git checkout -qb gone-unmerged
echo gu >gu.txt
git add .
git commit -qm gu
git push -q -u origin gone-unmerged && git push -q origin --delete gone-unmerged && git checkout -q main || exit 1
git checkout -qb goneXwt
echo gx >gx.txt
git add .
git commit -qm gx
git push -q -u origin goneXwt && git push -q origin --delete goneXwt && git checkout -q main || exit 1
git worktree add -q "$tmp/wt-gx" goneXwt || exit 1
git checkout -qb gone.wt
echo gw >gw.txt
git add .
git commit -qm gw
git push -q -u origin gone.wt && git push -q origin --delete gone.wt && git checkout -q main || exit 1
git merge -q --ff-only gone.wt || exit 1

mkdir -p "$tmp/shim"
ln -s "$(command -v git)" "$tmp/shim/git" || exit 1
if [ "$(uname -s)" = "Darwin" ]; then ln -s "$(command -v gxargs)" "$tmp/shim/gxargs" || exit 1; fi
PATH="$tmp/shim:/usr/bin:/bin" run_alias >"$tmp/run-fallback.log" 2>&1
rc=$?
chk "fallback exits 0" "[ $rc -eq 0 ]"
chk "fallback deletes merged gone branch" "gone gone-merged"
chk "fallback deletes dotted merged branch" "gone gone.wt"
chk "fallback keeps unmerged gone branch" "kept gone-unmerged"
chk "fallback keeps checked-out branch" "kept goneXwt"

echo "OVERALL: $([ $fail -eq 0 ] && echo PASS || echo FAIL)"
exit $fail
