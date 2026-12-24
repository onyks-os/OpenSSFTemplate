# Release Verification

Every {{PROJECT_SHORT}} release is published with checksums and a Sigstore signature for every
artifact. This guide shows how to verify an artifact before installing it.

## 1. Verify the Checksums

Download the artifact and `SHA256SUMS` from the
[Releases page](https://github.com/{{GITHUB_OWNER}}/{{PROJECT_SLUG}}/releases), then:

```bash
sha256sum --check --ignore-missing SHA256SUMS
```

Expected output: `<artifact>: OK`.

## 2. Verify the Sigstore Signature

Release artifacts are signed keylessly through GitHub Actions OIDC — there is no long-lived private
key to steal. Install [`sigstore`](https://pypi.org/project/sigstore/) and verify:

```bash
python -m pip install sigstore

sigstore verify identity \
  --cert-identity "https://github.com/{{GITHUB_OWNER}}/{{PROJECT_SLUG}}/.github/workflows/release.yml@refs/tags/v{{VERSION}}" \
  --cert-oidc-issuer "https://token.actions.githubusercontent.com" \
  <artifact>
```

## 3. Verifying Signer Identity

The `--cert-identity` value must exactly match the release workflow path and the tag being verified.
A signature that verifies against a *different* identity is not a valid {{PROJECT_SHORT}} release,
even if the cryptography checks out.

The identity is the workflow that built the artifact. Everything `make release-artifacts` produces is
built and signed by `release.yml`. An artifact built in a workflow of its own — a distribution package
built in that distribution's container — is signed by that workflow, and the document that describes
it names the identity to expect.

## 4. Verify the Build Provenance

Artifacts built by `release.yml` in a public repository also carry a SLSA provenance attestation: a
signed statement of the commit and workflow they were built from. Check it with the GitHub CLI:

```bash
gh attestation verify <artifact> \
  --repo {{GITHUB_OWNER}}/{{PROJECT_SLUG}} \
  --signer-workflow {{GITHUB_OWNER}}/{{PROJECT_SLUG}}/.github/workflows/release.yml \
  --source-ref refs/tags/v{{VERSION}}
```

## 5. How the Release Job Is Isolated

`release.yml` builds and tests with a read-only token. A second job signs and publishes: it does not
check out the repository and runs neither project code nor its dependencies, so a compromised
dependency cannot reach the signing identity.

Jobs that can sign or publish also run
[harden-runner](https://github.com/step-security/harden-runner), which records their outbound
connections and reports them to StepSecurity. It ships in `audit` mode, which blocks nothing. After
the first release, open the report linked from the run's summary, copy the endpoints it lists into
`allowed-endpoints`, and set `egress-policy: block`.

## 6. Reproducing the Build

```bash
git clone --branch v{{VERSION}} https://github.com/{{GITHUB_OWNER}}/{{PROJECT_SLUG}}.git
cd {{PROJECT_SLUG}}
make build
sha256sum dist/*
```

<!-- TODO(template): state whether the build is bit-for-bit reproducible, and if not, which parts
     vary (timestamps, paths) and how to normalize them. -->
