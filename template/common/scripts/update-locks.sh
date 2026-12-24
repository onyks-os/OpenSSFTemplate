#!/usr/bin/env bash
#
# Regenerate every Python lock file, with the SHA-256 of each distribution.
#
#   scripts/update-locks.sh              # keep the locked versions that still fit
#   scripts/update-locks.sh --upgrade    # move everything to its newest version
#
# Inputs and what they lock:
#   .github/requirements/*.in, docs/requirements.in  -> the .txt next to each
#   pyproject.toml, if there is one                  -> requirements/runtime.txt
#                                                       requirements/dev.txt
#
# CI installs only from these files, with --require-hashes: a package replaced on
# the index after review does not install. A version younger than a week is not
# picked, for the same reason Dependabot waits. Review the diff like code.
#
# Needs uv: https://docs.astral.sh/uv/

set -euo pipefail
cd "$(dirname "$0")/.."

command -v uv >/dev/null || { echo "uv is required: https://docs.astral.sh/uv/" >&2; exit 2; }

python_version="${LOCK_PYTHON_VERSION:-3.10}"
if [ -f pyproject.toml ]; then
    floor="$(sed -nE 's/^requires-python = ">=([0-9.]+).*/\1/p' pyproject.toml)"
    python_version="${floor:-$python_version}"
fi

lock() {
    local out="$1" python; shift
    # A tool that only CI runs may need a newer Python: `# python: 3.12` in its .in.
    python="$(sed -nE 's/^# python: ([0-9.]+)$/\1/p' "$1")"
    echo "==> $out"
    uv pip compile --quiet --universal --generate-hashes --no-annotate \
        --python-version "${python:-$python_version}" --exclude-newer "$(date -u -d '7 days ago' +%FT%TZ)" \
        --custom-compile-command "make locks" --output-file "$out" "${extra[@]}" "$@"
}

extra=("$@")
for input in .github/requirements/*.in docs/requirements.in; do
    [ -f "$input" ] && lock "${input%.in}.txt" "$input"
done
if [ -f pyproject.toml ]; then
    mkdir -p requirements
    lock requirements/runtime.txt pyproject.toml
    lock requirements/dev.txt pyproject.toml --extra dev
fi
