# Multi-Repo Coordination — Full Guide

A complete, end-to-end reference for the `multirepo` Spec Kit extension: what it
is, how it works, every command, every config option, the branch-naming policy,
hybrid mode, safety guarantees, and troubleshooting. For a quick overview see
[README.md](README.md); this document goes deeper and is organized so you can
jump straight to the section you need.

## Table of contents

1. [Concept](#1-concept)
2. [Install](#2-install)
3. [Configuration reference](#3-configuration-reference)
4. [Commands reference](#4-commands-reference)
5. [Lifecycle hooks](#5-lifecycle-hooks)
6. [Branch naming policy](#6-branch-naming-policy)
7. [Driving branches from Jira](#7-driving-branches-from-jira)
8. [Hybrid mode: members with their own Spec Kit](#8-hybrid-mode-members-with-their-own-spec-kit)
9. [Typical end-to-end flow](#9-typical-end-to-end-flow)
10. [Safety model](#10-safety-model)
11. [JSON output reference](#11-json-output-reference)
12. [Architecture / internals](#12-architecture--internals)
13. [Troubleshooting](#13-troubleshooting)
14. [Scope: when NOT to use this](#14-scope-when-not-to-use-this)

---

## 1. Concept

[Spec Kit](https://github.com/github/spec-kit) is directory-scoped: it operates
on whichever repository holds `.specify/`. When a feature spans multiple
**separate Git repositories** (e.g. `backend` and `frontend`, each its own
clone), plain Spec Kit has no way to keep them in lockstep — you'd otherwise
create matching branches, copy the constitution, and track status by hand,
across every repo, every time.

This extension calls the repo that holds `.specify/` the **spec repo** (or
**hub**), and every other repo listed in its config a **member repo**. It
layers cross-repo coordination on top of the normal Spec Kit workflow:

- mirror the hub's feature branch into every member
- report branch/dirty/ahead-behind status per member
- run one coordinated commit across all members with a shared message
- copy a single shared constitution into every member
- compose and validate policy-compliant branch names, optionally sourced from
  a Jira issue

It does this via **one Python engine** invoked by thin bash/PowerShell
wrappers, so behavior is identical on Linux, macOS, and Windows.

---

## 2. Install

From the spec repo (the one with `.specify/`):

```bash
# from a local checkout
specify extension add --dev /path/to/multirepo

# or from a release archive
specify extension add --from https://github.com/your-org/spec-kit-extension-multirepo/archive/refs/tags/v1.0.0.zip

specify extension list
```

Requirements (declared in `extension.yml`):
- Spec Kit `>=0.8.0`
- `git` on `PATH`
- Python `>=3.9` with `PyYAML` (already a Spec Kit dependency)

Installing copies this extension's files into
`.specify/extensions/multirepo/` inside the spec repo, including
`config-template.yml` (the config scaffold) and the `commands/` and `scripts/`
directories.

### Scaffold and validate the config

```bash
.specify/extensions/multirepo/scripts/bash/multirepo.sh init --scaffold
$EDITOR .specify/extensions/multirepo/multirepo-config.yml
.specify/extensions/multirepo/scripts/bash/multirepo.sh init   # validate
```

On Windows/PowerShell, use `scripts/powershell/multirepo.ps1` instead of the
bash wrapper — every command below has a PowerShell equivalent with the same
subcommand and flags.

`init --scaffold` only writes the file if it doesn't already exist — it never
overwrites an existing config.

---

## 3. Configuration reference

Config lives at `.specify/extensions/multirepo/multirepo-config.yml` inside the
**spec repo**. All paths in it are resolved relative to the spec repo's project
root (the nearest ancestor directory containing `.specify/`).

```yaml
branch:
  base: main               # base branch new feature branches fork from
  naming:
    enforce: false          # true => reject non-compliant branch names before mirroring

constitution:
  source: .specify/memory/constitution.md   # read from the spec repo
  target: .specify/memory/constitution.md   # written into each member repo

members:
  - id: backend             # short label used in output; defaults to the folder name
    path: ../backend        # filesystem path, relative to the spec repo root
    remote: git@github.com:your-org/backend.git   # optional; only used by --fetch/--push
    role: service           # free-form label (service, web, mobile, infra, ...)
  - id: frontend
    path: ../frontend
    role: web
```

| Key | Default | Notes |
|---|---|---|
| `branch.base` | `main` | Can be overridden per-invocation with `--base`. |
| `branch.naming.enforce` | `false` | Also settable per-invocation with `--enforce-naming` (either enables enforcement). |
| `constitution.source` | `.specify/memory/constitution.md` | Read from the spec repo. |
| `constitution.target` | `.specify/memory/constitution.md` | Written inside each member. In hybrid mode, point this at a distinct file — see [§8](#8-hybrid-mode-members-with-their-own-spec-kit). |
| `members[].id` | folder name of `path` | Label shown in all command output. |
| `members[].path` | *(required)* | Relative to the spec repo root, e.g. `../backend`. |
| `members[].remote` | `""` | Only consulted when `--fetch` or `--push` is passed. |
| `members[].role` | `""` | Cosmetic only; shown in `init` output. |

A member missing `path`, or whose `path` doesn't exist, or isn't a Git repo, is
reported with status `error` by `init` (and `skipped` by mutating commands like
`branch`/`commit`, which never touch a non-git directory).

---

## 4. Commands reference

Every command is exposed three ways: as a Spec Kit slash command
(`/speckit.multirepo.<name>`, backed by the matching file in `commands/`), as
the bash wrapper, and as the PowerShell wrapper. All three ultimately invoke
`scripts/python/multirepo.py`. Pass `--json` (global flag, before the
subcommand) for machine-readable output — command instructions to the agent
always do this so results parse reliably.

### `init` — validate or scaffold the member config

```bash
multirepo.sh --json init                # validate existing config
multirepo.sh --json init --scaffold     # write a starter config if none exists
```

Checks every member's `path` exists and is a Git repo. Reports `ok` (with
`role` and current `branch`) or `error` (with a reason) per member. If any
member is `error`, stop before running other commands against that config —
don't attempt branch/commit operations against an invalid member set.

### `branch` — mirror a feature branch across all members

```bash
multirepo.sh --json branch --name "feature/add-oauth"
multirepo.sh --json branch                       # infer name from the spec repo's current branch
multirepo.sh --json branch --name "..." --dry-run
multirepo.sh --json branch --name "..." --fetch  # git fetch origin first (needs remote configured)
multirepo.sh --json branch --name "..." --push   # publish NEW branches to origin
multirepo.sh --json branch --name "..." --enforce-naming
multirepo.sh --json branch --name "..." --base develop
```

Name resolution: an explicit `--name` wins; otherwise the engine uses the spec
repo's current branch. Fails with an error result if neither is available.

For each member, per repo:
1. Not a git repo → `skipped`.
2. Local branch already exists → checks it out → `switched`.
3. Remote branch exists (no local) → creates a local branch tracking
   `origin/<name>` → `created`.
4. Neither exists → branches from the resolved base (`local <base>` if it
   exists locally, else `origin/<base>`, else the literal name so git surfaces
   a clear error) → `created`. If `--push` and the member has a `remote`
   configured, also pushes with `-u origin <name>`, appending `(pushed)` or
   `(push failed: ...)` to the detail.

`--dry-run` short-circuits before any of steps 2–4 mutate anything, reporting
`exists` (would switch/track) or `created` (would branch from `<base>`).

`--enforce-naming` (or `branch.naming.enforce: true` in config) validates
`name` against the [branch naming policy](#6-branch-naming-policy) up front and
refuses to touch any repo if it fails.

**Never pass `--push` from the automatic `before_specify` hook** — hooks must
never publish to a remote on their own; that stays a user-initiated action.

### `status` — read-only cross-repo report

```bash
multirepo.sh --json status
```

For each member: current branch, dirty/clean working tree, ahead/behind count
vs. its upstream (via `@{upstream}`, omitted if no upstream is configured), and
whether its branch matches the spec repo's current branch
(`aligned_with_spec`). Never modifies any repository. Use this to catch repos
that drifted — call out any member that's `dirty` or not `aligned_with_spec`.

### `commit` — coordinated commit across members

```bash
multirepo.sh --json commit --message "Add OAuth login"
multirepo.sh --json commit -m "..." --dry-run
multirepo.sh --json commit -m "..." --allow-empty
multirepo.sh --json commit -m "..." --push
```

For each member with a dirty working tree: `git add -A` then
`git commit -m "<message>"` with the **same message** in every repo. A clean
member is `skipped` (no changes) unless `--allow-empty` is set, in which case
an empty commit is created anyway. `--message`/`-m` is required (errors
otherwise). `--push` runs a plain `git push` after a successful commit, per
member that has a `remote` configured — off by default, never passed by the
`after_implement` hook.

### `sync-constitution` — propagate the shared constitution

```bash
multirepo.sh --json sync-constitution
multirepo.sh --json sync-constitution --dry-run
```

Copies `constitution.source` (from the spec repo) to `constitution.target`
inside every member (creating parent directories as needed). This is a plain
file copy — it does **not** commit or push. Follow up with `commit` if you
want the synced file committed.

### `name` — compose a policy-compliant branch name

```bash
multirepo.sh name --type feature --description "Add OAuth login"
# -> feature/add-oauth-login

multirepo.sh --json name --type feature --ticket PROJ-123 --description "Add OAuth login"
# -> {"ok": true, "name": "feature/proj-123-add-oauth-login", "type": "feature", "ticket": "PROJ-123"}

multirepo.sh name --type feature --description "..." --max-words 3
```

`--type`/`-t` is required and must be one of the [allowed types](#6-branch-naming-policy).
`--ticket` (e.g. a Jira key) is normalized and placed first in the description.
`--max-words` caps the slugified description to N words. This never touches
git — it only prints/returns the composed name, so an agent can use it before
deciding to create anything.

### `validate` — check a branch name against the policy

```bash
multirepo.sh validate feature/new--login
# ✗ feature/new--login  description 'new--login' must be lowercase alphanumerics/hyphens with no consecutive/leading/trailing separators
# exit code 1

multirepo.sh --json validate main
# {"ok": true, "branch": "main", "reason": "trunk branch (no prefix required)"}
```

Exit code is `0` if valid, `1` if not — usable directly in shell conditionals
or CI checks.

---

## 5. Lifecycle hooks

`extension.yml` registers three hooks so coordination happens automatically as
part of the normal `/speckit.*` flow:

| Hook | Command | Priority | Optional? | Effect |
|---|---|---|---|---|
| `before_specify` | `speckit.multirepo.branch` | 20 | No | Runs **after** the core git extension creates the branch in the spec repo (that extension registers at the default priority 10), then mirrors that exact branch name into every member. |
| `after_constitution` | `speckit.multirepo.sync` | 20 | Yes (prompted) | After the constitution is written/updated, asks "Sync the updated constitution into all member repos?" |
| `after_implement` | `speckit.multirepo.commit` | 30 | Yes (prompted) | After implementation, asks "Commit outstanding changes across all member repos?" |

Higher priority numbers run later within the same hook point. None of the
hooks ever pass `--push` — publishing is always a separate, manual,
user-initiated step (see [§10](#10-safety-model)).

---

## 6. Branch naming policy

Branches follow `<type>/<description>`:

- **Purpose types**: `feature`, `feat`, `bugfix`, `fix`, `hotfix`, `release`, `chore`
- **Agent types**: `ai`, `claude`, `codex`, `copilot`, `cursor` (for
  agent-generated branches)
- **Trunk branches** `main`, `master`, `develop` carry no prefix and are exempt
  from the whole policy.

`description` rules:
- lowercase alphanumerics and hyphens only
- dots (`.`) are allowed **only** for `release/` branches, for version numbers
  (e.g. `release/2.1.0`)
- no consecutive, leading, or trailing separators (`--`, leading/trailing `-`
  or `.` are all rejected)

Composing a name by hand and getting these rules right is easy to get wrong —
always compose via `multirepo name`/`build_branch_name` rather than
string-formatting it yourself. A ticket ID (e.g. a Jira key) passed via
`--ticket` is normalized and placed first: `feature --ticket PROJ-123
--description "Add OAuth login"` → `feature/proj-123-add-oauth-login`.

Because Jira keys are globally unique, using one as the ticket removes the
hub/member feature-number collision problem entirely (see [§8](#8-hybrid-mode-members-with-their-own-spec-kit))
— you don't also need a `shared/` prefix in that case.

Enforcement is opt-in: pass `--enforce-naming` to `branch`, or set
`branch.naming.enforce: true` in the config, to make the mirror step reject a
non-compliant name **before** it touches any repo.

---

## 7. Driving branches from Jira

`speckit.multirepo.jira-branch` turns a Jira issue into a compliant branch and
mirrors it everywhere in one step:

1. **Fetch the issue** via the Atlassian/Jira connector — retrieves its
   summary and issue type. If the connector is unavailable, the agent must ask
   for the summary manually rather than invent one.
2. **Choose the branch type** (unless `--type` is passed explicitly):
   - Jira `Bug` → `bugfix`
   - Jira `Story`/`Task`/`New Feature` → `feature`
   - anything urgent/hotfix-labelled → `hotfix`
   - otherwise → `feature`
3. **Compose the name** via the engine (`multirepo --json name --type <type>
   --ticket <KEY> --description "<summary>"`), never hand-formatted.
4. **Create the hub branch** using the git extension's `GIT_BRANCH_NAME`
   exact-name override (set before `/speckit.specify` runs) so the spec folder
   also carries the ticket, e.g. `specs/feature/proj-123-add-oauth/`.
5. **Mirror to members** with `branch --name "<name>" --enforce-naming`.

To do step 4 directly without going through Jira:

```bash
GIT_BRANCH_NAME=feature/proj-123-add-oauth   # then run /speckit.specify
```

The mirror hook then carries whatever name the hub branch got into every
member automatically.

---

## 8. Hybrid mode: members with their own Spec Kit

You can run this coordinated hub *and* let each member repo run its own,
fully independent Spec Kit setup (its own `.specify/`, its own `/speckit.*`
commands, specs, and constitution — just `specify init` inside each member
too). The extension doesn't need to change for this: it resolves members
purely by `path` and never inspects a member's `.specify/`.

One rule keeps the two models from tangling: **the hub owns cross-cutting
features; each member owns its local ones.** Concretely, manage three
collisions:

1. **Feature numbering.** Hub and members both number features `001, 002, ...`
   independently, so they can clash. Namespace the hub's branches: set
   `branch_prefix: shared` in the hub's `.specify/extensions/git/git-config.yml`
   so hub features become `shared/003-<slug>`, mirrored verbatim into members.
   (Using a Jira ticket as the description, per [§7](#7-driving-branches-from-jira),
   sidesteps this collision entirely since ticket keys are globally unique.)
2. **Constitution.** A member's own constitution lives at the default
   `.specify/memory/constitution.md`. Point the shared sync at a **distinct**
   file so it supplements instead of overwriting:
   ```yaml
   constitution:
     target: .specify/memory/constitution.shared.md
   ```
   Then have the member's own constitution reference that shared file.
3. **Active feature.** Spec Kit tracks the active feature via
   `.specify/feature.json`, not the branch. Run cross-cutting
   `plan`/`tasks`/`implement` **in the hub**; run member-local ones **inside
   the member**. Never run hub-feature commands from inside a member repo.

---

## 9. Typical end-to-end flow

```bash
# 1. Define the feature in the hub; the before_specify hook mirrors the
#    branch into every member automatically.
/speckit.specify Add OAuth login

# 2. Confirm everyone is aligned before doing per-repo work.
.specify/extensions/multirepo/scripts/bash/multirepo.sh status

# 3. Plan / tasks / implement as usual, per repo (hub for cross-cutting work,
#    each member for its own local work in hybrid mode).

# 4. Commit across all repos with one shared message.
.specify/extensions/multirepo/scripts/bash/multirepo.sh commit -m "Add OAuth login"

# 5. Push yourself when ready — always a manual, explicit step:
git -C ../backend push -u origin <branch>
git -C ../frontend push -u origin <branch>
```

If the constitution changed along the way, run (or accept the
`after_constitution` prompt for) `speckit.multirepo.sync` to propagate it, then
`commit` again to capture that change.

---

## 10. Safety model

These are invariants of the engine, not just current defaults — treat them as
constraints when changing the code:

- **Never pushes by default.** Branch creation and commits are local and
  reversible. Pushing only happens with an explicit `--push` flag from the
  user; none of the three hooks ever pass it, so an automatic hook can never
  publish anything on its own.
- **No destructive git.** No resets, force-checkouts, or deletions anywhere in
  the engine — `branch` only ever creates/switches, `commit` only ever
  adds/commits.
- **Fails loudly.** Any member ending in an `error` status makes the whole
  command exit non-zero (`emit()` in the engine sets this centrally). Partial
  failure is never reported as overall success — always check `ok`/exit code,
  not just that the command ran.
- **Non-git members are skipped, not errored**, for mutating commands
  (`branch`/`commit`), since attempting git operations against a non-repo
  would be meaningless; `init` still reports these as `error` since it's a
  configuration problem.

---

## 11. JSON output reference

Every command's `--json` output shares a shape via the engine's
`RepoResult`/`emit()`:

```json
{
  "summary": "human-readable one-line summary",
  "ok": true,
  "repos": [
    {
      "id": "backend",
      "path": "/abs/path/to/backend",
      "status": "ok",
      "detail": "",
      "branch": "feature/add-oauth-login",
      "extra": {}
    }
  ]
}
```

`status` values vary by command:

| Command | Possible `status` values |
|---|---|
| `init` | `ok`, `error` |
| `branch` | `created`, `switched`, `exists` (dry-run only), `skipped`, `error` |
| `status` | `ok`, `error` |
| `commit` | `ok`, `skipped`, `error` |
| `sync-constitution` | `ok`, `error` |

`status`'s `extra` field additionally carries `dirty` (bool),
`aligned_with_spec` (bool), `ahead`/`behind` (int or `null` if no upstream).

`ok` at the top level is `false` if **any** repo's `status` is `error` — always
gate on this rather than assuming a zero exit code from the wrapper means full
success across every member.

---

## 12. Architecture / internals

See [README.md's Layout section](README.md#layout) for the file tree. Briefly:

- `scripts/python/multirepo.py` is the entire engine — config resolution, git
  helpers, the branch-naming policy, and all seven subcommands
  (`init`/`branch`/`status`/`commit`/`sync-constitution`/`name`/`validate`).
- `scripts/bash/multirepo.sh` and `scripts/powershell/multirepo.ps1` are pure
  argument-forwarders to that engine; they contain no independent logic and
  should stay that way.
- `commands/speckit.multirepo.*.md` are the Markdown instructions an agent
  reads when a user invokes the corresponding `/speckit.multirepo.*` slash
  command — they describe *when* to run the underlying subcommand, with what
  flags, and how to summarize its JSON output back to the user.
- `extension.yml` is the manifest Spec Kit reads to register the commands,
  the config template, and the three lifecycle hooks.
- `config-template.yml` is scaffolded into a consumer's spec repo the first
  time `init --scaffold` runs there.

---

## 13. Troubleshooting

- **`multirepo config not found at ...`** — run `init --scaffold`, edit the
  generated file, then re-run `init` to validate.
- **A member reports `error: path does not exist`** — fix `members[].path` in
  the config; it's resolved relative to the spec repo's project root (the
  nearest ancestor containing `.specify/`), not the current working directory.
- **A member reports `error: not a git repository`** — the path exists but
  isn't a Git working tree; `git init` it or fix the path.
- **`branch` reports a member as `skipped`** — that member isn't a Git repo;
  it's intentionally not treated as a hard failure for mutating commands.
- **Branch name rejected under `--enforce-naming`** — run
  `multirepo validate <name>` to see the exact reason, then fix it or compose
  a fresh name with `multirepo name --type ... --description ...` rather than
  hand-editing it.
- **`ahead`/`behind` come back `null`** in `status` — the member's current
  branch has no configured upstream (`@{upstream}` lookup failed); this is
  normal for a freshly created local branch that hasn't been pushed yet.
- **Wrapper says `engine not found`** — the extension wasn't installed
  correctly, or you're invoking the wrapper from outside its own directory;
  check `.specify/extensions/multirepo/scripts/` exists with `python/multirepo.py`
  alongside it.

---

## 14. Scope: when NOT to use this

This targets **genuinely separate repositories**. If everything already lives
in one Git repo with sub-projects (a monorepo), Spec Kit already supports
per-subfolder `.specify/` projects natively — see Spec Kit's own monorepo
guide instead of reaching for this extension.
