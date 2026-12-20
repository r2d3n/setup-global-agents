# setup-global-agents

[![CI](https://github.com/r2d3n/setup-global-agents/actions/workflows/ci.yml/badge.svg)](https://github.com/r2d3n/setup-global-agents/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

A portable, zero-dependency Bash script that writes a single canonical set of global coding-agent rules (`~/.agents/AGENTS.md`) and [Agent Skills](https://agentskills.io) (`~/.agents/skills/<skill>/SKILL.md`), backs up anything it replaces, cleans or migrates legacy symlinks, and links only what each selected coding agent needs.

Compatible with **Bash 3.2+** on **macOS** and **Linux**.

## What It Installs

### Canonical Source Files (`~/.agents/`)

| Path | Purpose |
| --- | --- |
| `~/.agents/AGENTS.md` | Always-on global engineering, workflow, security, robustness, style, and verification rules |
| `~/.agents/skills/ui-ux/SKILL.md` | On-demand skill for UI components, forms, accessibility (WCAG AA), and responsive design |
| `~/.agents/skills/database-persistence/SKILL.md` | On-demand skill for SQL, transactions, migrations, schema constraints, and query performance |
| `~/.agents/skills/testing/SKILL.md` | On-demand skill for behavior-driven tests, regression tests, determinism, and boundary mocking |

### Supported Agents

| Agent | Global Rules Link | Skills Discovery |
| --- | --- | --- |
| **Antigravity** (`antigravity`) | `~/.gemini/AGENTS.md` | Reads `~/.agents/skills/` natively. Pass `--antigravity-priority-skills` to also link per-skill directories into `~/.gemini/config/skills/` (older builds or higher override priority). |
| **Claude Code** (`claude`, `claude-code`) | `~/.claude/CLAUDE.md` | Per-skill symlinks under `~/.claude/skills/<skill>` |
| **Codex CLI** (`codex`, `codex-cli`) | `~/.codex/AGENTS.md` | Reads `~/.agents/skills/` natively |
| **Gemini CLI** (`gemini`, `gemini-cli`) | `~/.gemini/GEMINI.md` (skipped when `antigravity` is also selected—see below) | Reads `~/.agents/skills/` natively |
| **Cursor** (`cursor`) | Configured in UI (`Settings -> Rules -> User Rules`) | Reads `~/.agents/skills/` natively |

## Quick Start

```bash
git clone https://github.com/r2d3n/setup-global-agents.git
cd setup-global-agents

# Preview all changes without modifying the filesystem
./setup-global-agents.sh --all --dry-run

# Run interactively
./setup-global-agents.sh
```

### Common Invocations

```bash
# Configure all supported agents
./setup-global-agents.sh --all

# Configure specific agents (comma- or space-separated names or numbers)
./setup-global-agents.sh --agents antigravity,claude,codex

# Write canonical ~/.agents/ files and clean/migrate legacy links without linking agents
./setup-global-agents.sh --none

# Keep your manually edited ~/.agents/ files; only verify/update symlinks
./setup-global-agents.sh --link-only --agents claude,codex

# Also link individual skills into ~/.gemini/config/skills/ for Antigravity
./setup-global-agents.sh --agents antigravity --antigravity-priority-skills
```

## CLI Options

| Option | Description |
| --- | --- |
| `--agents LIST` | Comma- or space-separated list of agents: `antigravity`, `claude`, `codex`, `gemini-cli`, `cursor` (or numbers `1`–`5`, `all`, `none`) |
| `--all` | Configure all supported agents |
| `--none` | Write `~/.agents/` files and clean/migrate legacy links; configure no agents |
| `--link-only` | Skip writing `~/.agents/` files; verify they exist and only clean/create/verify symlinks |
| `--antigravity-priority-skills` | Also symlink each managed skill into `~/.gemini/config/skills/` (requires `antigravity` to be selected) |
| `--dry-run` | Preview every action, including backup paths, without modifying the filesystem |
| `-h`, `--help` | Show usage help |

## Behavior & Safety

- **Non-destructive backups:** Any existing file, directory, or replaced symlink is moved to `~/.agents-backups/<timestamp>.XXXXXX/` (preserving its relative path under `$HOME`) before writing or linking. Identical files and already-correct symlinks are left untouched.
- **Canonical-path protection:** Refuses to write through symlinked canonical skill directories (`~/.agents/skills` or `~/.agents/skills/<skill>`) and refuses to overwrite any destination that resolves to the same path/inode as its canonical source.
- **Legacy link cleanup & migration:** Whole-directory symlinks at `~/.codex/skills`, `~/.gemini/skills`, and `~/.cursor/skills` pointing to `~/.agents/skills` are backed up and removed (current versions discover `~/.agents/skills/` natively). A legacy whole-directory link at `~/.gemini/config/skills` is migrated to per-skill links so older Antigravity builds continue working.
- **Antigravity + Gemini CLI coexistence:** When both `antigravity` and `gemini-cli` are selected, the script links `~/.gemini/AGENTS.md` and skips (or cleans a redundant symlink at) `~/.gemini/GEMINI.md`. Add the following to `~/.gemini/settings.json` so Gemini CLI loads `AGENTS.md` globally and in projects:

  ```json
  {
    "context": {
      "fileName": ["AGENTS.md", "GEMINI.md"]
    }
  }
  ```

- **Customizing rules and skills:** Without `--link-only`, the templates embedded in `setup-global-agents.sh` are the source of truth—manual edits to `~/.agents/AGENTS.md` or managed `SKILL.md` files are backed up and replaced on the next run. Either edit the templates in this script, or manage `~/.agents/` directly and run future updates with `--link-only`.

## Running Tests

Tests run completely inside an isolated temporary `$HOME` and never touch your real home directory:

```bash
./tests/test.sh
```

If `shellcheck` is installed, you can also lint both scripts:

```bash
shellcheck setup-global-agents.sh tests/test.sh
```

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

Licensed under the [MIT License](LICENSE).
