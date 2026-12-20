#!/usr/bin/env bash
set -euo pipefail

BASH_BIN="${BASH_BIN:-bash}"
case "$BASH_BIN" in
  /*) ;;
  *) BASH_BIN="$(type -P "$BASH_BIN")" ;;
esac
SCRIPT_DIR="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
REPO_ROOT="$(cd -P -- "${SCRIPT_DIR}/.." && pwd -P)"
SCRIPT="${REPO_ROOT}/setup-global-agents.sh"

TMP_BASE="${TMPDIR:-/tmp}"
TMP_BASE="${TMP_BASE%/}"
[ -n "$TMP_BASE" ] || TMP_BASE="/tmp"
TEST_ROOT="$(mktemp -d "${TMP_BASE}/test-setup-global-agents.XXXXXX")"
trap 'chmod -R u+rwx -- "$TEST_ROOT" 2>/dev/null || true; rm -rf -- "$TEST_ROOT"' EXIT

PASS=0
FAIL=0

assert_eq() {
  local label="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    PASS=$((PASS + 1))
  else
    printf 'FAIL [%s]: expected=%q actual=%q\n' "$label" "$expected" "$actual" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_contains() {
  local label="$1" needle="$2" haystack="$3"
  if printf '%s' "$haystack" | grep -Fq -- "$needle"; then
    PASS=$((PASS + 1))
  else
    printf 'FAIL [%s]: expected output to contain %q\n--- OUTPUT ---\n%s\n--------------\n' "$label" "$needle" "$haystack" >&2
    FAIL=$((FAIL + 1))
  fi
}

assert_not_contains() {
  local label="$1" needle="$2" haystack="$3"
  if printf '%s' "$haystack" | grep -Fq -- "$needle"; then
    printf 'FAIL [%s]: expected output NOT to contain %q\n--- OUTPUT ---\n%s\n--------------\n' "$label" "$needle" "$haystack" >&2
    FAIL=$((FAIL + 1))
  else
    PASS=$((PASS + 1))
  fi
}

assert_fails_with() {
  local label="$1"
  shift
  local rc=0
  HOME="$TEST_ROOT" "$BASH_BIN" "$SCRIPT" "$@" >/dev/null 2>&1 || rc=$?
  assert_eq "$label" "1" "$rc"
}

dir_is_empty() {
  local dir="$1"
  local entries
  entries="$(find "$dir" -mindepth 1 -maxdepth 1)"
  if [ -z "$entries" ]; then
    printf '1\n'
  else
    printf '0\n'
  fi
}

count_entries() {
  local dir="$1"
  find "$dir" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' '
}

build_restricted_bin() {
  local bin_dir="$1"
  shift
  local cmd resolved
  mkdir -p -- "$bin_dir"
  for cmd in "$@"; do
    resolved="$(type -P "$cmd" 2>/dev/null || true)"
    if [ -n "$resolved" ]; then
      ln -sf -- "$resolved" "${bin_dir}/${cmd}"
    fi
  done
}

# 1. Syntax check & executable bit
"$BASH_BIN" -n "$SCRIPT"
PASS=$((PASS + 1))
assert_eq "script is executable" "1" "$([ -x "$SCRIPT" ] && printf '1' || printf '0')"

# 2. --help exits 0 even with unset HOME and creates no temp dir
EMPTY_TMP="${TEST_ROOT}/empty-tmp"
mkdir -p -- "$EMPTY_TMP"
out="$(unset HOME; TMPDIR="${EMPTY_TMP}/" "$BASH_BIN" "$SCRIPT" --help)"
assert_contains "help text" "Usage: setup-global-agents.sh" "$out"
assert_eq "help creates no tmp dir" "1" "$(dir_is_empty "$EMPTY_TMP")"

# 3. Invalid and conflicting flags fail
assert_fails_with "reject --all --none" --all --none
assert_fails_with "reject duplicate --agents" --agents claude --agents codex
assert_fails_with "reject --agents --dry-run" --agents --dry-run
assert_fails_with "reject --agents claude,none" --agents claude,none
assert_fails_with "reject --agents none,claude" --agents none,claude
assert_fails_with "reject --agents=" --agents=
assert_fails_with "reject --bogus" --bogus

# 4. HOME="/" and empty HOME are refused
rc=0
HOME="/" "$BASH_BIN" "$SCRIPT" --none >/dev/null 2>&1 || rc=$?
assert_eq "reject HOME=/" "1" "$rc"
rc=0
HOME="" "$BASH_BIN" "$SCRIPT" --none >/dev/null 2>&1 || rc=$?
assert_eq "reject HOME=''" "1" "$rc"

# 5. Non-interactive stdin fails without selection flags
rc=0
HOME="$TEST_ROOT" "$BASH_BIN" "$SCRIPT" </dev/null >/dev/null 2>&1 || rc=$?
assert_eq "non-interactive stdin fails" "1" "$rc"

# 6. Fresh --all --dry-run modifies nothing (HOME with spaces + trailing slash)
H1="${TEST_ROOT}/home one"
mkdir -p -- "$H1"
out="$(HOME="${H1}/" "$BASH_BIN" "$SCRIPT" --all --dry-run)"
assert_contains "dry-run footer" "Dry run complete (no files modified)." "$out"
assert_not_contains "dry-run no double slash" "//" "$out"
assert_eq "dry-run creates nothing" "1" "$(dir_is_empty "$H1")"

# 7. Fresh --all real run + idempotency
out="$(HOME="${H1}/" "$BASH_BIN" "$SCRIPT" --all)"
assert_contains "real run footer" "Done." "$out"
assert_eq "AGENTS.md exists" "1" "$([ -f "${H1}/.agents/AGENTS.md" ] && printf '1' || printf '0')"
assert_eq "gemini AGENTS.md linked" "${H1}/.agents/AGENTS.md" "$(readlink -- "${H1}/.gemini/AGENTS.md")"
assert_eq "gemini GEMINI.md skipped" "0" "$([ -e "${H1}/.gemini/GEMINI.md" ] || [ -L "${H1}/.gemini/GEMINI.md" ] && printf '1' || printf '0')"
assert_eq "claude CLAUDE.md linked" "${H1}/.agents/AGENTS.md" "$(readlink -- "${H1}/.claude/CLAUDE.md")"
assert_eq "claude ui-ux linked" "${H1}/.agents/skills/ui-ux" "$(readlink -- "${H1}/.claude/skills/ui-ux")"
assert_eq "codex AGENTS.md linked" "${H1}/.agents/AGENTS.md" "$(readlink -- "${H1}/.codex/AGENTS.md")"
assert_contains "gemini settings warn" "[warn]    Gemini CLI will load NO global rules" "$out"

out2="$(HOME="$H1" "$BASH_BIN" "$SCRIPT" --all)"
assert_contains "idempotent unchanged" "[ok]      Unchanged: ${H1}/.agents/AGENTS.md" "$out2"
assert_contains "idempotent already linked" "[ok]      Already linked: ${H1}/.claude/CLAUDE.md" "$out2"
assert_eq "no backup dir created on idempotent run" "0" "$([ -d "${H1}/.agents-backups" ] && printf '1' || printf '0')"

# 8. Legacy link cleanup, migration, and dry-run parity (no false GEMINI.md warn)
H2="${TEST_ROOT}/home2"
mkdir -p -- "${H2}/.gemini/config" "${H2}/.codex" "${H2}/.cursor"
ln -s -- "../.agents/AGENTS.md" "${H2}/.gemini/GEMINI.md"
ln -s -- "../.agents/skills" "${H2}/.codex/skills"
ln -s -- "${H2}/.agents/skills/" "${H2}/.cursor/skills"
ln -s -- "../../.agents/skills" "${H2}/.gemini/config/skills"

out_dry="$(HOME="$H2" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
assert_contains "dry-run relative codex skills matched" "Would remove redundant link: ${H2}/.codex/skills" "$out_dry"
assert_contains "dry-run trailing-slash cursor skills matched" "Would remove redundant link: ${H2}/.cursor/skills" "$out_dry"
assert_contains "dry-run migrate prefix" "[dry-run] Would convert legacy whole-directory link" "$out_dry"
assert_not_contains "dry-run no [migrate] tag" "[migrate]" "$out_dry"
assert_contains "dry-run removes GEMINI.md" "Would remove redundant link: ${H2}/.gemini/GEMINI.md" "$out_dry"
assert_not_contains "dry-run no false GEMINI.md warn" "is a redundant symlink" "$out_dry"

out_real="$(HOME="$H2" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli)"
assert_eq "codex/skills removed" "0" "$([ -L "${H2}/.codex/skills" ] && printf '1' || printf '0')"
assert_eq "cursor/skills removed" "0" "$([ -L "${H2}/.cursor/skills" ] && printf '1' || printf '0')"
assert_eq "gemini/GEMINI.md removed" "0" "$([ -L "${H2}/.gemini/GEMINI.md" ] && printf '1' || printf '0')"
assert_eq "gemini/config/skills migrated to real dir" "1" "$([ -d "${H2}/.gemini/config/skills" ] && [ ! -L "${H2}/.gemini/config/skills" ] && printf '1' || printf '0')"
assert_eq "gemini/config/skills/ui-ux linked" "${H2}/.agents/skills/ui-ux" "$(readlink -- "${H2}/.gemini/config/skills/ui-ux")"
assert_contains "backups saved printed" "Backups saved to:" "$out_real"

# 9. settings.json inspection across jq, python3, grep fallback, JSONC, and malformed inputs
H3="${TEST_ROOT}/home3"
mkdir -p -- "${H3}/.gemini"

if command -v jq >/dev/null 2>&1 || command -v python3 >/dev/null 2>&1; then
  printf '{"notes": "AGENTS.md"}\n' > "${H3}/.gemini/settings.json"
  out_s1="$(HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
  assert_contains "settings false-positive avoided" "[warn]    Gemini CLI will load NO global rules" "$out_s1"

  printf '[1, 2, 3]\n' > "${H3}/.gemini/settings.json"
  out_s_arr="$(HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
  assert_contains "array settings warns" "[warn]    Gemini CLI will load NO global rules" "$out_s_arr"
fi

printf '{"context": {"fileName": ["AGENTS.md", "GEMINI.md"]}}\n' > "${H3}/.gemini/settings.json"
out_s2="$(HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
assert_contains "settings nested array detected" "already configures AGENTS.md" "$out_s2"

printf '{"contextFileName": "AGENTS.md"}\n' > "${H3}/.gemini/settings.json"
out_s3="$(HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
assert_contains "settings legacy string detected" "already configures AGENTS.md" "$out_s3"

printf '{"context": null, "contextFileName": ["AGENTS.md"]}\n' > "${H3}/.gemini/settings.json"
out_s_null="$(HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
assert_contains "null context + legacy array detected" "already configures AGENTS.md" "$out_s_null"

printf '{"context": "bad", "contextFileName": "AGENTS.md"}\n' > "${H3}/.gemini/settings.json"
out_s_str="$(HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
assert_contains "string context + legacy string detected" "already configures AGENTS.md" "$out_s_str"

printf '{\n  // comment\n  "context": { "fileName": ["AGENTS.md"] }\n}\n' > "${H3}/.gemini/settings.json"
out_s4="$(HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
assert_contains "settings jsonc fallback detected" "already configures AGENTS.md" "$out_s4"

: > "${H3}/.gemini/settings.json"
out_s_empty="$(HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
assert_contains "empty settings warns" "[warn]    Gemini CLI will load NO global rules" "$out_s_empty"

if [ "$(id -u)" -ne 0 ]; then
  printf '{"context":{"fileName":["AGENTS.md"]}}\n' > "${H3}/.gemini/settings.json"
  chmod 000 "${H3}/.gemini/settings.json"
  out_s_unr="$(HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run 2>&1)"
  assert_not_contains "unreadable settings no Permission denied" "Permission denied" "$out_s_unr"
  assert_contains "unreadable settings warns" "[warn]    Gemini CLI will load NO global rules" "$out_s_unr"
  chmod 644 "${H3}/.gemini/settings.json"
fi

if command -v python3 >/dev/null 2>&1; then
  NOJQ_BIN="${TEST_ROOT}/nojq-bin"
  build_restricted_bin "$NOJQ_BIN" cat cmp date dirname basename grep ln mkdir mktemp mv python3 readlink rm tr
  printf '{"notes": "AGENTS.md"}\n' > "${H3}/.gemini/settings.json"
  out_py1="$(PATH="$NOJQ_BIN" HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
  assert_contains "python3 settings false-positive avoided" "[warn]    Gemini CLI will load NO global rules" "$out_py1"
  printf '{"context": {"fileName": "AGENTS.md"}}\n' > "${H3}/.gemini/settings.json"
  out_py2="$(PATH="$NOJQ_BIN" HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
  assert_contains "python3 settings string detected" "already configures AGENTS.md" "$out_py2"
fi

GREP_ONLY_BIN="${TEST_ROOT}/grep-only-bin"
build_restricted_bin "$GREP_ONLY_BIN" cat cmp date dirname basename grep ln mkdir mktemp mv readlink rm tr
printf '{"context": {"fileName": ["AGENTS.md"]}}\n' > "${H3}/.gemini/settings.json"
out_grep="$(PATH="$GREP_ONLY_BIN" HOME="$H3" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
assert_contains "grep-only fallback detects AGENTS.md" "already configures AGENTS.md" "$out_grep"

# 10. Symlinked canonical dirs & broken canonical links refused
H4="${TEST_ROOT}/home4"
mkdir -p -- "${H4}/.agents" "${H4}/.claude/skills"
ln -s -- "${H4}/.claude/skills" "${H4}/.agents/skills"
rc=0
out_refuse="$(HOME="$H4" "$BASH_BIN" "$SCRIPT" --none 2>&1)" || rc=$?
assert_eq "refuse symlinked canonical skills dir" "1" "$rc"
assert_contains "refuse message mentions --link-only" "--link-only" "$out_refuse"

H4B="${TEST_ROOT}/home4b"
mkdir -p -- "$H4B"
ln -s -- "/nonexistent/dotfiles" "${H4B}/.agents"
rc=0
out_brk1="$(HOME="$H4B" "$BASH_BIN" "$SCRIPT" --none 2>&1)" || rc=$?
assert_eq "broken ~/.agents refused" "1" "$rc"
assert_contains "broken ~/.agents message" "broken or non-directory symlink" "$out_brk1"
rm -f -- "${H4B}/.agents"
mkdir -p -- "${H4B}/.agents/skills"
ln -s -- "/nonexistent/skill" "${H4B}/.agents/skills/ui-ux"
rc=0
out_brk2="$(HOME="$H4B" "$BASH_BIN" "$SCRIPT" --none 2>&1)" || rc=$?
assert_eq "broken skill dir refused" "1" "$rc"
assert_contains "broken skill dir message" "refusing to write through symlinked canonical skill directory" "$out_brk2"

# 11. Regular files blocking canonical/target dirs backed up cleanly in dry-run and real run
H5="${TEST_ROOT}/home5"
mkdir -p -- "${H5}/.claude"
printf 'blocking agents\n' > "${H5}/.agents"
printf 'blocking claude skills\n' > "${H5}/.claude/skills"
out_blk_dry="$(HOME="$H5" "$BASH_BIN" "$SCRIPT" --agents claude --dry-run)"
assert_contains "dry-run backs up blocking ~/.agents" "[dry-run] Would back up: ${H5}/.agents" "$out_blk_dry"
assert_contains "dry-run backs up blocking ~/.claude/skills" "[dry-run] Would back up: ${H5}/.claude/skills" "$out_blk_dry"
assert_eq "dry-run left blocking ~/.agents untouched" "blocking agents" "$(cat -- "${H5}/.agents")"
HOME="$H5" "$BASH_BIN" "$SCRIPT" --agents claude >/dev/null
assert_eq "real run created ~/.agents/AGENTS.md" "1" "$([ -f "${H5}/.agents/AGENTS.md" ] && printf '1' || printf '0')"
assert_eq "real run linked ~/.claude/skills/testing" "${H5}/.agents/skills/testing" "$(readlink -- "${H5}/.claude/skills/testing")"

H5B="${TEST_ROOT}/home5b"
mkdir -p -- "${H5B}/.agents/skills"
printf 'not a dir\n' > "${H5B}/.agents/skills/ui-ux"
out_blk2="$(HOME="$H5B" "$BASH_BIN" "$SCRIPT" --none)"
assert_eq "blocking skill file replaced" "1" "$([ -f "${H5B}/.agents/skills/ui-ux/SKILL.md" ] && printf '1' || printf '0')"
assert_contains "blocking skill file backed up" "[backup]  ${H5B}/.agents/skills/ui-ux" "$out_blk2"

# 12. Symmetric warnings for ~/.gemini/AGENTS.md and separate ~/.gemini/GEMINI.md
H6="${TEST_ROOT}/home6"
mkdir -p -- "$H6"
HOME="$H6" "$BASH_BIN" "$SCRIPT" --agents antigravity >/dev/null
out_sym="$(HOME="$H6" "$BASH_BIN" "$SCRIPT" --agents gemini-cli --dry-run)"
assert_contains "symmetric warn for existing AGENTS.md" "${H6}/.gemini/AGENTS.md also exists" "$out_sym"

H6B="${TEST_ROOT}/home6b"
mkdir -p -- "${H6B}/.gemini"
printf '# custom gemini rules\n' > "${H6B}/.gemini/GEMINI.md"
out_sep="$(HOME="$H6B" "$BASH_BIN" "$SCRIPT" --agents antigravity,gemini-cli --dry-run)"
assert_contains "separate GEMINI.md warns" "exists as a separate file/link" "$out_sep"

# 13. --link-only fails when missing, succeeds without creating WORK_TMP when present
H7="${TEST_ROOT}/home7"
mkdir -p -- "$H7"
rc=0
HOME="$H7" "$BASH_BIN" "$SCRIPT" --link-only --agents codex >/dev/null 2>&1 || rc=$?
assert_eq "link-only fails when missing" "1" "$rc"

HOME="$H7" "$BASH_BIN" "$SCRIPT" --none >/dev/null
EMPTY_TMP2="${TEST_ROOT}/empty-tmp2"
mkdir -p -- "$EMPTY_TMP2"
out_lo="$(HOME="$H7" TMPDIR="$EMPTY_TMP2" "$BASH_BIN" "$SCRIPT" --link-only --agents codex)"
assert_contains "link-only verified" "Canonical files verified." "$out_lo"
assert_eq "link-only creates no WORK_TMP" "1" "$(dir_is_empty "$EMPTY_TMP2")"
assert_eq "link-only linked codex" "${H7}/.agents/AGENTS.md" "$(readlink -- "${H7}/.codex/AGENTS.md")"

# 14. Symlinked HOME (e.g. macOS /tmp -> /private/tmp) with relative symlink in --dry-run
H8_REAL="${TEST_ROOT}/real-home8"
H8_LINK="${TEST_ROOT}/link-home8"
mkdir -p -- "${H8_REAL}/.codex"
ln -s -- "$H8_REAL" "$H8_LINK"
ln -s -- "../.agents/skills" "${H8_REAL}/.codex/skills"
out_symhome="$(HOME="$H8_LINK" "$BASH_BIN" "$SCRIPT" --none --dry-run)"
assert_contains "symlinked HOME relative link matched" "Would remove redundant link: ${H8_LINK}/.codex/skills" "$out_symhome"

# 15. HOME with glob characters, brackets, and spaces
H9="${TEST_ROOT}/home [1] * ?"
mkdir -p -- "$H9"
HOME="$H9" "$BASH_BIN" "$SCRIPT" --all >/dev/null
assert_eq "glob HOME AGENTS.md created" "1" "$([ -f "${H9}/.agents/AGENTS.md" ] && printf '1' || printf '0')"
assert_eq "glob HOME claude linked" "${H9}/.agents/AGENTS.md" "$(readlink -- "${H9}/.claude/CLAUDE.md")"
printf 'modified\n' > "${H9}/.agents/AGENTS.md"
out_glob_b="$(HOME="$H9" "$BASH_BIN" "$SCRIPT" --none)"
assert_contains "glob HOME backup works" "Backups saved to: ${H9}/.agents-backups/" "$out_glob_b"

# 16. Symlink loops do not hang and unrelated directory symlinks are skipped
H10="${TEST_ROOT}/home10-loops"
mkdir -p -- "${H10}/.codex" "${H10}/.gemini" "${H10}/.claude"
ln -s -- "${H10}/.codex/skills" "${H10}/.codex/skills"
ln -s -- "${H10}/.gemini/GEMINI.md" "${H10}/.gemini/AGENTS.md"
ln -s -- "${H10}/.gemini/AGENTS.md" "${H10}/.gemini/GEMINI.md"
ln -s -- "${H10}/.claude/skills" "${H10}/.claude/skills"
out_loop="$(HOME="$H10" "$BASH_BIN" "$SCRIPT" --all)"
assert_eq "loop gemini AGENTS.md replaced" "${H10}/.agents/AGENTS.md" "$(readlink -- "${H10}/.gemini/AGENTS.md")"
assert_contains "loop claude/skills skipped" "Skipping unrelated directory symlink: ${H10}/.claude/skills" "$out_loop"

# 17. Dangling symlinks replaced cleanly
H11="${TEST_ROOT}/home11-dangling"
mkdir -p -- "${H11}/.agents/skills/ui-ux" "${H11}/.claude/skills" "${H11}/.codex" "${H11}/.gemini"
ln -s -- "/nonexistent/a" "${H11}/.agents/AGENTS.md"
ln -s -- "/nonexistent/b" "${H11}/.agents/skills/ui-ux/SKILL.md"
ln -s -- "/nonexistent/c" "${H11}/.claude/CLAUDE.md"
ln -s -- "/nonexistent/d" "${H11}/.claude/skills/ui-ux"
ln -s -- "/nonexistent/e" "${H11}/.codex/AGENTS.md"
ln -s -- "/nonexistent/f" "${H11}/.gemini/AGENTS.md"
out_dang="$(HOME="$H11" "$BASH_BIN" "$SCRIPT" --all)"
assert_eq "dangling AGENTS.md replaced" "1" "$([ -f "${H11}/.agents/AGENTS.md" ] && [ ! -L "${H11}/.agents/AGENTS.md" ] && printf '1' || printf '0')"
assert_eq "dangling ui-ux/SKILL.md replaced" "1" "$([ -f "${H11}/.agents/skills/ui-ux/SKILL.md" ] && [ ! -L "${H11}/.agents/skills/ui-ux/SKILL.md" ] && printf '1' || printf '0')"
assert_eq "dangling claude/CLAUDE.md fixed" "${H11}/.agents/AGENTS.md" "$(readlink -- "${H11}/.claude/CLAUDE.md")"
assert_eq "dangling claude/skills/ui-ux fixed" "${H11}/.agents/skills/ui-ux" "$(readlink -- "${H11}/.claude/skills/ui-ux")"
assert_contains "dangling backed up" "Backups saved to:" "$out_dang"

# 18. Symlinked parent dotdir (~/.claude -> ~/.agents) caught in BOTH dry-run and real run
H12="${TEST_ROOT}/home12-parent-link"
mkdir -p -- "$H12"
ln -s -- "${H12}/.agents" "${H12}/.claude"
out_p_dry="$(HOME="$H12" "$BASH_BIN" "$SCRIPT" --agents claude --dry-run)"
assert_contains "dry-run backstop catches ~/.claude -> ~/.agents" "refusing to overwrite canonical path" "$out_p_dry"
out_p_real="$(HOME="$H12" "$BASH_BIN" "$SCRIPT" --agents claude)"
assert_contains "real run backstop catches ~/.claude -> ~/.agents" "refusing to overwrite canonical path" "$out_p_real"
assert_eq "canonical ui-ux SKILL.md intact" "1" "$([ -f "${H12}/.agents/skills/ui-ux/SKILL.md" ] && printf '1' || printf '0')"

# 19. Hard link protection
H13="${TEST_ROOT}/home13-hardlink"
mkdir -p -- "${H13}/.claude"
HOME="$H13" "$BASH_BIN" "$SCRIPT" --none >/dev/null
ln -- "${H13}/.agents/AGENTS.md" "${H13}/.claude/CLAUDE.md"
out_hl="$(HOME="$H13" "$BASH_BIN" "$SCRIPT" --agents claude)"
assert_contains "hardlink caught by backstop" "refusing to overwrite canonical path" "$out_hl"

# 20. Backup content preservation & rapid same-second unique backup dirs
H14="${TEST_ROOT}/home14-preserve"
mkdir -p -- "${H14}/.claude/skills/ui-ux" "${H14}/.codex"
printf 'my personal claude rules\n' > "${H14}/.claude/CLAUDE.md"
printf 'my custom ui-ux note\n' > "${H14}/.claude/skills/ui-ux/custom.txt"
printf 'my codex rules\n' > "${H14}/.codex/AGENTS.md"
out_p="$(HOME="$H14" "$BASH_BIN" "$SCRIPT" --agents claude,codex)"
bdir="$(printf '%s\n' "$out_p" | sed -n 's/^Backups saved to: //p')"
assert_eq "backup CLAUDE.md preserved" "my personal claude rules" "$(cat -- "${bdir}/.claude/CLAUDE.md")"
assert_eq "backup ui-ux/custom.txt preserved" "my custom ui-ux note" "$(cat -- "${bdir}/.claude/skills/ui-ux/custom.txt")"
assert_eq "backup codex/AGENTS.md preserved" "my codex rules" "$(cat -- "${bdir}/.codex/AGENTS.md")"
assert_contains "merge note points to src" "merge any personal content into ${H14}/.agents/AGENTS.md" "$out_p"

H14B="${TEST_ROOT}/home14b-rapid"
mkdir -p -- "$H14B"
HOME="$H14B" "$BASH_BIN" "$SCRIPT" --none >/dev/null
for i in 1 2 3 4 5; do
  printf 'edit-%d\n' "$i" > "${H14B}/.agents/AGENTS.md"
  HOME="$H14B" "$BASH_BIN" "$SCRIPT" --none >/dev/null
done
assert_eq "5 rapid edits created 5 backup dirs" "5" "$(count_entries "${H14B}/.agents-backups")"

# 21. Selection tokens (tabs, aliases, case-insensitivity) & priority skills flag
H15="${TEST_ROOT}/home15-tokens"
mkdir -p -- "$H15"
out_tok="$(HOME="$H15" "$BASH_BIN" "$SCRIPT" --agents $'1\tCLAUDE-CODE, Codex-CLI , 5' --antigravity-priority-skills)"
assert_eq "tab+alias antigravity linked" "${H15}/.agents/AGENTS.md" "$(readlink -- "${H15}/.gemini/AGENTS.md")"
assert_eq "priority skills linked" "${H15}/.agents/skills/ui-ux" "$(readlink -- "${H15}/.gemini/config/skills/ui-ux")"
assert_eq "alias claude-code linked" "${H15}/.agents/AGENTS.md" "$(readlink -- "${H15}/.claude/CLAUDE.md")"
assert_eq "alias codex-cli linked" "${H15}/.agents/AGENTS.md" "$(readlink -- "${H15}/.codex/AGENTS.md")"
assert_contains "cursor note printed" "Cursor global core rules live in UI" "$out_tok"
assert_contains "cursor+claude dedup note printed" "Cursor also scans ${H15}/.claude/skills/" "$out_tok"

H15B="${TEST_ROOT}/home15b"
mkdir -p -- "$H15B"
out_ign="$(HOME="$H15B" "$BASH_BIN" "$SCRIPT" --agents codex --antigravity-priority-skills)"
assert_contains "priority skills ignored note" "--antigravity-priority-skills ignored" "$out_ign"
assert_eq "config/skills not created" "0" "$([ -e "${H15B}/.gemini/config/skills" ] && printf '1' || printf '0')"

# 22. Dotfiles symlink (~/.agents -> ~/dotfiles/agents)
H16="${TEST_ROOT}/home16-dotfiles"
mkdir -p -- "${H16}/dotfiles/agents"
ln -s -- "${H16}/dotfiles/agents" "${H16}/.agents"
HOME="$H16" "$BASH_BIN" "$SCRIPT" --agents claude >/dev/null
assert_eq "dotfiles AGENTS.md written" "1" "$([ -f "${H16}/dotfiles/agents/AGENTS.md" ] && printf '1' || printf '0')"
assert_eq "dotfiles claude linked" "${H16}/.agents/AGENTS.md" "$(readlink -- "${H16}/.claude/CLAUDE.md")"
out_df_lo="$(HOME="$H16" "$BASH_BIN" "$SCRIPT" --link-only --agents codex)"
assert_contains "dotfiles link-only succeeds" "Canonical files verified." "$out_df_lo"

# 23. TMPDIR cleanup on both success and failure
H17="${TEST_ROOT}/home17-tmpclean"
H17_TMP="${TEST_ROOT}/home17-tmp"
mkdir -p -- "$H17" "$H17_TMP"
HOME="$H17" TMPDIR="$H17_TMP" "$BASH_BIN" "$SCRIPT" --all >/dev/null
assert_eq "TMPDIR clean after success" "1" "$(dir_is_empty "$H17_TMP")"
rm -rf -- "${H17}/.agents/skills/testing"
ln -s -- "$TMP_BASE" "${H17}/.agents/skills/testing"
rc=0
HOME="$H17" TMPDIR="$H17_TMP" "$BASH_BIN" "$SCRIPT" --none >/dev/null 2>&1 || rc=$?
assert_eq "forced failure exits 1" "1" "$rc"
assert_eq "TMPDIR clean after failure" "1" "$(dir_is_empty "$H17_TMP")"

# 24. Interactive PTY tests (Ctrl-D aborts; empty & whitespace Enter default to none)
if command -v python3 >/dev/null 2>&1; then
  run_pty_input() {
    local fake_home="$1" payload_hex="$2"
    python3 - "$BASH_BIN" "$SCRIPT" "$fake_home" "$payload_hex" <<'PY'
import os, pty, select, subprocess, sys, time
bash_bin, script_path, fake_home, payload_hex = sys.argv[1:5]
payload = bytes.fromhex(payload_hex)
master, slave = pty.openpty()
env = dict(os.environ, HOME=fake_home)
p = subprocess.Popen([bash_bin, script_path], stdin=slave, stdout=slave, stderr=slave, env=env, close_fds=True)
os.close(slave)
buf = b""
sent = False
deadline = time.time() + 10
while time.time() < deadline:
    r, _, _ = select.select([master], [], [], 0.2)
    if r:
        try:
            chunk = os.read(master, 4096)
        except OSError:
            break
        if not chunk:
            break
        buf += chunk
        if not sent and b"Selection [none]:" in buf:
            os.write(master, payload)
            sent = True
    if p.poll() is not None:
        break
p.wait(timeout=5)
os.close(master)
sys.exit(p.returncode)
PY
  }

  H18A="${TEST_ROOT}/home18a-eof"
  mkdir -p -- "$H18A"
  rc=0
  run_pty_input "$H18A" "04" || rc=$?
  assert_eq "interactive Ctrl-D exits non-zero" "1" "$rc"
  assert_eq "interactive Ctrl-D touches nothing" "1" "$(dir_is_empty "$H18A")"

  H18B="${TEST_ROOT}/home18b-enter"
  mkdir -p -- "$H18B"
  rc=0
  run_pty_input "$H18B" "0a" || rc=$?
  assert_eq "interactive Enter exits 0" "0" "$rc"
  assert_eq "interactive Enter writes AGENTS.md" "1" "$([ -f "${H18B}/.agents/AGENTS.md" ] && printf '1' || printf '0')"

  H18C="${TEST_ROOT}/home18c-spaces"
  mkdir -p -- "$H18C"
  rc=0
  run_pty_input "$H18C" "202009200a" || rc=$?
  assert_eq "interactive whitespace-only exits 0" "0" "$rc"
  assert_eq "interactive whitespace-only writes AGENTS.md" "1" "$([ -f "${H18C}/.agents/AGENTS.md" ] && printf '1' || printf '0')"
fi

printf 'Tests passed: %d, failed: %d (bash: %s)\n' "$PASS" "$FAIL" "$("$BASH_BIN" --version | head -n 1)"
[ "$FAIL" -eq 0 ]
