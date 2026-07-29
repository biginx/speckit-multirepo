---
description: "Validate or scaffold the multi-repo member configuration"
---

# Initialize Multi-Repo Coordination

Validate the list of member repositories (or scaffold a starter config), so the
other `speckit.multirepo.*` commands can coordinate branches, commits, and the
shared constitution across separate Git repositories.

## User Input

```text
$ARGUMENTS
```

Consider the user input before proceeding (if not empty). If the user asks to
create/scaffold the config, pass `--scaffold`.

## Prerequisites

- Verify Git is available: `git rev-parse --is-inside-work-tree 2>/dev/null`
- The current project must contain a `.specify/` directory (the spec repo).

## Execution

Run the wrapper for your platform:

- **Bash**: `.specify/extensions/multirepo/scripts/bash/multirepo.sh --json init`
- **Bash (scaffold)**: `.specify/extensions/multirepo/scripts/bash/multirepo.sh --json init --scaffold`
- **PowerShell**: `.specify/extensions/multirepo/scripts/powershell/multirepo.ps1 -Json:$false init` (append `--scaffold` to scaffold)

Always pass `--json` first so the output parses reliably.

If validation reports a member with status `error` (path missing or not a Git
repo), tell the user which member is misconfigured and stop — do not attempt
branch/commit operations against an invalid member set.

## Output

JSON `{ ok, summary, repos: [{ id, path, status, detail, branch }] }`.
`status` is `ok` for each valid member, or `error` with a `detail` explaining
why. After a successful validation, tell the user how many member repos are
configured and their current branches.
