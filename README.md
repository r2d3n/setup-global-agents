# setup-global-agents

Portable setup script that writes canonical global coding-agent instructions (`~/.agents/AGENTS.md`) and Agent Skills (`~/.agents/skills/{ui-ux,database-persistence,testing}/SKILL.md`), cleans up or migrates legacy whole-directory skill symlinks, and links only what each selected agent needs.

## Supported Agents

| Agent | Global Rules Link | Skills Discovery |
| --- | --- | --- |
| **Antigravity** | `~/.gemini/AGENTS.md` | Native `~/.agents/skills/` (optional per-skill links in `~/.gemini/config/skills/` via `--antigravity-priority-skills`) |
| **Claude Code** | `~/.claude/CLAUDE.md` | Per-skill symlinks in `~/.claude/skills/<skill>` |
| **Codex CLI** | `~/.codex/AGENTS.md` | Native `~/.agents/skills/` |
| **Gemini CLI** | `~/.gemini/GEMINI.md` (skipped if Antigravity is also selected; configure `context.fileName` in `~/.gemini/settings.json`) | Native `~/.agents/skills/` |
| **Cursor** | UI (`Settings -> Rules -> User Rules`) | Native `~/.agents/skills/` |

## Usage

```bash
# Preview changes without modifying the filesystem
./setup-global-agents.sh --all --dry-run

# Interactive agent selection
./setup-global-agents.sh

# Non-interactive examples
./setup-global-agents.sh --all
./setup-global-agents.sh --agents antigravity,claude,codex
./setup-global-agents.sh --none
./setup-global-agents.sh --link-only --agents claude
./setup-global-agents.sh --agents antigravity --antigravity-priority-skills
```

## Notes

- Any replaced file, directory, or legacy symlink is backed up to `~/.agents-backups/<timestamp>.XXXXXX/` before modification.
- Without `--link-only`, the embedded templates in `setup-global-agents.sh` are the source of truth; manual edits to managed canonical files are backed up and replaced on subsequent runs.
- Compatible with Bash 3.2+ (macOS and Linux).
