#!/usr/bin/env bash
# npm serves, for this version, exactly the tarball attached to the signed
# release: its registry integrity (SHA-512) is the release asset's.
#   verify-release.d/npm.sh <assets-dir> <tag>
set -euo pipefail

dir="$1" tag="$2"
version="${tag#v}"

# Right after the Release run, the publication is usually still running; it
# triggers this verification again when it completes.
state="$(gh run list -R "$REPO" --workflow publish-npm.yml --branch "$tag" --limit 1 \
         --json status,conclusion --jq '.[0] | "\(.status) \(.conclusion)"' 2>/dev/null || true)"
case "$state" in
    "completed success"|"") ;;
    completed*) echo "FAIL: the npm publication of $tag ended in '${state#completed }'" >&2; exit 1 ;;
    *) echo "    publication still running ($state): checked again when it completes"; exit 0 ;;
esac

shopt -s nullglob
tarballs=("$dir"/*.tgz)
[ "${#tarballs[@]}" -eq 1 ] || { echo "FAIL: expected one .tgz in the release, found ${#tarballs[@]}" >&2; exit 1; }
integrity="$(curl -fsSL "https://registry.npmjs.org/{{PROJECT_DIST}}/${version}" \
    | python3 -c 'import json, sys; print(json.load(sys.stdin)["dist"]["integrity"])')" \
    || { echo "FAIL: npm has no {{PROJECT_DIST}}@${version}" >&2; exit 1; }
local_integrity="sha512-$(python3 -c 'import base64, hashlib, sys; print(base64.b64encode(hashlib.sha512(open(sys.argv[1], "rb").read()).digest()).decode())' "${tarballs[0]}")"
[ "$integrity" = "$local_integrity" ] \
    || { echo "FAIL: npm serves $integrity, the signed release asset is $local_integrity" >&2; exit 1; }
echo "    OK  $(basename "${tarballs[0]}")"
