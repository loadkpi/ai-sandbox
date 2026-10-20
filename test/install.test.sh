#!/usr/bin/env bash
#
# Tests for install.sh — what it copies into a target project.
#
# A fake template is built in a throwaway dir from the repo's tracked files,
# then polluted with a home/ and a *.bak, the way a template that has run its
# own sandbox looks. The real template's .ai-sandbox/home is never touched.
#
# Usage: bash test/install.test.sh
#
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

pass=0
fail=0
ok()   { printf 'PASS  %s\n' "$1"; pass=$((pass + 1)); }
bad()  { printf 'FAIL  %s\n' "$1"; fail=$((fail + 1)); }

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# make_template <dir> -> git checkout with the shipped files, polluted after `git add`
make_template() {
  local tpl="$1" f
  mkdir -p "$tpl"
  while IFS= read -r -d '' f; do
    mkdir -p "$(dirname "$tpl/$f")"
    cp "$ROOT/$f" "$tpl/$f"
  done < <(git -C "$ROOT" ls-files -z -- .ai-sandbox install.sh template .claude/settings.json .mcp.json)
  git -C "$tpl" init -q
  git -C "$tpl" add -A
  mkdir -p "$tpl/.ai-sandbox/home/.codex" "$tpl/.ai-sandbox/home/.claude"
  echo template-state > "$tpl/.ai-sandbox/home/.codex/marker"
  echo '{"token":"x"}' > "$tpl/.ai-sandbox/home/.claude/.credentials.json"
  echo old > "$tpl/.ai-sandbox/versions.env.bak"
}

# check_clean <label> <target>
check_clean() {
  local label="$1" t="$2"
  [[ -e "$t/.ai-sandbox/home/.codex/marker" ]] \
    && bad "$label: template home/ not copied" || ok "$label: template home/ not copied"
  [[ -e "$t/.ai-sandbox/home/.claude/.credentials.json" ]] \
    && bad "$label: template credentials not copied" || ok "$label: template credentials not copied"
  [[ -e "$t/.ai-sandbox/versions.env.bak" ]] \
    && bad "$label: *.bak not copied" || ok "$label: *.bak not copied"
  [[ -f "$t/.ai-sandbox/versions.env" && -f "$t/.ai-sandbox/hooks/net-guard.sh" ]] \
    && ok "$label: shipped files copied" || bad "$label: shipped files copied"
  [[ -x "$t/.ai-sandbox/run.sh" ]] \
    && ok "$label: run.sh stays executable" || bad "$label: run.sh stays executable"
}

# --- git template -> fresh project ----------------------------------------
TPL="$TMP/tpl"
make_template "$TPL"
T1="$TMP/fresh"
mkdir -p "$T1" && git -C "$T1" init -q
bash "$TPL/install.sh" "$T1" >/dev/null 2>&1 || bad "install into fresh project exits 0"
check_clean "git" "$T1"
[[ -e "$T1/.ai-sandbox/home" ]] \
  && bad "git: no home/ in fresh project" || ok "git: no home/ in fresh project"
cmp -s "$TPL/template/.claude/settings.json" "$T1/.claude/settings.json" \
  && ok "git: settings.json shipped from template/" || bad "git: settings.json shipped from template/"
grep -qF 'Edit(./.ai-sandbox/**)' "$T1/.claude/settings.json" \
  && ok "git: shipped settings deny editing .ai-sandbox/" || bad "git: shipped settings deny editing .ai-sandbox/"

# --- the repo's own settings relax only the template-work rules ------------
# Every shipped deny stays in .claude/settings.json except this explicit list.
relaxed='Edit(./.ai-sandbox/**)
Write(./.ai-sandbox/**)
Bash(docker *)'
missing="$(comm -23 <(jq -r '.permissions.deny[]' "$ROOT/template/.claude/settings.json" | sort) \
                    <(jq -r '.permissions.deny[]' "$ROOT/.claude/settings.json" | sort) \
           | grep -vxF "$relaxed")"
[[ -z "$missing" ]] && ok "repo settings keep every other shipped deny" \
  || bad "repo settings keep every other shipped deny (missing: ${missing//$'\n'/, })"

# --- re-install keeps the target's own home/, adds nothing to it ------------
mkdir -p "$T1/.ai-sandbox/home/.codex"
echo mine > "$T1/.ai-sandbox/home/.codex/mine"
bash "$TPL/install.sh" "$T1" >/dev/null 2>&1
grep -qx mine "$T1/.ai-sandbox/home/.codex/mine" 2>/dev/null \
  && ok "re-install keeps target home/" || bad "re-install keeps target home/"
check_clean "re-install" "$T1"
[[ "$(grep -cxF '/.ai-sandbox/home/' "$T1/.gitignore")" -eq 1 ]] \
  && ok "re-install: .gitignore line not duplicated" || bad "re-install: .gitignore line not duplicated"

# --- non-git template (tarball) falls back to excluding home/ and *.bak ----
rm -rf "$TPL/.git"
T2="$TMP/tarball"
mkdir -p "$T2"
out="$(bash "$TPL/install.sh" "$T2" 2>&1)"
grep -q "not a git checkout" <<<"$out" \
  && ok "tarball: fallback is announced" || bad "tarball: fallback is announced"
check_clean "tarball" "$T2"

echo
echo "----------------------------------------"
echo "passed: ${pass}  failed: ${fail}"
[[ "$fail" -eq 0 ]]
