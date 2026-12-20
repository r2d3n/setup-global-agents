# Contributing

Contributions are welcome. Please keep the script portable, zero-dependency, and safe to run repeatedly.

## Guidelines

- **Bash 3.2+ compatibility:** macOS ships Bash 3.2 at `/bin/bash`. Avoid Bash 4+ features such as associative arrays (`declare -A`), `${var,,}` case conversion, `mapfile`/`readarray`, `|&`, or unguarded empty-array expansion under `set -u`.
- **Portable utilities:** Stick to POSIX flags that work identically on GNU coreutils (Linux) and BSD utilities (macOS). Always pass `--` before file arguments where supported.
- **Dry-run parity:** Every filesystem mutation must have an accurate `--dry-run` path that leaves `$HOME` completely untouched.
- **Backup before overwrite:** Never silently delete existing user files, directories, or unrelated symlinks.
- **Keep templates lean:** Global `AGENTS.md` rules load into every session across agents; keep additions high-signal and concise, and put domain-specific guidance into skills.

## Local Checks

Run the full sandboxed test suite (uses a temporary `HOME` and does not touch your real home directory):

```bash
./tests/test.sh
```

Check syntax and lint (if `shellcheck` is installed):

```bash
bash -n setup-global-agents.sh tests/test.sh
shellcheck setup-global-agents.sh tests/test.sh
```

## Pull Requests

1. Add or update tests in `tests/test.sh` covering any bug fix or new behavior.
2. Update `README.md` (and `usage()` in `setup-global-agents.sh`) if flags or supported paths change.
3. Keep PRs focused and confirm CI passes on both Linux and macOS.
