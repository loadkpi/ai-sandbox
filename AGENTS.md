# AGENTS.md

This repo is a **template**. `install.sh` vendors three things into other
projects: `.ai-sandbox/`, `template/.claude/settings.json` (as
`.claude/settings.json`) and `.mcp.json`. Those are the **shipped** files: a
change to them reaches every project on its next install. Everything else
(`docs/`, `test/`, this file) stays here.

## Shipped files

- The shipped set is the `git ls-files .ai-sandbox` allow-list (ADR-014): a
  new file under `.ai-sandbox/` ships once it is `git add`ed.
- The shipped deny list is `template/.claude/settings.json` (ADR-013). The
  root `.claude/settings.json` is this repo's own settings: the same list with
  `.ai-sandbox/` edits and `docker` allowed for template work (ADR-016). A new
  deny goes into both; `test/install.test.sh` checks they stay in step.
- Inside the sandbox, `run.sh` mounts the shipped files read-only. Edits to
  them happen on the host.

## `.ai-sandbox/home/`

The user's live sandbox state: agent logins, Codex memories, history. Leave
it untouched, reads included. Experiments and tests build their own throwaway
copy in a temp dir, the way `test/install.test.sh` does.

## Changing behaviour

- Each behaviour change updates its ADR in `docs/DECISIONS.md` (or adds one
  from the template at the end), plus `docs/ARCHITECTURE.md` and
  `docs/THREAT-MODEL.md` where they describe it. Docs are in English.
- State protections at the layer that enforces them. Network filtering is
  L7, at the tool-call level; only `offline` (`--network=none`) is hard
  isolation (ADR-009, roadmap NET-01).

## Done

- Every `test/*.test.sh` ends with `failed: 0`. Run them with
  `for t in test/*.test.sh; do bash "$t"; done`; Docker is not needed.
- A fix ships with a test that goes red on the old code. Tests copy what they
  exercise into `mktemp -d` and report through the `ok`/`bad` helpers.
