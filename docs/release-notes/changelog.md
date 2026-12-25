# Release Notes & Changelog

All notable changes to this project are documented here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres
to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

Because this is a scaffolder, "changed" means *a repository generated after this release differs from
one generated before it*. A generated repository is a copy taken at a point in time; to pull a later
fix into one you already have, re-run `make new TARGET=<that-repo>` — existing files are never
overwritten.

## [Unreleased]

### Security

- **The release build can no longer sign or publish.** `release.yml` built, tested and signed in one
  job, so every dependency ran next to `contents: write` and the Sigstore identity. `build` now has a
  read-only token, and a separate `release` job signs its output without checking out the repository.
- **No dependency cache in the release build** (python, node): any workflow on main could have
  written what it restored.
- **A tag that is not on `main` does not release.**
- **SLSA build provenance** for everything `release.yml` publishes, in public repositories.
- **Dependabot waits seven days** before proposing a new version. Security updates do not wait.
- **`pypa/gh-action-pypi-publish` 1.14.2 → 1.14.3**, which fixes GHSA-5xjx-3w67-w9x9.
- **Everything `pip` installs in a workflow is locked with hashes**: the Python profile's environment
  (`requirements/`), the documentation toolchain, and each tool under `.github/requirements/`.
- **The TestPyPI smoke test no longer resolves dependencies from TestPyPI**, where anyone could
  register one with a higher version.
- **harden-runner**, in audit mode, on the jobs that build the release, sign or publish.

### Added

- **`zizmor.yml`**: static analysis of the workflows on every pull request, and `make lint-workflows`.
  This repository's CI runs it on what every profile generates.
- **`make rulesets`**: GitHub rulesets for `main` and `v*` tags. Shows the change; `APPLY=1` makes it.
- **`make locks`**, and `make update-locks` for the locks the template ships.
- **`mutation`** (python): weekly mutation testing with a score floor.
- **`clusterfuzzlite`** (python): coverage-guided fuzzing with Atheris.
- **`verify-release` checks the build provenance** of every asset whose workflow attested it.

### Changed

- **Python: `make setup` and CI install from `requirements/dev.txt`.** After changing a dependency in
  `pyproject.toml`, run `make locks`; `pip check` fails until you do.
- The test suite scaffolds in parallel: about 16 seconds instead of 100, on 12 cores.

### Fixed

- **Publishing and packaging no longer wait 45 minutes and fail.** `release-wait.sh` never recognised a
  release with more than one asset, so the package, registry and rebuild workflows timed out. In a
  repository generated with 0.2.0, copy the new `scripts/release-wait.sh`.
- **Private repositories**: dependency review, CodeQL and Scorecard need GitHub Advanced Security or a
  public repository, and failed on every run. They are now skipped there, and `make rulesets` does not
  require CodeQL.
- A compiled `sbom.cpython-315.pyc` was tracked, and copied into generated repositories.

## [0.2.0] - 2026-12-09

### Added

- **`AGENTS.md` and `CLAUDE.md` in every generated repository.** The instructions an AI coding agent
  reads first: the `make` targets to use, a definition of done tied to `docs/documentation-policy.md`
  and ADRs, the rule that context lives in the repository (ADRs, draft pull requests) rather than in
  a chat, and what to ask before doing. `CLAUDE.md` only imports `AGENTS.md`, so there is one source.
- **Modules: choose what a repository includes.** Everything beyond the core is now a module under
  `template/features/`, selected at scaffold time from a preset (`minimal`, `standard`, `full` — the
  default), adjusted with `--with`/`--without`, chosen exactly with `--features`, or picked from a
  checklist (`whiptail`, or a numbered list without it). `make add TARGET=<dir> FEATURE=<name>` adds
  one to a repository scaffolded earlier, writing only its files. The selection is recorded in
  `answers.env`. A module owns its files outright; one that extends a file it does not own does so
  with a `<path>.append` block added once under `# Module: <name>`. See `docs/modules.md`.
- **`sbom`: one CycloneDX SBOM per release artifact, read from the artifact.** The single `sbom.json`
  that `cdxgen` produced from the checkout described the CI runner's environment rather than any
  artifact; TransparentTorProxy found this out the hard way. `scripts/sbom.py` reads each artifact's
  own declarations — `Requires-Dist`, `package.json`, `Cargo.toml`, `Depends`, `Requires`,
  `.PKGINFO` — and for Rust lists every crate compiled into a binary with its checksum and licence.
  Deterministic, schema-validated strictly, checksummed and signed with the artifact.
