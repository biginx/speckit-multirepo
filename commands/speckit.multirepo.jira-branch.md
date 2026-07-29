---
description: "Create a policy-compliant feature branch from a Jira issue and mirror it across repos"
---

# Feature Branch From Jira Issue

Turn a Jira issue into a naming-policy-compliant `<type>/<ticket>-<slug>` branch,
create it in the spec (hub) repo, and mirror it into every member repo.

## User Input

```text
$ARGUMENTS
```

Expected: a Jira issue key (e.g. `PROJ-123`), optionally a `--type` override
(`feature`, `bugfix`, `hotfix`, `release`, `chore`, or an agent prefix like
`claude`). If no key is given, ask the user for one.

## Steps

1. **Fetch the issue.** Use the Atlassian/Jira connector to read the issue for
   the given key. Retrieve its **summary** and its **issue type**. Do not invent
   a summary — if the connector is unavailable, tell the user and ask them to
   supply the summary text, or fall back to a manual branch name.

2. **Choose the branch type** (unless the user passed `--type`):
   - Jira "Bug" -> `bugfix`
   - Jira "Story" / "Task" / "New Feature" -> `feature`
   - anything urgent/hotfix-labelled -> `hotfix`
   - otherwise default to `feature`

3. **Compose the compliant name** with the engine (never hand-format it):
   - Bash: `.specify/extensions/multirepo/scripts/bash/multirepo.sh --json name --type <type> --ticket <KEY> --description "<summary>"`
   - PowerShell: `.specify/extensions/multirepo/scripts/powershell/multirepo.ps1 --json name --type <type> --ticket <KEY> --description "<summary>"`

   Read `name` from the JSON. It will look like `feature/proj-123-add-oauth`.
   The engine lowercases, slugifies, includes the ticket, and enforces the
   `<type>/<description>` rules (no consecutive/leading/trailing separators;
   dots only for `release`).

4. **Create the branch in the hub** using the git extension's exact-name
   override, then run the normal specify flow:
   - Set `GIT_BRANCH_NAME=<name>` in the environment for the specify step so the
     hub branch and the spec folder both carry the ticket, e.g.
     `specs/feature/proj-123-add-oauth/`.

5. **Mirror to member repos** (with policy enforcement on):
   - Bash: `.specify/extensions/multirepo/scripts/bash/multirepo.sh branch --name "<name>" --enforce-naming`

## Notes

- Jira keys are globally unique, so this removes the hub/member feature-number
  collision entirely — you do not also need a `shared/` prefix.
- The branch/commit are local; publishing to remotes stays a manual, user-driven
  step (never pushed automatically).

## Output

Report the composed branch name and the per-repo mirror results
(`created` / `switched` / `error`). If naming validation fails, surface the
reason and stop rather than creating a malformed branch.
