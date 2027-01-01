# AGENTS.md

Guidance for coding agents working in this dotfiles repository
(`lucacome/dotfiles`, branch `mise-prototype`). `main` still has the old
chezmoi source state.

## Know the layout first

- `mise.toml` — shared settings, `[secrets.fnox]`, `[tools]`,
  `[bootstrap.secrets]`, `[bootstrap.repos]`, shared `[dotfiles]`.
- `mise.macos.toml` — auto-loaded on macOS (`auto_env = true` in `.miserc.toml`):
  brew/cask/mas packages, sshd drop-in, macOS defaults, inline hooks
  (`post-defaults`, `final` step-ca), `[tasks.bootstrap]` (macOS setup).
- `mise.linux.toml` — auto-loaded on Linux: apt packages, Linux mise tools,
  inline `post-tools` completions hook.
- `mise.personal.toml` — loaded only with `MISE_ENV=personal` (personal Macs,
  rpi, pve): personal tools/packages/dotfiles, native Dock `apps`, and
  `[bootstrap.user] login_shell`. Personal Macs and Linux personal hosts both
  use it; macOS-only entries use `os = "macos"` variants/selectors.
- `mise.dev.toml` — loaded only with `MISE_ENV=dev` (dev containers/Codespaces):
  container tools + inline `post-tools` hook.
- `.miserc.toml` — only `auto_env = true`. Under `mise bootstrap --from` from
  outside a checkout, set `MISE_AUTO_ENV=true` (project `.miserc.toml` is not
  discovered from the cloned checkout).
- `fnox.toml` — BWS provider and logical secret names only. TODO placeholders:
  `project_id` and BWS key names in `value = "…"`.
- `dotfiles/` mirrors `$HOME` with real names; templates use `.tera` (Tera v2,
  not Go templates). `secret(name="…")` reads env vars mapped by
  `[bootstrap.secrets]` (`GIT_EMAIL`, `SSH_CERT_EMAIL`); fnox supplies them
  under `fnox exec`. Other helpers used here: `os()`, `mise_env`, `env.HOME`,
  and filters like `trim`, `b64_encode`, `json_encode`, `dirname`, and similar
  Tera filters (`config_root` is not available in dotfile templates). Avoid
  adding `exec()` probes/caches; this repo uses plain OS/profile conditionals
  and shell runtime checks instead.
- Permissions are on `[dotfiles]` entries (`permissions = "0600"`/`"0755"`),
  never in filenames. Personal private dirs are created 0700 by
  `[bootstrap.directories]` in `mise.personal.toml`.
- `scripts/macos-setup.sh` is the only bootstrap script: installs the browse CLI
  on every Mac and, with `--personal` (rendered from `mise_env` in the
  `[tasks.bootstrap]` run line), sets up the GitHub SSH key + `gh` login. It is
  guarded by an existing-binary check and a state stamp
  (`${XDG_STATE_HOME:-$HOME/.local/state}/mise-github-auth-ok`;
  `FORCE_GITHUB_AUTH=1` forces a rerun).
- All other setup is declarative or inline in config hooks:
  `mise.macos.toml` `post-defaults` (killall/activateSettings/Remote Login) and
  `final` (step-ca trust, stamp), `mise.linux.toml` `post-tools` (completions),
  `mise.dev.toml` `post-tools` (rtk + find-docs skill). Hooks run on every
  bootstrap, so keep inline commands idempotent/guarded.
- `check.sh` is the one local check. `tests/mise-smoke.sh` is the isolated
  sandbox test (throwaway HOME/XDG/MISE dirs, dummy secrets; never real HOME).
  `tests/update-all.sh` renders git config via mise in its own throwaway HOME.
  `check.sh` prefers a real `python3` binary over PATH (PATH `python3` may be a
  mise shim that fails while the checkout is untrusted).
- `README.md` is the user-facing guide; keep it in sync when packages, scripts,
  profiles, or templates change.

## Edit source state, never `$HOME`

`$HOME` files are deployed from `dotfiles/`; editing live copies is overwritten
on the next `mise dot apply`. Edit `dotfiles/...` (or `mise dot edit <target>`).

- `mise dot edit <target>` opens the template source for `template` entries,
  the file itself for tracked/permissions entries, the declaring config for
  inline `content`; add `--apply` to apply after editing.
- `mise dot add` refuses `template` targets; don't bypass it with `--force`.
- Never commit machine-local files (`miserc.local.toml` etc.) into the repo.
- `AGENTS.md` at the repo root is repo-only guidance and is never deployed.
- The old chezmoi `home/` tree was removed on this branch; don't reintroduce
  `dot_`/`private_`/`executable_` naming or `home/` paths.
- No hand-written probe/cache logic in templates: use `os()`, `mise_env`, or a
  normal shell `command -v …` in the rendered file when runtime behavior is
  needed.

