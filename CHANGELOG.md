# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

### Added
- `setup-global-agents.sh`: canonical `~/.agents/AGENTS.md` and Agent Skills (`ui-ux`, `database-persistence`, `testing`) installer with non-destructive backups, legacy whole-directory link cleanup/migration, `--dry-run`, `--link-only`, and `--antigravity-priority-skills`.
- Enterprise & human-first global rules covering confidentiality/no external leakage, data minimization/allowlisted response DTOs, mass-assignment prevention, multi-tenant and field-level isolation, CSRF protection, security audit events, copyleft license flagging, and trade-offs/rollback in risky plans.
- Support for Antigravity, Claude Code, Codex CLI, Gemini CLI, and Cursor.
- Sandboxed automated test suite (`tests/test.sh`) covering CLI parsing, backups, symlinks, edge cases, and interactive PTY behavior.
- GitHub Actions CI workflow (`.github/workflows/ci.yml`) running ShellCheck and cross-platform tests on Ubuntu and macOS (Bash 3.2).
- Project documentation (`README.md`, `CONTRIBUTING.md`) and MIT `LICENSE`.
