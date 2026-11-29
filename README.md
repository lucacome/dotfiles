# dotfiles

Personal dotfiles managed with [chezmoi](https://www.chezmoi.io/), targeting macOS and Linux.

## Setup

```sh
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply lucacome
```

The first apply prompts once for the Bitwarden Secrets Manager access token and
stores it in `~/.config/chezmoi/chezmoi.toml` as `[data].accessToken`.

On a machine that has never applied this repo, run it twice: the first run
installs mise tools, the second one fills in everything that depends on them.

## Secrets

Anything that should not be public (git email, CA URL) lives in Bitwarden
Secrets Manager. The access token is prompted once by `promptStringOnce` and
kept in `~/.config/chezmoi/chezmoi.toml`, machine-local and never in the repo.
`chezmoi data` prints it, so do not share that output.

Templates read a secret by its UUID:

```gotemplate
email = {{ (bitwardenSecrets "<secret-uuid>" .accessToken).value | trim | quote }}
```

List keys and IDs with:

```sh
BWS_ACCESS_TOKEN="$(chezmoi execute-template '{{ .accessToken }}')" \
  bws secret list -o json | jq -r '.[] | "\(.key)\t\(.id)"'
```

Nothing non-public goes into the repo itself: no secret values, no tokens.
`ca_url` is a secret only because it embeds a private hostname.

Templates fetch a secret by key at apply time:

```gotemplate
email = {{ output "bws" "run" "--" "printenv" "gmail" | trim | quote }}
export GITHUB_TOKEN={{ output "bws" "run" "--" "printenv" "github_token" | trim | quote }}
```

Keys are listed with `bws secret list -o table`. Nothing non-public goes into
`.chezmoi.toml.tmpl` or `[data]`: `chezmoi data` prints it.

## Contents

### Shell

| Tool | Purpose |
|---|---|
| [Zsh](https://www.zsh.org/) + [Oh My Zsh](https://ohmyz.sh/) | Shell with plugins configured via template |
| [oh-my-posh](https://ohmyposh.dev/) | Prompt theme (`shell_theme.omp.json`) |
| [Atuin](https://atuin.sh/) | Shell history with sync |

Useful options enabled: `autocd`, `autopushd`, `share_history`, large history (10M entries), and `Ctrl+Space` to accept autosuggestions.

### macOS Desktop

| Tool | Purpose |
|---|---|
| [AeroSpace](https://github.com/nikitabobko/AeroSpace) | Tiling window manager |
| [Sketchybar](https://felixkratz.github.io/SketchyBar/) | Custom menu bar |
| [JankyBorders](https://github.com/FelixKratz/JankyBorders) | Focused window border highlight |
| [Karabiner-Elements](https://karabiner-elements.pqrs.org/) | Keyboard customization & remapping |

### Terminal

[Ghostty](https://ghostty.org/)

### Tool Management

[mise](https://mise.jdx.dev/) manages tool versions. Managed tools include:

- `bitwarden` / `bitwarden-secrets-manager`
- `age`, `atuin`, `oh-my-posh`, `eza` (Linux only)

### Aliases

Aliases are templated per OS/available tools:

| Alias | Command |
|---|---|
| `update` | Full system update (brew on macOS, apt on Debian, + mise) |
| `cat` | `bat` / `batcat` |
| `ls` / `la` / `ll` / `lrt` / `lart` | `eza` variants with git integration |
| `fd` | `fdfind` |

## Structure

```sh
home/
├── dot_aliases.tmpl          # Shell aliases (OS-aware)
├── dot_zprofile.tmpl         # Homebrew env setup
├── dot_zshrc.tmpl            # Zsh config with oh-my-zsh
└── dot_config/
    ├── aerospace/            # AeroSpace tiling WM config
    ├── atuin/                # Shell history config
    ├── borders/              # JankyBorders config
    ├── ghostty/              # Ghostty terminal config
    ├── mise/                 # mise tool version config
    ├── karabiner/            # Karabiner-Elements keyboard config
    ├── oh-my-posh/           # Prompt theme
    └── sketchybar/           # Menu bar
```
