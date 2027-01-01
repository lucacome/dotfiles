# dotfiles

Personal dotfiles for macOS and Linux, managed with
[mise dotfiles](https://mise.jdx.dev/dotfiles.html) and
[fnox](https://fnox.jdx.dev/) (Bitwarden Secrets Manager). This branch replaces
the old chezmoi setup; the chezmoi source was removed.

Status: **prototype, tested in isolated macOS sandboxes only** (mise 2026.12.12).
Linux support is written for pve/rpi and Debian-based dev containers but has not
been applied on a Linux host yet. Use a scratch VM/container before running it
on a real machine.

## Layout

```text
mise.toml            shared settings, tools, secrets, repos, dotfiles
mise.macos.toml      macOS: brew/cask/mas packages, defaults, hooks, bootstrap task
mise.linux.toml      Linux: apt packages, mise tools, completions hook
mise.personal.toml   MISE_ENV=personal: personal Macs + rpi/pve (packages, dotfiles, user, Dock apps)
mise.dev.toml        MISE_ENV=dev: dev containers (node/opencode/rtk/worktrunk + init hook)
.miserc.toml         auto_env = true (loads mise.macos.toml/mise.linux.toml by OS)
fnox.toml            BWS provider + logical secret names (no values)
dotfiles/            $HOME mirror (.zshrc.tera, .config/..., ...)
scripts/macos-setup.sh   the only bootstrap script (browse install; personal GitHub auth)
tests/mise-smoke.sh  isolated sandbox test (throwaway HOME/XDG/MISE dirs)
check.sh             syntax + JSON/TOML + behavior tests
```

## Machines / profiles

| Machine | Config files |
|---|---|
| Non-personal Mac | `mise.toml` + `mise.macos.toml` |
| Personal Macs (studio, mbair) | base + macos + `mise.personal.toml` (`MISE_ENV=personal`) |
| Linux pve, rpi | base + linux + `mise.personal.toml` (`MISE_ENV=personal`) |
| Dev containers / Codespaces | base + linux + `mise.dev.toml` (`MISE_ENV=dev`) |

Select the profile once per machine in `~/.config/mise/miserc.local.toml`
(`env = ["personal"]` or `env = ["dev"]`), or per run with `-E personal` / `-E dev`.
`mise.macos.toml` / `mise.linux.toml` are auto-loaded through `auto_env = true`
in `.miserc.toml`. When running `mise bootstrap --from` from outside a checkout,
set `MISE_AUTO_ENV=true` (project `.miserc.toml` is not discovered from the
cloned checkout).

## Secrets (fnox)

`fnox.toml` holds the BWS provider and logical names, never values. Two
placeholders must be filled in first:

- `project_id` → your BWS project UUID (or delete it and export `BWS_PROJECT_ID`).
- the BWS secret key names in `value = "…"` (`git-email`, `ssh-cert-email`,
  `step-ca-url`).

Per-machine setup (age/keychain provider config is documented by fnox):

```sh
fnox init --global
fnox set --global BWS_ACCESS_TOKEN --provider age
```

`env = "exec"` and `redact_exec = true` keep secrets out of interactive shells
and redact piped command output. In CI, export `BWS_ACCESS_TOKEN` instead.

Templates read secrets through `secret(name="…")`, which maps env vars declared
in `[bootstrap.secrets]` (`GIT_EMAIL`, `SSH_CERT_EMAIL`). `fnox exec -- mise
bootstrap --yes` injects those plus `STEP_CA_URL` (used by the macOS final hook).
Without fnox, `mise bootstrap --prompt-secrets --yes` prompts for the two
template secrets (you still need `STEP_CA_URL` in the environment).

## Usage

Install mise first on a clean machine (for example `curl https://mise.run | sh`,
then add `~/.local/bin` to `PATH`). From a checkout:

```sh
git clone https://github.com/lucacome/dotfiles.git ~/src/dotfiles
cd ~/src/dotfiles
mise trust
mise bootstrap --only tools
mise x fnox -- fnox init --global
mise x fnox -- fnox set --global BWS_ACCESS_TOKEN --provider age
mise x fnox -- fnox exec -- mise bootstrap --yes
```

`mise x fnox --` is needed on a fresh machine until the dotfiles (which put mise
shims on `PATH`) are applied; afterwards plain `fnox` works.

Day-to-day dotfiles commands need the secret env from fnox:

```sh
fnox exec -- mise dot diff
fnox exec -- mise dot apply
fnox exec -- mise dot status
mise dot edit ~/.zshrc          # opens the source template; add --apply to render (needs fnox exec)
```

Live edits:

- `template` targets (`*.tera`): edit the source (`mise dot edit <target>` opens
  it). Hand edits to the rendered file are detected and warned about before
  overwrite; `mise dot add` refuses templates.
- `copy` targets: edit live, save back with `mise dot add <target>` (or
  `mise dot add --changed`).
- `mise.toml` `[dotfiles]` controls which files deploy; `variants` and the
  profile files control OS/profile gating.

## What bootstrap manages

- **Packages**: brew/cask/mas in `mise.macos.toml` (plus personal brew/casks in
  `mise.personal.toml`); Debian/Ubuntu apt in `mise.linux.toml`. mise installs
  Homebrew formulae/casks itself, so Homebrew does not need to be installed first.
- **Tools**: `bitwarden`, `bitwarden-secrets-manager` (`bws-v` prefix), `fnox`;
  Linux `atuin`, `eza`, `oh-my-posh`, `usage`, `zoxide`; personal Linux `age`,
  `neovim`; dev containers `node`, `opencode`, `rtk`, `worktrunk`.
- **Global mise config** (`~/.config/mise/config.toml`): mirrors the
  OS/profile tool selections and settings so installed tools stay active
  outside the dotfiles checkout.
- **Repos**: oh-my-zsh, zsh-completions, zsh-autosuggestions,
  zsh-syntax-highlighting, tpm via `[bootstrap.repos]` (cloned if missing;
  legacy non-Git dirs from the old archive setup are moved aside by the
  `pre-repos` hook).
- **macOS settings** (`mise.macos.toml`): declarative Dock/Finder/keyboard/global
  defaults, Spotlight hotkey via `[[bootstrap.settings.macos.defaults_entries]]`,
  and the `/etc/ssh/sshd_config.d` drop-in. `post-defaults` is an inline hook
  (`killall`, `activateSettings`, `sudo systemsetup -setremotelogin on`);
  `final` is an inline hook for `step ca bootstrap` using `$STEP_CA_URL` with a
  state stamp.
- **Personal extras** (`mise.personal.toml`): personal brew/casks and dotfiles
  (macOS GUI apps on macOS only), native Dock app list via
  `[bootstrap.settings.macos.dock] apps`, and `[bootstrap.user]`.
- **Dev containers** (`mise.dev.toml`): extra mise tools and an inline
  `post-tools` hook for `rtk init` + the Context7 find-docs skill.
- **Linux hook** (`mise.linux.toml`): inline `post-tools` hook generating zsh
  completions for `usage`/`atuin`.
- **`scripts/macos-setup.sh`**: the single bootstrap task on macOS — installs the
  browse CLI on every Mac and, with `--personal`, sets up the GitHub SSH key and
  `gh` login (stamp guard; `FORCE_GITHUB_AUTH=1` forces a rerun).

## Testing

```sh
./tests/mise-smoke.sh   # or: /bin/sh tests/mise-smoke.sh
./check.sh              # syntax, JSON/TOML, update-all alias test, mise smoke
```

`tests/mise-smoke.sh` applies base/personal/dev profiles into throwaway
HOME/XDG/MISE dirs with dummy secrets, then checks convergence (`mise dot diff`),
rendered zsh/git syntax, JSONC validity, file modes, profile/OS gating,
`bootstrap --only dotfiles --dry-run`, `bootstrap --only files --dry-run`,
task dispatch, `tasks validate`, and TOML parsing where Python `tomllib` is
available. `check.sh` also runs `tests/update-all.sh` (renders the git config via
mise in its own sandbox; skips when mise/wt/jq/GNU xargs are absent).

`mise trust` is needed before running mise commands in the checkout; `check.sh`
prefers a real `python3` binary so it works before trust is set.

## Known differences / TODO

- **Hooks run every bootstrap.** Inline `post-defaults` restarts Finder/Dock and
  runs `sudo systemsetup` on every bootstrap; the `step-ca` final hook is
  fingerprint-stamped (delete `${XDG_STATE_HOME:-$HOME/.local/state}/step-ca-bootstrap-ok`
  to rerun). macOS named defaults keys use mise's bool/int types, so the first
  run rewrites some original ints/reals.
- **Dock apps** are a fixed ordered list in `mise.personal.toml`; every listed
  app must exist on the personal Mac before mise applies a changed layout.
- **`mas:1352778147`** fails rather than warning if the App Store isn't signed
  in; skip packages or sign in first.
- **Tap-qualified Homebrew entries** (`brew:felixkratz/formulae/borders`,
  `brew-cask:nikitabobko/tap/aerospace`) may need an apply rather than
  `--dry-run` on a machine without Ruby 3; mise installs Ruby when applying
  packages. `pkg-config` was replaced by canonical `pkgconf`.
- **Linux is untested in practice:** `mise.linux.toml` and the Linux/dev
  branches of templates are translated from the old setup and only covered by
  `check.sh`/smoke on macOS so far.
- **Secrets are placeholders:** fill in `fnox.toml` before applying on a real
  machine; BWS token/age setup is manual per machine and mise secrets/fnox needs
  `experimental = true` (already set).
