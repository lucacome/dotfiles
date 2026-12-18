# dotfiles

Personal dotfiles managed with [chezmoi](https://www.chezmoi.io/), targeting
macOS and Linux.

The repository root is not the chezmoi source state: `home/` is, via
`.chezmoiroot`. Top-level files (`README.md`, `AGENTS.md`, `GLOSSARY.md`,
`.editorconfig`, `.pre-source-bootstrap.sh`) are repo housekeeping and never
land in `$HOME`.

## Setup

```sh
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply lucacome
```

The first apply prompts once for the Bitwarden Secrets Manager access token and
stores it in `~/.config/chezmoi/chezmoi.toml` as `[data].accessToken`.

The pre-source hook (`.pre-source-bootstrap.sh`) installs Homebrew (if missing, macOS
only), mise, and the `bws` CLI before templates are rendered, because the
secret templates call `bws`. Remaining mise tools install at the end of the
same apply. On Linux it uses `sudo` for apt when not already root, and fails
if the mise GPG key download comes back empty.

oh-my-zsh itself is a shallow git clone into `~/.oh-my-zsh` by
`run_onchange_after_ohmyzsh.sh.tmpl` (clones once if missing, never touches
an existing clone — updates are manual, e.g. `omz update`) — only the
plugin archives are chezmoi externals.

Machines are classified in `.chezmoi.toml.tmpl`:

| Hostname | Result |
|---|---|
| `rpi`, `pve` | headless + personal |
| `studio`, `mbair` | personal |
| anything else, on a TTY | prompts for `headless` and `ephemeral` |
| codespaces, devcontainers, vagrant | ephemeral + headless + docker |
| anything else, no TTY | ephemeral + headless (guessed and saved — loud warning printed; re-run `chezmoi init` interactively if wrong) |

These flags feed `[data]` (`docker`, `ephemeral`, `headless`, `personal`,
`osid`, plus derived `ephemeralLinux`, `debianFamily`, and `brewPrefix`)
and drive both the templates and `.chezmoiignore.tmpl` — personal-only
files (`.ssh`, ghostty, tmux config, psql) and OS-specific trees are skipped per
machine. `headless` additionally skips GUI configs (ghostty, karabiner,
aerospace, stablebar, borders, rex, raycast commands); `docker` is true only
in the environments the template detects — Codespaces/remote containers
(`CODESPACES`/`REMOTE_CONTAINERS_IPC` set), `vagrant`/`vscode` usernames, or
Linux with `/.dockerenv` present. Unrecognized containers without
`/.dockerenv` leave `docker=false`. Machines initialized before the
derived fields existed must re-run `chezmoi init` once before applying
this revision; until then templates fail with a missing-key error. All
personal Macs are Apple Silicon, so `brewPrefix` is `/opt/homebrew` on
darwin by definition.

## Secrets

Anything that should not be public (git email, CA URL, SSH cert email) lives in
Bitwarden Secrets Manager. The access token is prompted once by
`promptStringOnce` and kept in `~/.config/chezmoi/chezmoi.toml`, machine-local
and never in the repo. `chezmoi data` prints it, so do not share that output.

Templates read a secret by its UUID:

```gotemplate
email = {{ (bitwardenSecrets "<secret-uuid>" .accessToken).value | trim | quote }}
```

or, for tools that want the value in their own environment:

```gotemplate
export GITHUB_TOKEN={{ output "bws" "run" "--" "printenv" "github_token" | trim | quote }}
```

List keys and IDs with:

```sh
BWS_ACCESS_TOKEN="$(chezmoi execute-template '{{ .accessToken }}')" \
  bws secret list -o table
```

The token is expanded inside the command, never printed. Do not `cat
~/.config/chezmoi/chezmoi.toml` and do not run `chezmoi data` in a shared
terminal — both expose the access token.

Nothing non-public goes into the repo itself: no secret values, no tokens, and
nothing secret in `[data]`.

## What gets installed

- **macOS**: `brew bundle` over `[darwin.brews]`/`[darwin.casks]` in
  `home/package-lists.toml` (script:
  `run_onchange_before_install-packages.sh.tmpl`), plus the App Store build
  of Bitwarden (Touch ID) via `mas`.
- **Linux** (Debian, Raspbian, Ubuntu): the apt list in `[linux.apt]` in the
  same `package-lists.toml`.
- **mise** (`~/.config/mise/config.toml.tmpl`, rendered from `[mise.shared]`
  + `[linux.mise.shared]`/`[linux.mise.personal]`/`[linux.mise.ephemeral]`
  in `package-lists.toml`): `bitwarden`, `bitwarden-secrets-manager`
  everywhere; every Linux machine also gets `atuin`, `eza`, `oh-my-posh`,
  `usage`, `worktrunk`, `zoxide`; Linux personal machines additionally get `age`,
  `neovim`; ephemeral Linux machines (dev containers; also unknown hosts
  initialized without a TTY) additionally get `node`, `opencode`, `rtk`.
- **oh-my-zsh** is cloned by `run_onchange_after_ohmyzsh.sh.tmpl`; the plugin
  archives (zsh-completions) are fetched as chezmoi externals from
  `.chezmoiexternal.toml.tmpl`, refreshed weekly. The plugin list lives
  inline in `dot_zshrc.tmpl`, with tool-dependent plugins gated by
  render-time `lookPath`.

## Contents

### Shell

| Tool | Purpose |
|---|---|
| [Zsh](https://www.zsh.org/) + [Oh My Zsh](https://ohmyz.sh/) | Shell, oh-my-zsh plugins listed in `.zshrc` |
| [oh-my-posh](https://ohmyposh.dev/) | Prompt theme (`shell_theme.omp.json`) |
| [Atuin](https://atuin.sh/) | Shell history with sync (`disable-up-arrow`) |
| [zoxide](https://github.com/ajeetdsouza/zoxide) | `cd` replacement (`ZOXIDE_CMD_OVERRIDE=cd`) |

`~/.zshenv` sets `PATH` and locale only, so non-interactive shells (ssh, cron,
scripts) get the same environment. `~/.zshrc` holds everything interactive:
oh-my-zsh plugins, history capped at 10k when atuin is present (atuin keeps the long term) and 200k otherwise, `autocd`/`autopushd`,
`Ctrl+Space` to accept an autosuggestion, fzf defaults, `cdg`, and on macOS the
`sshl` wrapper that renews the step-issued SSH certificate before connecting.
`~/.zprofile` loads Homebrew (`HOMEBREW_NO_ANALYTICS`, prefers Homebrew curl).

### Terminal and multiplexer

| Tool | Purpose |
|---|---|
| [Ghostty](https://ghostty.org/) | Terminal (macOS, personal machines only) |
| [tmux](https://github.com/tmux/tmux) | Multiplexer (installed on every macOS machine via shared brews; only its config is personal-only — Rex covers this role on macOS) |

### Git

`~/.config/git/config` is templated: SSH commit signing with the separate
`id_ed25519_github_signing` key (see below), delta as pager and diff filter, rebase-on-pull, `zdiff3`
conflicts, rerere, `gh` as credential helper on macOS, and `hk` commit
hooks. Note `git maintenance` is scoped to this repo.

`run_once_after_20-github-auth.sh.tmpl` creates `~/.ssh/id_ed25519_github`,
logs in with `gh`, and registers that key — it never touches the default
`~/.ssh/id_ed25519`. The matching `Host github.com` block lives in
`~/.ssh/config`. The final `ssh -T git@github.com` check exits non-zero on
failure so the one-shot script retries next apply (note: ssh exits 1 even
on successful GitHub auth, so the script greps captured output rather than
piping under `pipefail`).

Git commit signing uses a separate key: `user.signingkey` in
`~/.config/git/config` points to `~/.ssh/id_ed25519_github_signing.pub`.
Git signs with the matching private key, `~/.ssh/id_ed25519_github_signing`,
and uses the `.pub` file for verification (`ssh-keygen` generates both).
Neither is created by any script — copy both manually to each new personal
machine (TODO: fetch it from Bitwarden (bw) instead of BWS so it can be rendered by
template; not decided yet — don't re-flag as missing).

Re-run after rotating the key:

```sh
chezmoi state delete-bucket --bucket=scriptState && chezmoi apply
```

### macOS desktop

| Tool | Purpose |
|---|---|
| [AeroSpace](https://github.com/nikitabobko/AeroSpace) | Tiling window manager |
| [StableBar](https://github.com/Seb-GRAF/StableBar) | Menu bar widgets (`stablebar/config.json`) |
| [JankyBorders](https://github.com/FelixKratz/JankyBorders) | Focused window border |
| [Karabiner-Elements](https://karabiner-elements.pqrs.org/) | Keyboard remapping |
| [Raycast](https://www.raycast.com/) | Launcher; script commands in `raycast-commands/` |
| [Rex](https://rex.app/) | Terminal panes, routed via `bin/rex-pane.sh` |

`rex-pane.sh` sends the direction keys to Rex panes when Rex is frontmost and
falls through to AeroSpace otherwise. System defaults and the Dock are set by
`run_onchange_after_configure-defaults.sh` and
`run_onchange_after_configure-dock.sh.tmpl`. Note `configure-defaults.sh` enables
Remote Login (`systemsetup -setremotelogin on`) on every changed apply, with SSH
restricted to key/certificate login by an `sshd_config.d` drop-in (no password
or root login).

GNU tools: interactive shells get them via the oh-my-zsh `gnu-utils` plugin
(hashes `gxargs`→`xargs` etc. when the `g*` binaries exist — `findutils` is
in `[darwin.brews.shared]`). Git aliases run under `sh`, so the macOS git
config renders `gxargs` directly.

### Tool management

[mise](https://mise.jdx.dev/) manages tool versions not covered by the OS
package manager. `run_onchange_after_mise.sh.tmpl` re-runs only when the mise
config changes, regenerates zsh completions, and on ephemeral Linux
initializes RTK (`rtk init -g --opencode` creates `~/.claude/RTK.md` and the
OpenCode plugin) when either output is missing, and installs Context7's
`find-docs` skill (`npx skills add upstash/context7 --skill find-docs --global -y`) when
missing — ephemeral Linux containers use the `ctx7` CLI skill instead of the
Context7 MCP server (excluded in `opencode.jsonc.tmpl` on ephemeral Linux).

### Aliases

Aliases are templated per OS and available tools (`home/dot_aliases.tmpl`):

| Alias | Command |
|---|---|
| `update` | Full system update (brew/apt), mise, npm, gh extensions, then `chezmoi update` and global skills update (`npx -y -q skills update -g -y`) |
| `cat` | `bat` / `batcat` |
| `ls` / `la` / `ll` / `lrt` / `lart` | `eza` variants with git integration (a function, so `ls -t` etc. still work) |
| `fd` | `fdfind` |
| `sed` / `grep` / `tar` / `awk` / `units` | GNU variants when installed |

On the Proxmox host `pve` there are also `update-apps` and `update-lxcs`.

## Structure

```sh
home/                          # chezmoi source state (see .chezmoiroot)
├── .chezmoi.toml.tmpl         # config template: prompts, [data], git
├── .chezmoiexternal.toml.tmpl # plugin archives (zsh-completions, tpm)
├── package-lists.toml         # brew/apt/mise lists rendered by install scripts
├── .chezmoiignore.tmpl        # per-OS / per-profile exclusions
├── .chezmoiscripts/
│   ├── run_onchange_after_mise.sh.tmpl
│   ├── run_onchange_after_ohmyzsh.sh.tmpl  # clone oh-my-zsh if missing
│   ├── darwin/                # brew bundle, defaults, dock, github auth, step CA
│   └── linux/                 # apt packages, chsh
├── bin/                       # rex-pane.sh
├── raycast-commands/          # Raycast script commands
├── dot_aliases.tmpl           # shell aliases (OS-aware)
├── dot_zprofile.tmpl          # Homebrew env
├── dot_zshenv.tmpl            # PATH and locale for every shell
├── dot_zshrc.tmpl             # zsh + oh-my-zsh config
├── empty_dot_hushlogin        # no "last login" banner
├── private_dot_ssh/           # config.tmpl, authorized_keys, socket dir
└── dot_config/
    ├── aerospace/             # tiling WM
    ├── atuin/                 # shell history
    ├── borders/               # window borders
    ├── ghostty/               # terminal
    ├── git/                   # git config (templated)
    ├── mise/                  # tool versions
    ├── oh-my-posh/            # prompt theme
    ├── opencode/              # opencode config
    ├── private_karabiner/     # keyboard config
    ├── stablebar/             # menu bar
    └── tmux/                  # tmux.conf (tpm plugins)
```

Local checks before committing: `./check.sh` (syntax-checks the scripts it
lists; validates the listed JSON when python3 is present, and the listed TOML
additionally needs tomllib/tomli — otherwise warns/skips; runs the
`update-all` alias behavior test in `tests/update-all.sh` when git, wt, jq,
chezmoi and a GNU xargs (`gxargs` on macOS) are present and the gitconfig
template renders with local chezmoi data — otherwise reports it skipped; a
pass covers only those listed files).
Template rendering is verified with `chezmoi diff >/dev/null 2>&1` after any
`.tmpl` change (see AGENTS.md).

See [AGENTS.md](AGENTS.md) for the editing workflow, chezmoi naming rules, and
what to check before committing.
