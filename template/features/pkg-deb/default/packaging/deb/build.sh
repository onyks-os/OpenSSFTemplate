#!/usr/bin/env bash
#
# Build the .deb from what `make build` left in dist/.
#
#   packaging/deb/build.sh <dist-dir> <version>
#
# A plain dpkg-deb build: stage the installed file tree, write DEBIAN/control,
# pack it. Every timestamp is SOURCE_DATE_EPOCH (exported by make/release.mk) and
# every file is owned by root, so the same commit builds the same .deb.

set -euo pipefail

# A skeleton that ran would publish a package that installs nothing. It refuses
# until every TODO(template) in it is resolved (`make todo` lists them).
if grep -q 'TODO(template)' "$0"; then
    echo "!!! $0 is still the template skeleton: resolve its TODO(template) markers first." >&2
    exit 1
fi

dist="${1:?usage: $0 <dist-dir> <version>}"
version="${2:?usage: $0 <dist-dir> <version>}"
name="{{PROJECT_DIST}}"
# TODO(template): `all` for architecture-independent content (Python, Node,
# scripts); the Debian architecture, e.g. `amd64`, for compiled code.
arch="all"

stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
umask 022

# TODO(template): install the program into "$stage" as it should land on a
# user's system, from the artifacts in "$dist". For example:
#   Python: a virtualenv in /usr/lib/$name built from "$dist"/*.whl, and a
#           launcher in /usr/bin — or the wheel's files under
#           /usr/lib/python3/dist-packages, depending on python3-* packages.
#   Node:   the npm tarball unpacked into /usr/lib/node_modules/$name, and a
#           symlink to its bin script in /usr/bin.
install -Dm644 README.md "$stage/usr/share/doc/$name/README.md"
install -Dm644 LICENSE "$stage/usr/share/doc/$name/copyright"

install -d "$stage/DEBIAN"
cat > "$stage/DEBIAN/control" <<CONTROL
Package: $name
Version: $version-1
Architecture: $arch
Maintainer: {{AUTHOR_NAME}} <{{CONTACT_EMAIL}}>
Section: utils
Priority: optional
Homepage: https://github.com/{{GITHUB_OWNER}}/{{PROJECT_SLUG}}
Depends: TODO(template) the distribution packages needed at run time, e.g. python3
Description: {{PROJECT_DESC}}
CONTROL

find "$stage" -exec touch --no-dereference --date="@${SOURCE_DATE_EPOCH:?}" {} +
mkdir -p "$dist"
dpkg-deb --root-owner-group --build "$stage" "$dist/${name}_${version}-1_${arch}.deb"
