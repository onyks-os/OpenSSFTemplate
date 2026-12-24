# Modules

Every repository gets the same core: governance, the security policy and its companion policies, CI,
CodeQL, Scorecard, dependency review, DCO, fuzzing, the release workflow, and the `Makefile`
contract. Everything else is a **module**, chosen when the repository is scaffolded and addable
later. Leaving a module out leaves no trace of it: nothing in the core names a module, so there is
nothing to delete and no dangling reference.

## Catalogue

| Module | Profiles | Presets | What it adds |
| :-- | :-- | :-- | :-- |
| `mkdocs` | all | standard, full | Diátaxis-structured MkDocs Material site under `docs/web/`, a strict build in CI, `make docs` / `docs-serve` |
| `citation` | all | standard, full | `CITATION.cff`, rendered by GitHub as *Cite this repository* |
| `stale` | all | standard, full | A weekly workflow that labels, then closes, inactive issues and pull requests |
| `codacy` | all | full | `.codacy.yml` tuned to the repository. Needs a Codacy account |
| `funding` | all | full | `.github/FUNDING.yml` for the Sponsor button |
| `sbom` | all | standard, full | A CycloneDX SBOM **per release artifact**, read from the artifact, schema-validated, checksummed and signed with it |
| `verify-release` | all | standard, full | Verifies each published release as a user would — signatures bound to this repository's workflows at that tag, `SHA256SUMS`, registries — after each release and weekly |
| `reproducible` | all | full | Builds twice and compares on every pull request; on each tag, an independent rebuild must match the published `SHA256SUMS` |
| `mutation` | python | full | A weekly `mutmut` run: changes the code and expects a test to fail, with a score floor |
| `clusterfuzzlite` | python | full | Coverage-guided fuzzing with Atheris, on pull requests and weekly |
| `publish-pypi` | python | full | TestPyPI → installed smoke test → PyPI, uploading the signed files from the release, via Trusted Publishing |
| `publish-npm` | node | full | `npm publish` of the signed tarball from the release, with provenance, via Trusted Publishing |
| `publish-crates` | rust | full | `cargo publish`, only once cargo is shown to package exactly the signed `.crate` |
| `pkg-deb` | all | full (rust) | A `.deb`, installed and run in clean Debian and Ubuntu containers, signed by its own workflow |
| `pkg-rpm` | all | full (rust) | An `.rpm`, installed and run in a clean Fedora container, signed by its own workflow |
| `pkg-arch` | all | full (rust) | An Arch package built by `makepkg` from the committed tree, installed in a clean Arch container |
| `pkg-flatpak` | all | full (rust) | A single-file `.flatpak` built in Flathub's CI image and run once in its sandbox |

`make features` prints the catalogue from the module metadata itself, so it is never out of date;
`make features PROFILE=rust` narrows it to one profile.

**The package modules are complete for Rust only.** For Rust they build real packages with
`cargo-deb`, `cargo-generate-rpm`, `makepkg` and `flatpak-builder`. Every one was built,
installed in a clean container of its distribution, and run before it shipped here. For the other
profiles they write a documented skeleton — a `packaging/deb/build.sh`, a `.spec`, a `PKGBUILD`, a
Flatpak manifest — whose `TODO(template)` markers say what to fill in. Until those markers are
resolved, the skeleton refuses to build rather than publish a package that installs nothing. That is
also why the `full` preset selects the package modules for Rust only. On another profile, choose them
explicitly with `--with`.

## Presets

| Preset | Selects |
| :-- | :-- |
| `minimal` | No module: the core alone. Satisfies every automatically checkable OpenSSF **passing** criterion. |
| `standard` | `mkdocs citation stale sbom verify-release`. Adds every automatically checkable **silver** criterion. |
| `full` | Everything that works out of the box on the chosen profile. The default. |

## Choosing modules

```bash
make new TARGET=../Tool PROFILE=rust                               # full, or pick interactively
make new TARGET=../Tool PROFILE=rust PRESET=standard WITH=pkg-deb  # a preset, adjusted
make new TARGET=../Tool PROFILE=python FEATURES=sbom,mkdocs        # exactly these
make new TARGET=../Tool PROFILE=node FEATURES=                     # none (same as PRESET=minimal)
```

The scaffolder flags are `--preset`, `--features`, `--with` and `--without`, and the `make`
variables above pass through to them. When none is given and the scaffolder is interactive, it opens
a checklist with the `full` preset ticked. That is a `whiptail` dialog when `whiptail` is installed,
and a numbered toggle list otherwise (`TEMPLATE_NO_TUI=1` forces the list).

