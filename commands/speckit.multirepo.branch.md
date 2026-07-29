---
description: "Mirror a feature branch across all member repositories"
---

# Mirror Feature Branch Across Repos

Create (or switch to) the same feature branch in every member repository, so a
feature that spans separate repos shares one branch name. This is the core
coordination step that plain Spec Kit leaves manual.

## User Input

```text
$ARGUMENTS
```

## When This Runs

- As a **hook** on `before_specify` (priority 20): the core/git extension first
  creates the feature branch in the spec repo, then this command reads that
  branch name and mirrors it into each member repo.
- **Manually**, when the user wants to align branches without re-running specify.

## Branch Name Resolution

1. If the user (or hook) supplied an explicit name, pass `--name "<branch>"`.
2. Otherwise omit `--name`; the engine uses the spec repo's **current branch**.

The base branch comes from `branch.base` in `multirepo-config.yml` (default
`main`) unless overridden with `--base`.

## Prerequisites

- Verify Git is available.
- If a member is not a Git repo, it is reported as `skipped`, not failed.

## Execution

- **Bash**: `.specify/extensions/multirepo/scripts/bash/multirepo.sh --json branch --name "<branch>"`
- **Bash (infer name)**: `.specify/extensions/multirepo/scripts/bash/multirepo.sh --json branch`
- **PowerShell**: `.specify/extensions/multirepo/scripts/powershell/multirepo.ps1 --json branch --name "<branch>"`

Optional flags:
- `--dry-run` — preview without changing any repo.
- `--fetch` — `git fetch origin` in each member first (needs a configured remote).
- `--push` — publish new branches to origin. **Off by default.** Only pass this
  if the user has explicitly asked to push; pushing publishes to a remote.

**IMPORTANT**
- Run this once per feature.
- Do **not** pass `--push` on the automatic `before_specify` hook — a hook must
  never publish to a remote on its own. Publishing is a user-initiated action.

## Output

JSON `{ ok, summary, repos: [{ id, status, branch, detail }] }` where `status`
is `created`, `switched`, `exists`, `skipped`, or `error`. Report per-repo
results to the user. If any repo is `error`, surface it clearly and let the user
decide before proceeding.
