---
description: "Show branch and working-tree status across member repositories"
---

# Multi-Repo Status

Report each member repository's current branch, whether its working tree is
dirty, how far ahead/behind its upstream it is, and whether it is aligned with
the spec repo's branch. Use this to catch repos that drifted out of sync.

## User Input

```text
$ARGUMENTS
```

## Execution

- **Bash**: `.specify/extensions/multirepo/scripts/bash/multirepo.sh --json status`
- **PowerShell**: `.specify/extensions/multirepo/scripts/powershell/multirepo.ps1 --json status`

Read-only: this command never modifies any repository.

## Output

JSON `{ ok, summary, repos: [{ id, branch, detail, extra: { dirty,
aligned_with_spec, ahead, behind } }] }`. Present a compact per-repo summary.
Call out any member whose `aligned_with_spec` is false or whose tree is `dirty`.
