# AGENTS.md

Instructions for AI coding agents working on {{PROJECT_NAME}} ({{PROJECT_DESC}}). Humans: the same
rules are in `CONTRIBUTING.md`; this file is the short version an agent reads first.

## Commands

The `Makefile` is the interface. Use its targets, not ad-hoc tool invocations, so that what you
run is what CI runs. `make help` lists them all.

| Need | Command |
| :--- | :------ |
| Set up the environment | `make setup` |
| Lint and type-check | `make lint` (`make format` fixes what it can) |
| Unit tests | `make test` |
| Everything CI checks, before every push | `make verify` |
| Record a design decision | `make adr TITLE="Short decision title"` |
| Relock Python requirements after changing them | `make locks` |
| Audit the GitHub workflows | `make lint-workflows` |
| Sections still to be written | `make todo` |

## Definition of done

A change is finished when all of these hold:

1. `make verify` passes locally.
2. New or changed behaviour has a test that fails without the change. A bug fix starts with a test
   that reproduces the bug.
3. The files `docs/documentation-policy.md` names for this kind of change are updated, and
   `CHANGELOG.md` has an entry under `[Unreleased]`.
4. A decision a future reader would ask "why?" about has an ADR in `docs/decisions/`, with the
   alternatives that were rejected and why.
5. Every commit is signed off (`git commit -s`, see the DCO in `CONTRIBUTING.md`).

## Where things live

| What | Where |
| :--- | :---- |
| Components and how they interact | `docs/architecture.md` |
| Public interface: CLI, API, exit codes, network endpoints | `docs/interfaces.md` |
| Threat model (STRIDE) | `docs/security-assessment.md` |
| Decisions and their reasons | `docs/decisions/` |
| Plans and progress | the issue or pull request they belong to |

## Context lives in the repository

The next session, human or agent, starts from what is committed, not from a chat.

- Decisions go into an ADR, not into a chat or a scratch file.
- Work in progress is committed on a branch at the end of every session, with a draft pull request
  whose description says what is done, what is left, and what was learned. Uncommitted work is lost
  work.
- Do not add handoff or notes files to the repository root. If something must be remembered, it
  belongs in one of the places above.

## Boundaries

- Never commit secrets, tokens or credentials (`SECRETS_POLICY.md`). `make lint` scans for them.
- Pin every GitHub Action to a full commit SHA with the version in a comment.
- Ask before anything outward-facing or hard to undo: pushing to `main`, tagging a release,
  publishing a package, changing repository settings (`make rulesets APPLY=1`), deleting branches or data.
- A pull request is merged by a human, after review.
