---
description: "Coordinated commit across all member repositories"
---

# Coordinated Multi-Repo Commit

Stage and commit outstanding changes in each member repository that has changes,
using one shared commit message. Repos with no changes are skipped.

## User Input

```text
$ARGUMENTS
```

The user input is the commit message. If empty, ask the user for one (or, when
running as the `after_implement` hook, generate a concise message describing the
change).

## Execution

- **Bash**: `.specify/extensions/multirepo/scripts/bash/multirepo.sh --json commit --message "<message>"`
- **PowerShell**: `.specify/extensions/multirepo/scripts/powershell/multirepo.ps1 --json commit --message "<message>"`

Optional flags:
- `--dry-run` — show what would be committed without committing.
- `--allow-empty` — create a commit even where there are no changes.
- `--push` — push after committing. **Off by default.** Only pass when the user
  explicitly asks to push; pushing publishes to a remote.

**IMPORTANT**: Never pass `--push` from an automatic hook. Commits are local and
reversible; pushing is a user-initiated action.

## Output

JSON `{ ok, summary, repos: [{ id, status, branch, detail }] }` where `status`
is `ok`, `skipped` (no changes), or `error`. Report which repos were committed
and which were skipped.
