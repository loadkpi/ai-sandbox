#!/usr/bin/env bash
set -euo pipefail

TARGET="${1:-$PWD}"
SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ ! -d "${TARGET}" ]]; then
  echo "Target directory does not exist: ${TARGET}" >&2
  exit 1
fi

TARGET="$(cd "${TARGET}" && pwd)"

if [[ "${TARGET}" == "${SRC}" ]]; then
  echo "Refusing to install into the template repository itself." >&2
  exit 1
fi

echo "Installing ai-sandbox into ${TARGET}"

# Copy only what the template ships. Its own .ai-sandbox/home/ (agent state,
# possibly logins) and local leftovers such as versions.env.bak must never
# reach the target. In a git checkout the allow-list is `git ls-files`;
# otherwise (tarball) fall back to excluding home/ and *.bak.
list_template_files() {
  if [[ "$(git -C "${SRC}" rev-parse --show-toplevel 2>/dev/null)" == "${SRC}" ]]; then
    git -C "${SRC}" ls-files -z -- .ai-sandbox
  else
    echo "  ! ${SRC} is not a git checkout; copying .ai-sandbox/ without home/ and *.bak" >&2
    (cd "${SRC}" && find .ai-sandbox -path .ai-sandbox/home -prune -o -type f ! -name '*.bak' -print0)
  fi
}

mkdir -p "${TARGET}/.ai-sandbox"
while IFS= read -r -d '' f; do
  [[ -f "${SRC}/${f}" ]] || continue   # tracked but deleted locally
  mkdir -p "$(dirname "${TARGET}/${f}")"
  cp "${SRC}/${f}" "${TARGET}/${f}"
done < <(list_template_files)
echo "  + .ai-sandbox/"

# <source>:<target>. The shipped deny list lives in template/: the template's
# own .claude/settings.json is looser, for working on the template itself.
for pair in template/.claude/settings.json:.claude/settings.json .mcp.json:.mcp.json; do
  src="${pair%%:*}"
  f="${pair#*:}"
  if [[ ! -e "${TARGET}/${f}" ]]; then
    mkdir -p "$(dirname "${TARGET}/${f}")"
    cp "${SRC}/${src}" "${TARGET}/${f}"
    echo "  + ${f}"
  else
    echo "  = ${f} (kept existing)"
  fi
done

GI="${TARGET}/.gitignore"
touch "${GI}"
for line in "/.ai-sandbox/home/" "/.claude/settings.local.json"; do
  if ! grep -qxF "${line}" "${GI}"; then
    echo "${line}" >> "${GI}"
    echo "  + .gitignore: ${line}"
  fi
done

cat <<EOF

Done. Next steps:
  1. Create ~/.config/ai-sandbox/credentials.env (see README)
  2. Run ./.ai-sandbox/run.sh -- claude
EOF