The resolution order is `--features` if given, else the selection recorded in `--answers`, else
the preset. `--with` and `--without` then adjust the result. After that, each module's
requirements are added, and the scaffolder says so. A request it cannot honour is refused, never
quietly dropped: an unknown module, a module on a profile it does not support (`publish-pypi` on
`rust`), or `--without sbom` together with a module that requires `sbom`.

The final list is recorded as `FEATURES=` in `.template/answers.env`, so replaying the answers
reproduces the same repository.

### Adding a module later

```bash
make add TARGET=../Tool FEATURE=pkg-deb
```

This replays the repository's recorded answers and writes **only the new module's files**, plus
anything it requires that is not there yet. It never overwrites a file and never restores a file the
project deleted, and it records the module in `answers.env`. Removing a module is deleting its files.
Each module's files are listed under its directory in `template/features/`.

## How modules extend the release

A module that adds a release artifact does not edit the release workflow. `release.yml` publishes
whatever `make release-artifacts` leaves in `dist/`, and a module hooks into that target from its own
Makefile fragment:

```make
checksums: sbom              # run sbom before SHA256SUMS is written
sbom: build                  # and after the artifacts exist
RELEASE_EXPECT += *.cdx.json # and fail the release if none was produced
```

Make merges the prerequisites of every rule naming the same target, so removing the fragment
removes the step. `RELEASE_EXPECT` is how a missing artifact fails the release: a build that silently
skipped one would otherwise publish an incomplete release that nothing flags.

Package formats build in their own environments — a distribution container, Flathub's image — so
each one has **its own workflow**: `package-deb.yml`, `package-rpm.yml`, `package-arch.yml`, and
`package-flatpak.yml`. Each one builds the package and installs it in a clean container. It then
writes the SBOM, signs it with its own Sigstore identity, and attaches it to the release that
`release.yml` created. The package workflows wait for that release (`scripts/release-wait.sh`) rather
than racing it, so only one workflow ever creates a release. They stop waiting as soon as the Release
run for the tag has failed. The publishing workflows do the same, then download the signed artifacts
and verify them (`scripts/release-fetch.sh`) before uploading those exact bytes.

`scripts/verify-release.sh` accepts the identity of `release.yml` and of each `package-*.yml` at the
tag, and nothing else. It then runs every hook in `scripts/verify-release.d/`, where each publishing
module puts a check that its registry serves the signed bytes.

## Writing a module

A module is a directory under `template/features/<name>/`:

```text
template/features/<name>/
├── feature.env      # metadata, below — parsed, never sourced
├── common/          # written for every profile
├── <profile>/       # written only for that profile; replaces common/ files of the same path
└── default/         # written for every profile that has no <profile>/ directory here
```

`default/` is for a module that is complete on one profile and a skeleton on the others:
`pkg-deb/rust/` holds the working `cargo-deb` set-up, and `pkg-deb/default/` the skeleton that Python,
Node and generic receive.

```bash
TITLE="One line, shown in the picker"
DESCRIPTION="What it adds, and what it costs"
PROFILES=""                  # empty: every profile
REQUIRES="release-support"   # added automatically
PRESETS="full"               # standard and/or full
PRESET_PROFILES="rust"       # optional: presets include it only on these profiles
HIDDEN="1"                   # optional: support modules, reachable only through REQUIRES
```

Four rules keep modules independent:

1. **A module owns its files.** Nothing outside its directory names it: the core's documents speak
   of "the documentation site, when there is one", not of `mkdocs.yml`.
2. **Makefile fragments go in `make/features/<name>.mk`.** The generated `Makefile` includes
   `make/features/*.mk` by wildcard. A fragment extends a core target by adding a prerequisite,
   never by redefining its recipe.
3. **To extend a file the module does not own, append to it.** Inside `common/`, `<profile>/` or
   `default/`, a file named `<path>.append` is not written. Its rendered content is added to the end
   of `<path>` under a `# Module: <name>` line, and only once, however often the scaffolder runs.
   That is how `pkg-deb` adds a `[package.metadata.deb]` table to `Cargo.toml`, and how modules add
   `.gitignore` lines. Only files with `#` comments can take a block.
4. **A skeleton refuses to run.** A builder with `TODO(template)` markers left in it exits with an
   error that says so. It must not produce an artifact that looks finished.

`make check-features` validates every `feature.env`, its `REQUIRES` and its profiles. `make test`
scaffolds every visible module alone, on every profile it supports, and fails on anything left
unrendered. It also shellchecks and compiles every script the full presets render.
