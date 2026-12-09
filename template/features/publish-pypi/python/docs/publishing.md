# Publishing to PyPI

[`publish-pypi.yml`](../.github/workflows/publish-pypi.yml) runs on every `v*` tag. It waits for the
GitHub Release, downloads the wheel and sdist from it, verifies each against its Sigstore signature,
and uploads **those exact files**: first to TestPyPI, then — once an install from TestPyPI has run
`{{PROJECT_PKG}} --version` and reported the tagged version — to PyPI. Nothing is rebuilt, so what
pip installs is what the release signed. A pre-release stops at TestPyPI.

## One-time set-up: Trusted Publishing

No API token is stored anywhere. On both [TestPyPI](https://test.pypi.org/manage/account/publishing/)
and [PyPI](https://pypi.org/manage/account/publishing/), add a *pending publisher* (or, once the
project exists, a publisher in its settings):

| Field | Value |
| :-- | :-- |
| Project name | `{{PROJECT_DIST}}` |
| Owner / Repository | `{{GITHUB_OWNER}}` / `{{PROJECT_SLUG}}` |
| Workflow | `publish-pypi.yml` |
| Environment | `testpypi` on TestPyPI, `pypi` on PyPI |

Then create the two environments in the repository settings (*Settings → Environments*). Requiring
a reviewer on `pypi` makes every PyPI upload wait for a human.

## Checked afterwards

The `pypi.sh` hook of [`scripts/verify-release.sh`](../scripts/verify-release.sh) confirms that PyPI
serves, for the version, files with the same SHA-256 as the signed release assets.