- **`verify-release`: check what users download, after every release and weekly.** Every asset must
  carry a Sigstore signature from one of this repository's workflows *at that tag*, `SHA256SUMS`
  must hold, and each publishing module's hook confirms its registry serves the signed bytes.
- **`reproducible`**: builds twice from two copies of the tree on every pull request, and on each tag
  rebuilds independently and requires the published `SHA256SUMS`.
- **`publish-pypi`, `publish-npm`, `publish-crates`**: Trusted Publishing of the signed artifacts
  downloaded from the release, never a rebuild — TestPyPI and an installed smoke test before PyPI;
  for crates.io, which can only publish from source, a byte-for-byte comparison with the signed
  `.crate` first.
- **`pkg-deb`, `pkg-rpm`, `pkg-arch`, `pkg-flatpak`**: one workflow per format that builds the
  package, installs and runs it in a clean container of its distribution, writes its SBOM, signs it
  with its own identity, and attaches it to the release. Working for Rust (`cargo-deb`,
  `cargo-generate-rpm`, `makepkg`, `flatpak-builder`); a skeleton that refuses to build until filled
  in for the other profiles.

### Fixed

- **The DCO check failed every Dependabot pull request** and every pull request updated with
  GitHub's *Update branch* button. Bot commits and merge commits are now skipped, as the probot DCO
  app does: a bot asserts no authorship, and a merge commit is authored by the contributor but never
  signed off.
- **Dependabot's CodeQL bumps failed every time.** CodeQL refuses to analyze with a version different
  from the one that initialised, and Dependabot opened one pull request per action. All actions now
  move in one grouped pull request.
- **A generated repository failed its own `make lint`** when `markdownlint` was installed: a fresh
  scaffold reported 112 errors. 103 were MD060 (table pipes not aligned by hand), now disabled with
  MD046, which misreads MkDocs Material tabbed blocks as indented code; the other 9 were real and are
  fixed in `CONTRIBUTING.md`, `README.md` and `docs/interfaces.md`.
- **A generated Rust repository failed `make lint`** on Rust 1.100, whose clippy adds
  `assert_is_empty`: the version check in `src/lib.rs` now uses `assert_ne!`.

### Changed

- **Renamed to OpenSSFTemplate** (was TemplateRepository). GitHub redirects the old URL until a
  repository takes the old name; the documentation moves to
  <https://onyks-os.github.io/openssf-template/>.