## Secrets rules

**Never read, print, echo, log, or paste the BWS access token, any secret
value, or machine-local fnox state.** Do not `cat`, `grep`, `sed`, `head`,
`diff`, `jq`, or open in an editor:

- `~/.config/fnox/config.toml`, `fnox.local.toml`
- output of `fnox exec`, `fnox get`, `fnox list`, `bws secret list/get`,
  `env`/`printenv`, or anything expanding a secret

Do not ask the user to paste a secret. If a secret is missing, name the env
var/fnox key and point to `fnox init --global` /
`fnox set --global BWS_ACCESS_TOKEN --provider age` (or exporting
`BWS_ACCESS_TOKEN`). For template render tests use dummy values
(`GIT_EMAIL=dummy@example.invalid`,
`SSH_CERT_EMAIL=dummy-cert@example.invalid`, `STEP_CA_URL=https://step-ca.invalid`).
The public CA fingerprint in `mise.macos.toml`'s final hook is safe to commit;
the CA URL comes from `$STEP_CA_URL` via `fnox exec`. Never commit secrets,
tokens, private keys, or identifiers from Bitwarden Secrets Manager.
`scripts/macos-setup.sh` creates `~/.ssh/id_ed25519_github` at bootstrap time.

## Machine profiles

- `MISE_ENV=personal` on personal Macs and rpi/pve; select once in
  `~/.config/mise/miserc.local.toml` (`env = ["personal"]`) or pass `-E personal`.
- `MISE_ENV=dev` in dev containers/Codespaces (`env = ["dev"]` or `-E dev`).
- Non-personal Macs use only base + `mise.macos.toml` (no profile).
- Dev containers never run `[bootstrap.user]` (it lives in `mise.personal.toml`).
- `mise.macos.toml` / `mise.linux.toml` rely on `.miserc.toml` `auto_env`; under
  `mise bootstrap --from` from outside the checkout set `MISE_AUTO_ENV=true`.

## Test and verify

```sh
./check.sh                    # syntax + JSON/TOML + update-all + mise smoke
./tests/mise-smoke.sh         # isolated base/personal/dev checks
mise trust                    # once per checkout before running mise commands
mise config explain           # check for unknown/ignored keys
mise -E personal tasks validate
fnox exec -- mise -E personal dot diff >/dev/null 2>&1   # renders templates without printing values
```

- `tests/mise-smoke.sh` covers base/personal/dev apply + convergence
  (`mise dot diff`), rendered zsh/git syntax, JSONC validity, modes, gating,
  dry-runs, macOS task dispatch (`--personal` only when personal), and TOML.
  Run `mise trust` once before using mise directly; `check.sh` itself prefers a
  real Python so it works untrusted.
- Template edits: test through `tests/mise-smoke.sh` or a throwaway sandbox
  (`mise dot diff`/`mise dot apply` with dummy secrets). Never print rendered
  files that could contain real secrets.
- JSON/TOML validation needs `python3` with `tomllib`/`tomli`; syntax checks
  cover `sh -n` / `bash -n` per file.
- macOS defaults/hook behavior is only dry-run tested (`bootstrap macos
  defaults apply --dry-run` reads current values without writing); avoid
  applying hooks/system files to the host while iterating.
- Linux branches (`mise.linux.toml`, `mise.dev.toml`, Tera linux branches) are
  translated but untested on a Linux host; if you touch them, say what was not
  run.

## Style

- Follow `.editorconfig` (LF, UTF-8, final newline, no trailing whitespace;
  4 spaces, 2 for JSON/Markdown/YAML).
- Keep config minimal: declarative `[bootstrap.*]`/`[dotfiles]` first; use
  inline hooks for one-off commands and a script only for real logic
  (interactive auth, retries). No new cache/probe machinery in templates.
- Tera whitespace control (`{%- … -%}`) matters; comments explain *why*
  (machine quirks, privacy/security decisions), not what the line does. Avoid
  Tera v1 helpers that warn (`concat` → spread `[...a, ...b]`).
- Keep changes small and task-scoped; no unrelated reformats, no new tooling/
  linters/CI beyond the existing `check.sh` / `.github/workflows/checks.yml`.
  Keep `README.md` in sync when packages/scripts/templates/profiles change.

## Committing

- Default branch is `main`; history is linear-ish with short imperative
  subjects (e.g. `mise global`, `worktree (#14)`).
- **Work in a `wt` worktree, not the main checkout.** Before editing, create a
  worktree + branch with Worktrunk (`wt switch -c <branch-name>`; add
  `--base=@` when continuing from the current branch) and do edits/tests there.
  Push the branch and open a PR; merge from GitHub. Do not commit agent work
  directly to `main`.
- Never `git push --force` to `main` or rewrite published history; never commit
  anything that could expose secrets (see Secrets rules).
