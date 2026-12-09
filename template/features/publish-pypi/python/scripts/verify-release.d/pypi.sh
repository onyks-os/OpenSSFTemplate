#!/usr/bin/env bash
# PyPI serves, for this version, exactly the wheel and sdist attached to the
# signed release (same SHA-256), so what pip installs is what was signed.
#   verify-release.d/pypi.sh <assets-dir> <tag>
set -euo pipefail

dir="$1" tag="$2"
version="${tag#v}"
case "$version" in *-*) echo "    pre-release: not published to PyPI"; exit 0 ;; esac

# Right after the Release run, the publication is usually still running; it
# triggers this verification again when it completes.
state="$(gh run list -R "$REPO" --workflow publish-pypi.yml --branch "$tag" --limit 1 \
         --json status,conclusion --jq '.[0] | "\(.status) \(.conclusion)"' 2>/dev/null || true)"
case "$state" in
    "completed success"|"") ;;
    completed*) echo "FAIL: the PyPI publication of $tag ended in '${state#completed }'" >&2; exit 1 ;;
    *) echo "    publication still running ($state): checked again when it completes"; exit 0 ;;
esac

json="$(curl -fsSL "https://pypi.org/pypi/{{PROJECT_DIST}}/${version}/json")" \
    || { echo "FAIL: PyPI has no {{PROJECT_DIST}} ${version}" >&2; exit 1; }
checked=0
while IFS=$'\t' read -r name digest; do
    [ -f "$dir/$name" ] || { echo "FAIL: PyPI serves $name, which the release does not have" >&2; exit 1; }
    local_digest="$(sha256sum "$dir/$name" | cut -d' ' -f1)"
    [ "$local_digest" = "$digest" ] \
        || { echo "FAIL: PyPI's $name ($digest) is not the signed release asset ($local_digest)" >&2; exit 1; }
    echo "    OK  $name"
    checked=$((checked + 1))
done < <(printf '%s' "$json" | python3 -c '
import json, sys
for f in json.load(sys.stdin)["urls"]:
    print(f["filename"], f["digests"]["sha256"], sep="\t")')
[ "$checked" -gt 0 ] || { echo "FAIL: PyPI lists no files for ${version}" >&2; exit 1; }
