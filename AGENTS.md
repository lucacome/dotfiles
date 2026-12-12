# AGENTS.md

Guidance for coding agents working in this chezmoi repository
(`~/.local/share/chezmoi`, GitHub `lucacome/dotfiles`).

## Know the layout first

- `.chezmoiroot` contains `home`, so **`home/` is the source state**. Files at
  the repo root (`README.md`, `AGENTS.md`, `.editorconfig`,
  `.pre-source-bootstrap.sh`) are never applied to `$HOME`.
- Files under `home/` map to `$HOME` through chezmoi's naming rules:
  `dot_` → `.`, `private_` → 0600 (files) / 0700 (dirs),
  `executable_` → mode 0755,
  `empty_` → empty file, `.tmpl` → rendered as a Go template. Do not strip or
  invent these prefixes.
- Machine- and OS-specific behaviour lives in templates
  (`home/.chezmoi*.tmpl`, scripts) and in `home/.chezmoiignore.tmpl`. Check
  both before adding a file: an ignored path silently never deploys on that
  host.
- `[data]` available to templates is defined in `home/.chezmoi.toml.tmpl`:
  `docker`, `ephemeral`, `headless`, `personal`, `osid`,
  `ephemeralLinux`, `debianFamily`, `brewPrefix`, `accessToken`. Prefer
  `.ephemeralLinux` / `.debianFamily` over hand-rolled OS checks; use
  `eq .chezmoi.os "darwin"` for plain OS checks. New fields require one
  `chezmoi init` re-run on existing machines (missing keys fail loudly).
  All personal Macs are Apple Silicon, so `brewPrefix` is the constant
  `/opt/homebrew` on darwin — don't add Intel (`/usr/local`) discovery,
  `brew --prefix` derivation, or `lookPath` fallbacks for it. Reviews
  keep proposing these; the fleet constraint settles it.

## Edit source state, never `$HOME`

Change files in `home/` and let chezmoi apply them. Editing the live
`~/.zshrc` or `~/.config/...` directly gets overwritten on the next apply and
loses the change.

Validate before committing:

```sh
./check.sh                   # listed scripts' syntax + conditional listed JSON/TOML (fast, no secrets; JSON needs python3, TOML also tomllib/tomli)
chezmoi diff >/dev/null 2>&1 # renders every template; exit 0 = renders (never print output: may include secret-backed values)
chezmoi apply --dry-run --verbose >/dev/null 2>&1
chezmoi execute-template '{{ .personal }}'   # evaluate a template expression
chezmoi doctor
```

After changing any template, render-test it (secret expansion is allowed to
run — these commands only verify rendering; never print their output):

```sh
chezmoi execute-template < home/path/to/file.tmpl >/dev/null 2>&1 # exit 0 = renders
chezmoi diff >/dev/null 2>&1                                   # full render path
```

Note: `.chezmoi.toml.tmpl` fails standalone (`promptStringOnce` only exists
during `chezmoi init`), and `chezmoi diff` does not evaluate it — it is not
diff's test. Test it via the init simulation (dummy prompt values only,
output discarded):

```sh
chezmoi execute-template --init --source "$PWD" \
  --promptString accessToken=dummy-for-render-test \
  --promptBool headless=false --promptBool ephemeral=false \
  < home/.chezmoi.toml.tmpl >/dev/null   # exit 0 = renders
```

`chezmoi apply` is safe to run locally but does modify the machine: install it
only when intended, and prefer `--dry-run` while iterating.

## Secrets rules (hard requirements)

**Never read, print, echo, log, or paste the BWS access token, any secret
value, or the machine data file.** This means no `cat`, `grep`, `sed`,
`head`, `diff`, `jq`, editor, or language-runtime read of:

- `~/.config/chezmoi/chezmoi.toml` (holds `[data].accessToken`)
- anything under `~/.config/chezmoi/` that may contain tokens or state
- the output of `chezmoi data`, `chezmoi execute-template '{{ .accessToken }}'`,
  `bws secret get/list`, `env`/`printenv`, or any command that expands a token

Bad: `cat ~/.config/chezmoi/chezmoi.toml`, `chezmoi data`,
`chezmoi execute-template '{{ .accessToken }}'`, `bws secret get <id>`.

Good: inspect `home/.chezmoi.toml.tmpl` (the template, not the rendered file)
and use the UUIDs already written in the templates. If a task genuinely
requires a secret value, stop and ask the human to run the command and share
only the non-secret outcome — never ask them to paste the secret either.

- Never commit secret values, tokens, private keys, or personal identifiers
  (email addresses, internal hostnames) that live in Bitwarden Secrets Manager.
