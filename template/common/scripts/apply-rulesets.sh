#!/usr/bin/env bash
#
# Create or update this repository's GitHub rulesets from .github/rulesets/.
#
#   scripts/apply-rulesets.sh            # show what would change
#   scripts/apply-rulesets.sh --apply    # change it
#
# main.json          pull request and green CI required; no force-push, no deletion
# release-tags.json  only an administrator creates a v* tag; nobody else moves one
#
# APPROVALS (default 0) is how many approvals a pull request needs. GitHub does
# not let you approve your own, so 1 locks a sole maintainer out: raise it when
# there is a second one.
#
# Needs jq and gh, authenticated as an administrator. On a private repository,
# rulesets need a paid GitHub plan, and the CodeQL check is left out because
# codeql.yml does not run there: apply again if the repository becomes public.

set -euo pipefail
cd "$(dirname "$0")/.."

apply=0
case "${1:-}" in
    --apply) apply=1 ;;
    "") ;;
    *) echo "usage: $0 [--apply]" >&2; exit 2 ;;
esac
repo="${GITHUB_REPOSITORY:-{{GITHUB_OWNER}}/{{PROJECT_SLUG}}}"
approvals="${APPROVALS:-0}"
[[ "$approvals" =~ ^[0-9]$ ]] || { echo "APPROVALS must be a digit, not '$approvals'" >&2; exit 2; }

private="$(gh api "repos/$repo" --jq .private)"
existing="$(gh api "repos/$repo/rulesets?includes_parents=false")"
for file in .github/rulesets/*.json; do
    body="$(jq --argjson n "$approvals" --argjson private "$private" '(.rules[] | select(.type == "pull_request")
        | .parameters.required_approving_review_count) = $n
        | if $private then (.rules[] | select(.type == "required_status_checks")
            | .parameters.required_status_checks) |= map(select(.context | startswith("Analyze (") | not))
          else . end' "$file")"
    name="$(jq -r .name <<< "$body")"
    id="$(jq -r --arg name "$name" '[.[] | select(.name == $name)][0].id // empty' <<< "$existing")"
    if [ -n "$id" ]; then
        method=PUT path="repos/$repo/rulesets/$id" verb=update
    else
        method=POST path="repos/$repo/rulesets" verb=create
    fi
    if (( ! apply )); then
        echo "would $verb '$name' on $repo ($file):"
        jq -c '.rules[] | del(.parameters.required_status_checks)' <<< "$body" | sed 's/^/    /'
        jq -r '.rules[].parameters.required_status_checks[]?.context | "    required check: " + .' <<< "$body"
        continue
    fi
    gh api --method "$method" "$path" --input - <<< "$body" > /dev/null
    echo "${verb}d '$name' on $repo"
done
(( apply )) || echo "Nothing changed. Apply with: make rulesets APPLY=1"
