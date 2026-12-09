#!/usr/bin/env bash
#
# Build the .rpm from packaging/rpm/{{PROJECT_DIST}}.spec and what `make build`
# left in dist/.
#
#   packaging/rpm/build.sh <dist-dir> <version>
#
# rpmbuild honours SOURCE_DATE_EPOCH (exported by make/release.mk) for the build
# time, and the spec clamps file times to it, so the same commit builds the same
# .rpm on the same distribution.

set -euo pipefail

# A skeleton that ran would publish a package that installs nothing. It refuses
# until every TODO(template) in it is resolved (`make todo` lists them).
if grep -q 'TODO(template)' "$0"; then
    echo "!!! $0 is still the template skeleton: resolve its TODO(template) markers first." >&2
    exit 1
fi

dist="$(cd "${1:?usage: $0 <dist-dir> <version>}" && pwd)"
version="${2:?usage: $0 <dist-dir> <version>}"
top="$(mktemp -d)"
trap 'rm -rf "$top"' EXIT

# TODO(template): build where the package will be installed. rpmbuild records
# requirements from the machine it runs on: an .rpm built on Ubuntu for a Python
# program requires Ubuntu's python(abi), which no Fedora provides. Run this in a
# Fedora container (the workflow can use `container:`) unless the payload is a
# self-contained binary.
rpmbuild -bb packaging/rpm/{{PROJECT_DIST}}.spec \
    --define "_topdir $top" \
    --define "_sourcedir $dist" \
    --define "version_from_make $version" \
    --define "use_source_date_epoch_as_buildtime 1" \
    --define "clamp_mtime_to_source_date_epoch 1"
find "$top/RPMS" -name '*.rpm' -exec cp {} "$dist/" \;
