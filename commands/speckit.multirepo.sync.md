---
description: "Sync the shared constitution into every member repository"
---

# Sync Shared Constitution

Copy the spec repo's constitution into each member repository at the configured
target path. Spec Kit has no built-in inheritance, so this keeps a single
constitution as the source of truth across separate repos.

## User Input

```text
$ARGUMENTS
```

## Source and Target

Read `constitution.source` and `constitution.target` from
`multirepo-config.yml` (both default to `.specify/memory/constitution.md`). The
source is read from the spec repo; the target is written inside each member repo.

## Execution

- **Bash**: `.specify/extensions/multirepo/scripts/bash/multirepo.sh --json sync-constitution`
- **PowerShell**: `.specify/extensions/multirepo/scripts/powershell/multirepo.ps1 --json sync-constitution`

Optional: `--dry-run` to preview which files would be written.

This copies files locally only; it does not commit or push. Follow up with
`speckit.multirepo.commit` if the user wants the synced constitution committed.

## Output

JSON `{ ok, summary, repos: [{ id, path, status, detail }] }`. Report which
member repos received the updated constitution.