- **`release.yml` checks the tag and tests the tree it ships.** It fails when the tag disagrees with
  the manifest's version, runs `make lint test` on the tagged tree, publishes whatever `make
  release-artifacts` leaves in `dist/`, takes the release body from the CHANGELOG section instead
  of GitHub's generated notes, and marks `v1.2.0-rc.1`-style tags as pre-releases.
- **`make release-artifacts` is the release's single entry point.** It rebuilds `dist/` from empty,
  fails when a declared artifact (`RELEASE_EXPECT`) is missing, and writes `SHA256SUMS` from a sorted
  file list. `SOURCE_DATE_EPOCH` is taken from the commit for every build. New targets: `version`,
  `release-notes`.
- **The Rust build fails instead of skipping.** `lang-build` no longer swallows a failed `cargo
  package` or a binary it could not copy, and builds with `--locked`.
- **Node compiles into `lib/`**, so `dist/` holds release artifacts only. Before, every compiled `.js`
  and `.map` file was attached to the GitHub Release and signed as an artifact of its own.
- **Moved into modules:** the MkDocs site (`mkdocs`), `CITATION.cff` (`citation`), `.codacy.yml`
  (`codacy`), `FUNDING.yml` (`funding`), and the stale workflow (`stale`). The `full` preset writes
  all of them, as before. Without `mkdocs`, `DOCS_URL` points at the README, and the audit accepts
  the README's Quick Start and `make setup` as the corresponding evidence.
- **Python: `make coverage` enforces a coverage floor** (`COV_FAIL_UNDER`, default 90) and CI runs
  `make coverage` instead of its own `pytest` line, so a local run and CI cannot disagree about what
  "covered enough" means.

## [0.1.0] - 2026-09-11

### Added

- **A published documentation site** (`mkdocs.yml`, `docs/index.md`, `make docs-build`). The
  scaffolder rendered a Diátaxis-structured MkDocs site into every repository it generated but had
  none of its own, so its reference pages were readable only as raw Markdown on GitHub. The site is
  built from `docs/` itself rather than from a copy, so the pages a reader sees are the files a
  contributor edits, and it publishes to <https://onyks-os.github.io/template-repository/>.
- **A `Documentation` workflow.** The site is published from a separate repository holding built
  output, where nothing fails when a link rots; `mkdocs build --strict` and a `docs-sync` diff now
  gate that here, in the repository that owns the sources.
- **A `Publish Documentation` workflow.** The built site is pushed to
  `onyks-os.github.io/template-repository` when a release is published, from the
  released tag, so what is published is by construction a released version.
- **Workflow-safety checks in `scripts/openssf-audit.sh`.** The audit now reads workflows instead of
  only checking that they exist: it reports Dangerous-Workflow (`pull_request_target` combined with a
  checkout of the pull request's own code), script injection of untrusted context into `run:` blocks,
  missing top-level `permissions:`, and actions pinned to a movable tag instead of a commit SHA.
  `pull_request_target` *without* an untrusted checkout is reported as needing a human decision rather
  than passed or failed.
- **`scripts/pin-actions.sh`** — refreshes the action pins under `template/`, which Dependabot cannot
  reach. `--check` reports staleness without writing; the default stays within the current major.
- **A test suite for the template itself** (`tests/run-tests.sh`, `make test`). It scaffolds every
  profile into a throwaway directory and asserts on the result: nothing unrendered, zero missing audit
  criteria, `answers.env` replays byte-identically, the write modes behave as documented, and the
  workflow-safety checks fire on a deliberately dangerous fixture.
- **CI for this repository** — `make check`, the test suite, a self-audit, and CodeQL's `actions` pack
  over the workflows.
- **Governance for this repository**: `CONTRIBUTING.md`, `SECURITY.md`, `CODE_OF_CONDUCT.md`,
  `GOVERNANCE.md`, `MAINTAINERS.md`, this changelog, issue and pull request templates, `CODEOWNERS`
  routing `scripts/` and both workflow trees.
- **Security documentation for this repository**: `docs/security-assessment.md` (STRIDE, with the
  `pull_request_target` escalation path written out), `SAST_POLICY.md`, `DYNAMIC_ANALYSIS_POLICY.md`,
  and `docs/interfaces.md` as the flag-and-target reference.
- **OpenSSF Scorecard runs against this repository**, not only in what it generates.
- The audit no longer fails `static_analysis` when there is no `codeql.yml`. CodeQL runs either from
  a workflow or from GitHub's default setup — a repository setting with no file to find, and one that
  *blocks* an advanced workflow from uploading its SARIF. A missing file is not evidence of missing
  analysis, so it goes to the human bucket. The workflow shipped in `template/` now carries a comment
  explaining how to resolve that conflict when a generated repository hits it.
- **A YAML check in the test suite**: every shipped `.yml` must parse as exactly one document.

### Changed

- **Every action in every shipped workflow is now pinned to a commit SHA**, with the version in a
  trailing comment. Previously they were pinned to tags (`actions/checkout@v4`), which
  `template/common/CONTRIBUTING.md` already told contributors never to do, and which costs a
  generated repository its OpenSSF Scorecard Pinned-Dependencies score.
- `dtolnay/rust-toolchain` is pinned by SHA with an explicit `toolchain:` input. The action selects
  its toolchain from the branch name, so pinning it without that input would have silently changed
  which Rust version the generated workflows install.
- The Actions security section of `template/common/CONTRIBUTING.md` now gives the three safe patterns
  for posting a privileged comment on a pull request, instead of only saying to avoid
  `pull_request_target`.
- **The node profile's dev dependencies are on their current majors** — eslint 9→10, vitest 2→5 with
  its coverage plugin, fast-check 3→4, `@types/node` 22→24, TypeScript 5→6. Decided by running the
  toolchain rather than by reading release notes: TypeScript **7** was tried and rejected, because
  `typescript-eslint@8` — the latest — caps its peer at `<6.1.0`, so linting breaks entirely. TS 6 is
  the highest version the ecosystem currently supports.
- **Every first-party action is on its current major.** The template shipped `actions/checkout@v4`,
  `setup-python@v5`, `upload-artifact@v4`, and `stale@v9` — two and three majors behind — so every
  repository scaffolded from it started out of date. All seven majors involved are Node 20 → Node 24
  runtime changes with no input changes; they require Actions Runner 2.327.1, which GitHub-hosted
  runners already meet. `CONTRIBUTING.md` notes the self-hosted caveat.
- `scripts/pin-actions.sh` picked up `sigstore/gh-action-sigstore-python` sitting five minor versions
  behind on first run; the shipped release workflows now pin v3.5.0.

- `scripts/pin-actions.sh --verify` asserts every pinned SHA names a commit that actually exists, in
  every workflow including this repository's own. Exposed as `make verify-pins`.
- A CI job that scaffolds a repository and runs its real toolchain — `npm install && npm run lint &&
  npm run typecheck && npm test`, the python equivalent through ruff, mypy and pytest, and
  `cargo fmt --check && cargo clippy -D warnings && cargo test`. `make test` stays offline and fast;
  this is where the defects inspection cannot see get caught.

### Fixed

- **`dependency-review.yml` shipped a feature that could not work.** It set
  `comment-summary-in-pr: on-failure` while declaring only `contents: read`, so the comment was never
  posted — and on a fork's pull request the `pull_request` trigger cannot grant the write permission
  it needs regardless. The visible fix for that is to switch the trigger to `pull_request_target`,
  which is exactly the Dangerous-Workflow trap. The option is gone, the findings go to the job summary,
  and the file explains why.
- **The audit's documentation-debt scan reported zero on any repository with nothing committed.** It
  used `git grep`, which only sees tracked files, so a repository scaffolded minutes earlier — the
  case the audit exists for — always looked clean. It now passes `--untracked`.
- The debt scan no longer reports the scaffolder's own sources as unrendered placeholders when the
  audit is run against this repository.
- **Every generated `mkdocs.yml` was invalid YAML.** `site_description: {{PROJECT_DESC}}` was
  unquoted, and the default description is `TODO: describe <project>` — an unquoted YAML value
  containing `": "` is a syntax error, not a string. The shipped docs workflow runs
  `mkdocs build --strict`, so the Documentation job failed on day one in every repository scaffolded
  from any profile. Every other structured file already quoted the value; only this one did not.
- **A freshly scaffolded node repository could not pass its own `npm run lint`.** `prettier --check .`
  claimed every Markdown file, `mkdocs.yml`, and the workflow YAML — files that markdownlint and the
  docs toolchain already own — so `make lint` and the CI lint job failed before a line was written.
  Prettier now has an explicit scope, with a `.prettierignore` as the backstop for editors.
- **`tsconfig.json` relied on implicit `@types` inclusion.** TypeScript 6 stopped including every
  package in `node_modules/@types` automatically, so `process` and `import.meta.url` became
  unresolved and typescript-eslint's no-unsafe-* rules fired on top. `"types": ["node"]` is now
  declared, which is what the configuration meant all along.
- **A freshly scaffolded python repository could not pass `ruff check`.** `fuzzing/fuzz_target.py`
  used `try`/`except SystemExit`/`pass`, which trips SIM105 — a rule the template's own ruff config
  deliberately selects. Found the first time CI ran the generated repository's real toolchain.
- **`.codacy.yml` shipped with a stray `---` in the middle**, so it parsed as two YAML documents and
  every consumer read only the first. The entire `engines:` block — which disables markdownlint — was
  silently dead in every generated repository. Found by the new YAML check, which now guards it.
- **The generic profile shipped no `tests/` directory**, so a repository generated from it failed the
  audit's `test` criterion: it was the one profile that did not reach the 100% the README claims.
- **A second `bootstrap.sh` run into an existing target exited 2 despite succeeding.** With nothing
  written, the report step handed `grep` a fabricated empty filename; `grep` exits 2 on a file it
  cannot open, and `set -e` aborted the script after it had already printed its summary. Merging
  template fixes into an existing repository — `make new TARGET=<existing-repo>`, the documented
  path — therefore reported failure to every caller that checked the status.
- **`bootstrap.sh` could not run non-interactively on a machine with no git identity.** `CONTACT_EMAIL`
  defaulted to `git config user.email`, and an empty default aborts a non-interactive run — so a CI
  runner or a fresh container could not scaffold at all. It now falls back to a `TODO(template)`
  marker, which is what `make todo` already surfaces.
- `scripts/bootstrap.sh` is clean under ShellCheck: a failing `cd` in the script-root resolution was
  masked by `readonly`'s exit status, `--merge` set a variable nothing read, and the profile list was
  parsed out of `ls`.

## [0.1.0] - 2026-09-08

### Added

- The scaffolder: `scripts/bootstrap.sh` renders `template/` into a target repository, prompting for
  the project identity or taking it from flags, and recording the answers for later replay.
- `scripts/openssf-audit.sh` — OpenSSF Best Practices readiness report for any repository, reporting
  each criterion as satisfied, missing, or needing a human decision.
- Four language profiles — python, node, rust, generic — behind a nine-target `lang-*` Makefile
  contract, so the rest of the generated repository does not know which language it is.
- The language-agnostic layer: security and governance policies, threat model, ADR directory, issue
  and pull request templates, CI, release signing with Sigstore, SBOM generation, MkDocs site.

[Unreleased]: https://github.com/onyks-os/OpenSSFTemplate/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/onyks-os/OpenSSFTemplate/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/onyks-os/OpenSSFTemplate/releases/tag/v0.1.0
