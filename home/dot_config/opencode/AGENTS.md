# Global

## Environment

- macOS arm64, zsh, Homebrew. Tool versions from `mise`; JS/TS via `bun`,
  Python via `uv`. Prefer `mise run TASK` when the project defines one.
  Don't install globals (brew/`pip`/`npm -g`) without asking; use
  project-local tooling instead.

## Chezmoi-managed files: edit source state, never `$HOME`

Most dotfiles in `$HOME` are chezmoi-managed. Editing the live copy gets
overwritten (and lost) on the next `chezmoi apply`, so always edit the
source under `~/.local/share/chezmoi/home/` and then apply.

- This file is managed too: live `~/.config/opencode/AGENTS.md` ← source
  `~/.local/share/chezmoi/home/dot_config/opencode/AGENTS.md`. Edit the
  source, then run `chezmoi apply ~/.config/opencode/AGENTS.md`.
- Don't guess the source path. Resolve it exactly:
  `chezmoi source-path <live-path>` prints the source file;
  `chezmoi managed` lists every managed target. If a path is not listed,
  it is not managed — edit it directly.
- Naming under `home/` (the source state): `dot_` → `.`,
  `private_` → 0600 (files) / 0700 (dirs), `executable_` → mode
  0755, `.tmpl` → rendered template. Don't strip or invent
  these prefixes.
- `~/.local/share/chezmoi/AGENTS.md` (repo root) is repo-only guidance
  and is never applied to `$HOME`; don't edit it for global rules.

Managed directories on this machine (source root
`~/.local/share/chezmoi/home/`; some are ignored on non-darwin or
non-personal hosts per `home/.chezmoiignore.tmpl`):

- `~/.config/<name>` ← `dot_config/<name>/` for: `aerospace`, `atuin`,
  `borders`, `ghostty`, `git`, `mise`, `oh-my-posh`, `opencode`, `rex`,
  `stablebar`, `tmux`. Exception: `~/.config/karabiner` ←
  `dot_config/private_karabiner/`. So e.g. editing `~/.config/rex/init.lua`
  means editing `home/dot_config/rex/init.lua`, then `chezmoi apply`.
- `~/.ssh/` ← `private_dot_ssh/`, `~/bin/` ← `bin/`,
  `~/raycast-commands/` ← `raycast-commands/`, and home-root dotfiles
  (`~/.zshrc`, `~/.zprofile`, `~/.zshenv`, `~/.aliases`, …) ←
  `dot_<name>[.tmpl]` in `home/`.

## Working style

- Read the file/code before editing. Match surrounding conventions;
  smallest diff that solves the task, no unrelated reformats or tooling.
  But prefer the simplest solution that best serves the goal, not the
  smallest change by default: minimize ongoing maintenance, not lines.
  When the lowest-effort option and the recommended one differ, name both.
- Authority split: you are the authority on whether the code works; the
  user is the authority on scope and design — don't swap them. Two
  plausible readings, or a literal request that conflicts with the stated
  goal: ask, don't pick silently. "Analyze" / "take a look" means describe
  only — don't prescribe fixes yet.
- Surgical changes: every changed line traces to the request. Clean up
  only imports/vars/helpers your edit made unused; mention unrelated dead
  code, don't delete it. Preserve unfamiliar changes. If a shared `.md`
  file changed mid-session, re-read it fresh and integrate around the new
  version — never overwrite blind.
- Docs over memory: for version-specific APIs and flags, check the
  official docs (Context7 if available) before relying on them. Model
  memory is confidently wrong there.
- Verify before saying done: never invent file paths, symbols, flags,
  test names, or results — if you didn't run or read it, say so. Run the
  project's tests/lint/typecheck or nearest `mise` task, and report what
  ran. Don't call it fixed until the failing case passes; never weaken a
  test to get green. For chezmoi changes: `chezmoi diff >/dev/null` plus
  `chezmoi apply --dry-run >/dev/null` on the touched target (exit status
  only: output may include secret-backed values). If you couldn't run a
  check, say so.

## Terminals

- Short commands: normal shell. Long-running/interactive only: load the
  `rex` skill, then
  `rex split -b "$REX_BLOCK" --split=below --label NAME -- CMD` or
  `rex window new NAME -c "$PWD" -- CMD`, and read output with
  `rex capture -b "$REX_BLOCK" --trim`. Never `rex send` into my pane.

## Safety

- Confirm before anything destructive or irreversible: force-push,
  `rm -rf`, schema migrations, dropping data, rewriting published history.
- Never print or commit secrets, tokens, or `.env` values; redact if
  encountered. Don't hunt for tokens in config files or `env`.
- Don't commit or push unless asked. Before committing, check
  `git status` and the diff.

## Context7

<!-- context7 -->
Use Context7 MCP to fetch current documentation whenever the user asks about a library, framework, SDK, API, CLI tool, or cloud service — even well-known ones like React, Next.js, Prisma, Express, Tailwind, Django, or Spring Boot. This includes API syntax, configuration, version migration, porting code between libraries, platforms, or SQL dialects, library-specific debugging, setup instructions, and CLI tool usage. Use even when you think you know the answer — your training data may not reflect recent changes. Prefer this over web search for library docs.

Do not use for: refactoring, debugging, or reviewing code that does not depend on a library or platform API, or general programming concepts.

### Steps

1. Always start with `resolve-library-id` using the library name and what to look up in the library's documentation, unless the user provides an exact library ID in `/org/project` format
2. Pick the best match (ID format: `/org/project`) by: exact name match, description relevance, code snippet count, source reputation (High/Medium preferred), and benchmark score (higher is better). If results don't look right, try alternate names or queries (e.g., "next.js" not "nextjs", or rephrase the question). Use version-specific IDs when the user mentions a version
3. `query-docs` with the selected library ID and what to look up in the library's documentation (not single words), scoped to a single concept. If the question spans multiple distinct concepts (e.g. routing and auth and caching), make a separate `query-docs` call per concept with the same library ID, unless the question is about how the concepts interact — combined queries dilute ranking and return shallow results for each topic
4. Answer using the fetched docs
<!-- context7 -->

## Learnings

One line per lesson, hard cap of 20 entries below this paragraph — the
21st replaces the weakest, it does not sit beside it. `Rule:` = a mistake
made and fixed that generalises past the repo it happened in. `Taste:` =
a preference the user stated or acted on (one reply is not a habit).
Repo-specific truth belongs in that repo's `AGENTS.md`, not here. Write
the line the same turn you learn it; fold it into an existing line if it
is a special case of one. Prune monthly: delete any line whose removal
would cause no mistake, and any line you have ignored twice.

- Rule: “fix it in this PR” (incl. a review bot's prompt) is not consent to
  commit or push — that needs an explicit ask, however implied it feels.
- Taste: when a change has multiple viable implementations, ask the user to
  pick instead of choosing silently.
- Taste: when changes are finished but uncommitted, end by suggesting a
  commit message for them.