- Templates fetch secrets by UUID with `bitwardenSecrets` / `bws`, e.g.
  `{{ (bitwardenSecrets "<uuid>" .accessToken).value | trim | quote }}`. Do not
  resolve the UUID to a value; the UUID alone is what the code needs.
- If a command fails because a token is missing or expired, report that and
  point the human at `chezmoi init` / the BWS token prompt. Do not go looking
  for the token yourself.
- Public material (e.g. the CA fingerprint in `step-bootstrap.sh.tmpl`) may be
  committed. The CA URL is not public and stays in Bitwarden.

## Scripts

`home/.chezmoiscripts/` runs in filename order; the leading number is the
ordering key.

- `run_once_*` runs once per machine (state in chezmoi's `scriptState`
  bucket). `run_onchange_*` re-runs when the script content changes.
- A templated `run_onchange_` script that must re-run when a *different* file
  changes needs that file's hash in a comment — see the `sha256sum` line in
  `run_onchange_after_mise.sh.tmpl`. Exception: scripts that `include` the
  file (e.g. `package-lists.toml` via `include | fromToml`) get the
  re-run for free, since the rendered script content changes.
- Reset a stuck one-shot script with
  `chezmoi state delete-bucket --bucket=scriptState && chezmoi apply`.
- Scripts must be idempotent and must degrade gracefully when a tool or the
  network is missing (follow the existing `exit 0` / `exit 1` retry pattern
  instead of failing the whole apply).

## Test and verify

- Shell script syntax: `bash -n <file>` / `sh -n <file>` (or `./check.sh`
  for the scripts it lists + listed JSON when python3 is present, listed TOML
  additionally needing tomllib/tomli; use each file's declared interpreter —
  `bash -n` for bash files).
- **After changing any template, test rendering before committing:**
  `chezmoi execute-template < file.tmpl >/dev/null 2>&1` checks one template
  renders; `chezmoi diff >/dev/null 2>&1` renders everything through the real path. The
  loud-failure cases to watch: unknown functions, `{{- /*` comment spacing
  (`-` immediately followed by `/` breaks the lexer), and string
  concatenation (Go templates have no `+` — use `printf`).
- `git config` changes: `chezmoi apply ~/.config/git/config` then
  `git config --global --get user.signingkey` to confirm the merge (a full
  `--list` would print the Bitwarden-backed `user.email`).
- The mise script emits zsh completions; re-run apply if completions look
  stale.
- There is no test suite beyond `./check.sh`. Treat `./check.sh` +
  template render tests + `chezmoi diff >/dev/null 2>&1` + `chezmoi apply --dry-run >/dev/null 2>&1` as the
  checks, and mention in the commit message what was verified on which OS.

## Style

- Follow `.editorconfig` (LF, UTF-8, final newline, no trailing whitespace,
  4 spaces; 2 for JSON/Markdown/YAML).
- Match the surrounding file: templates use `{{- ... -}}` whitespace control to
  keep rendered configs tidy.
- Comments explain *why* (a workaround, a hostname quirk, a security
  decision), not what the line does. Keep them; they carry machine-specific
  knowledge that is not obvious from the code.
- Keep changes small and task-scoped. Do not reformat unrelated files, and do
  not add tooling, linters, or CI that the repo does not already use.
  (`./check.sh` is the one local check this repo uses — keep it in sync when
  scripts are added.)
- Keep `README.md` in sync in the same change whenever packages, scripts,
  or templates it describes change (package profiles, install summaries,
  structure tree).

## Committing

- Default branch is `main`; history is linear-ish and commit messages are
  short imperative phrases (sometimes generated by chezmoi's auto-commit on
  macOS).
- **Work in a `wt` worktree, not the main checkout.** Before editing, create
  a worktree + branch with Worktrunk and work there, so `main` in the
  primary checkout never moves during a task:

  ```sh
  wt switch -c <branch-name>   # new branch in its own worktree
  ```

  Test from the worktree (`chezmoi --source "$PWD" diff >/dev/null`), commit there,
  then push the branch and open a PR:

  ```sh
  git push -u origin <branch-name>
  gh pr create --title "<short imperative title>" --fill
  ```

  Merge from the browser/GitHub. Do not commit agent work directly to
  `main` in the primary checkout. (Manual `chezmoi add`/`edit` in the main
  checkout can still auto-push to `main` via `autoCommit`/`autoPush` in
  `.chezmoi.toml.tmpl` — that's the human-only path; agents use `wt`.)
- Never `git push --force` to `main`, never rewrite published history, and
  never commit anything that `chezmoi diff` would reveal as a secret.
- If a change needs a machine reboot, logout, or a re-login (Dock, keyboard,
  SSH agent), say so in the PR/commit description rather than assuming it
  applied live.
