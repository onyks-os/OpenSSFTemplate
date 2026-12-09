# Publishing to npm

[`publish-npm.yml`](../.github/workflows/publish-npm.yml) runs on every `v*` tag. It waits for the
GitHub Release, downloads the package tarball from it, verifies it against its Sigstore signature,
and publishes **that exact file** with `npm publish <tarball> --provenance`. Running `npm publish` in
the checkout would pack a new tarball; this uploads the one the release signed. A pre-release is
published under the `next` dist-tag, never `latest`.

## One-time set-up

1. **First publish.** npm only offers Trusted Publishing for a package that exists. Create an
   automation token on npmjs.com, store it as the `NPM_TOKEN` secret of an environment named `npm`
   (*Settings → Environments*), and push the first tag.
2. **Trusted Publishing.** In the package settings on npmjs.com, add a trusted publisher: repository
   `{{GITHUB_OWNER}}/{{PROJECT_SLUG}}`, workflow `publish-npm.yml`, environment `npm`. Then delete
   the `NPM_TOKEN` secret and revoke the token: from now on every publish uses a short-lived OIDC
   credential.

## Checked afterwards

The `npm.sh` hook of [`scripts/verify-release.sh`](../scripts/verify-release.sh) confirms that the
registry's integrity hash for the version is the signed tarball's.
