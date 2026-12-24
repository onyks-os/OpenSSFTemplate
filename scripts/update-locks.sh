#!/usr/bin/env bash
#
# update-locks.sh — regenerate the hash-locked requirements the template ships.
#
#   scripts/update-locks.sh [--upgrade]
#
# Scaffolds a python repository with every module that carries a lock, runs the
# generated repository's own scripts/update-locks.sh in it, and copies each lock
# back to the template file it came from. Needs uv.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly SCRIPT_DIR REPO_ROOT

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

"${SCRIPT_DIR}/bootstrap.sh" --target "$work/repo" --profile python --preset full --non-interactive \
    --set PROJECT_NAME="Lock Update" --set PROJECT_SHORT=LU > "$work/log" 2>&1 \
    || { cat "$work/log" >&2; exit 1; }
"$work/repo/scripts/update-locks.sh" "$@"

cd "${REPO_ROOT}/template"
while IFS= read -r input; do
    lock="${input%.in}.txt"
    # ./common/x or ./features/<module>/<common|python>/x is written to x.
    case "$input" in
        ./features/*) generated="${lock#./features/*/*/}" ;;
        *)            generated="${lock#./*/}" ;;
    esac
    cp "$work/repo/$generated" "$lock"
done < <(find . -name '*.in' -type f)
cp "$work"/repo/requirements/*.txt python/requirements/
cp "$work/repo/docs/requirements.txt" "${REPO_ROOT}/docs/requirements.txt"
