# Multi-Repo Coordination — Spec Kit Extension

Coordinate [Spec Kit](https://github.com/github/spec-kit) spec-driven
development across **several separate Git repositories** (a polyrepo), not just
a monorepo.

Spec Kit is directory-scoped and operates on the repo that holds `.specify/`.
When a feature spans a `backend` repo and a `frontend` repo, you normally have
to create matching branches, keep the constitution in sync, and track status by
hand. This extension automates that from inside the normal Spec Kit workflow.

## What it does

| Command | Purpose |
|---|---|
| `speckit.multirepo.init` | Validate or scaffold the member-repo config |
| `speckit.multirepo.branch` | Create/switch the same feature branch in every member repo |
| `speckit.multirepo.status` | Branch, dirty state, ahead/behind, and spec-alignment per repo |
| `speckit.multirepo.commit` | Coordinated commit across member repos with one message |
| `speckit.multirepo.sync` | Copy the shared constitution into each member repo |

It also wires three lifecycle hooks so coordination happens automatically:

- `before_specify` → mirrors the new feature branch into all member repos
  (runs at priority 20, i.e. **after** the core/git branch is created).
- `after_constitution` → offers to sync the constitution to members.
- `after_implement` → offers a coordinated commit across members.

## Design / safety

- **One engine, thin wrappers.** All logic is in
  `scripts/python/multirepo.py`; the bash and PowerShell scripts just call it,
  so behaviour is identical on every platform. Python 3.9+ and PyYAML (already
  a Spec Kit dependency) are the only requirements.
- **Never pushes by default.** Branch creation and commits are local and
  reversible. Pushing to a remote only happens with an explicit `--push` flag,
  and the hooks never pass it — publishing stays a user-initiated action.
- **No destructive git.** No resets, force-checkouts, or deletions.
- **Fails loudly.** Any member in an `error` state makes the command exit
  non-zero; partial failures are never reported as success.

## Layout

```
multirepo/
├── extension.yml                 # manifest: commands + hooks
├── config-template.yml           # copied to .specify/extensions/multirepo/ on install
├── commands/                     # agent-facing command instructions
│   └── speckit.multirepo.*.md
└── scripts/
    ├── python/multirepo.py       # the engine (all logic)
    ├── bash/multirepo.sh         # wrapper
    └── powershell/multirepo.ps1  # wrapper
```

## Install

From the spec repo (the one with `.specify/`):

```bash
# from a local checkout
specify extension add --dev /path/to/multirepo

# or from a release archive
specify extension add --from https://github.com/your-org/spec-kit-extension-multirepo/archive/refs/tags/v1.0.0.zip

specify extension list
```

Then scaffold and edit the config:

```bash
.specify/extensions/multirepo/scripts/bash/multirepo.sh init --scaffold
$EDITOR .specify/extensions/multirepo/multirepo-config.yml
.specify/extensions/multirepo/scripts/bash/multirepo.sh init   # validate
```

## Config

Lives at `.specify/extensions/multirepo/multirepo-config.yml`. Paths are
relative to the spec repo root:

```yaml
branch:
  base: main
constitution:
  source: .specify/memory/constitution.md
  target: .specify/memory/constitution.md
members:
  - id: backend
    path: ../backend
    remote: git@github.com:your-org/backend.git   # optional; only for --fetch/--push
    role: service
  - id: frontend
    path: ../frontend
    role: web
```

## Typical flow

```bash
# 1. define the feature (branch is mirrored to all repos via the hook)
/speckit.specify Add OAuth login

# 2. check everyone is aligned
.specify/extensions/multirepo/scripts/bash/multirepo.sh status

# 3. plan / tasks / implement as usual, per repo

# 4. commit across repos with one message
.specify/extensions/multirepo/scripts/bash/multirepo.sh commit -m "Add OAuth login"

# push yourself when ready (kept manual on purpose):
#   git -C ../backend push -u origin <branch> ; git -C ../frontend push -u origin <branch>
```

## Branch naming & tracker IDs (Jira)

Branches follow a `<type>/<description>` policy. Valid `type` values are the
purpose prefixes `feature` / `feat` / `bugfix` / `fix` / `hotfix` / `release` /
`chore` and the agent prefixes `ai` / `claude` / `codex` / `copilot` / `cursor`.
Descriptions are lowercase alphanumerics and hyphens (dots allowed only in
`release/` for version numbers), with no consecutive, leading, or trailing
separators. Trunk branches (`main` / `master` / `develop`) carry no prefix.

Compose a compliant name from a tracker ID without hand-formatting:

```bash
multirepo name --type feature --ticket PROJ-123 --description "Add OAuth login"
# -> feature/proj-123-add-oauth-login

multirepo validate feature/new--login    # exit 1: consecutive hyphens
```

Because Jira keys are globally unique, using them as the ticket removes the
hub/member feature-number collision entirely — you don't also need a `shared/`
prefix.

**Driving it from Jira.** The `speckit.multirepo.jira-branch` command reads an
issue via your Atlassian connector, maps its issue type to a branch type
(Bug -> `bugfix`, Story/Task -> `feature`), builds the compliant name, creates
the hub branch (via the git extension's `GIT_BRANCH_NAME` exact-name override so
the spec folder carries the ticket too), and mirrors it across all member repos.

**Wiring into the hub branch directly.** To make Spec Kit itself name the hub
feature after a ticket, set the exact name before `/speckit.specify`:

```bash
GIT_BRANCH_NAME=feature/proj-123-add-oauth   # then run /speckit.specify
```

The mirror carries whatever the hub branch is named into every member, so no
extra step is needed. Set `branch.naming.enforce: true` in the config (or pass
`--enforce-naming`) to make the mirror reject a non-compliant name before it
touches any repo.

## Hybrid mode: members that also run their own Spec Kit

You can run this coordinated hub *and* give each member repo its own independent
Spec Kit workflow (its own `.specify/`, `/speckit.*` commands, specs, and
constitution). Just `specify init` inside each member as well. The extension is
unchanged — it resolves members by path and never inspects their `.specify/`.

Keep one rule so the models don't tangle: **the hub owns cross-cutting features;
each member owns its local features.** Then manage three collisions:

1. **Feature numbering** — hub and members both number `001, 002, …`. Namespace
   the hub's branches so they can't clash: set `branch_prefix: shared` in the
   hub's `git-config.yml`. Hub features become `shared/003-<slug>`, mirrored
   verbatim into members.
2. **Constitution** — a member's own constitution lives at the default path.
   Point the shared sync at a distinct file (`constitution.target:
   .specify/memory/constitution.shared.md`) so it supplements rather than
   overwrites, and have the member's constitution reference it.
3. **Active feature** — Spec Kit tracks the active feature via
   `.specify/feature.json`, not the branch. Run cross-cutting `plan`/`tasks`/
   `implement` in the **hub**; run member-local ones **inside the member**. Don't
   run hub-feature commands from inside a member.

## Scope note

This targets **separate repositories**. If everything lives in one Git repo
with sub-projects (a monorepo), Spec Kit already supports per-subfolder
`.specify/` projects and you likely don't need this — see Spec Kit's monorepo
guide.

## License

MIT
