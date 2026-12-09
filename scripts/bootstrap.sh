#!/usr/bin/env bash
#
# bootstrap.sh — scaffold a new repository from TemplateRepository.
#
#   scripts/bootstrap.sh --target ../MyProject --profile python
#   scripts/bootstrap.sh --target ../ExistingRepo --profile rust --merge
#   scripts/bootstrap.sh --target ../MyProject --add-feature pkg-deb
#
# The script never overwrites an existing file unless --force is given, so it is
# safe to run against a repository that already has content.
#
# Answers are recorded in <target>/.template/answers.env so the same values can
# be replayed later with --answers.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEMPLATE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly SCRIPT_DIR TEMPLATE_ROOT
readonly TEMPLATE_DIR="${TEMPLATE_ROOT}/template"

# shellcheck source-path=SCRIPTDIR
# shellcheck source=lib/render.sh
source "${SCRIPT_DIR}/lib/render.sh"
# shellcheck source-path=SCRIPTDIR
# shellcheck source=lib/features.sh
source "${SCRIPT_DIR}/lib/features.sh"

declare -A VARS=()

TARGET=""
PROFILE=""
ANSWERS_FILE=""
FORCE=0
DRY_RUN=0
INTERACTIVE=1
PRESET=""
FEATURES_ARG=""
FEATURES_GIVEN=0
WITH_ARG=""
WITHOUT_ARG=""
ADD_ARG=""
LIST_FEATURES=0

readonly C_BOLD=$'\033[1m' C_DIM=$'\033[2m' C_RED=$'\033[31m'
readonly C_GREEN=$'\033[32m' C_YELLOW=$'\033[33m' C_CYAN=$'\033[36m' C_OFF=$'\033[0m'

log()  { printf '%s==>%s %s\n' "${C_CYAN}" "${C_OFF}" "$*"; }
warn() { printf '%s!!!%s %s\n' "${C_YELLOW}" "${C_OFF}" "$*" >&2; }
die()  { printf '%s!!!%s %s\n' "${C_RED}" "${C_OFF}" "$*" >&2; exit 1; }

usage() {
    cat <<'USAGE'
Usage: scripts/bootstrap.sh --target <dir> [options]

Required:
  --target <dir>        Destination repository directory (created if missing).

Options:
  --profile <name>      Language profile: python | node | rust | generic.
  --preset <name>       Module preset: minimal | standard | full (default: full).
  --features <a,b,...>  Exactly these modules, instead of a preset ("" for none).
  --with <a,b,...>      Add modules to the preset or the recorded selection.
  --without <a,b,...>   Remove modules from it.
  --add-feature <a,b>   Add modules to a repository scaffolded earlier: writes
                        only their files, and records them in its answers.env.
  --list-features       Print the module catalogue (for --profile, if given).
  --answers <file>      Load answers from a previously generated answers.env.
  --set KEY=VALUE       Override a single variable (repeatable).
  --merge               Skip files that already exist in the target (default).
  --force               Overwrite existing files in the target.
  --dry-run             Print what would be written, change nothing.
  --non-interactive     Never prompt; fail if a required value is missing.
  -h, --help            Show this help.

Examples:
  scripts/bootstrap.sh --target ../NewTool --profile python
  scripts/bootstrap.sh --target ../USBGuardGUI --profile generic --merge
  scripts/bootstrap.sh --target ../NewTool --profile rust --preset standard --with pkg-deb
  scripts/bootstrap.sh --target ../NewTool --answers ../NewTool/.template/answers.env --force
  scripts/bootstrap.sh --target ../NewTool --add-feature mkdocs
USAGE
}

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
declare -a CLI_OVERRIDES=()
while [[ $# -gt 0 ]]; do
    case "$1" in
        --target)          TARGET="${2:?--target needs a value}"; shift 2 ;;
        --profile)         PROFILE="${2:?--profile needs a value}"; shift 2 ;;
        --answers)         ANSWERS_FILE="${2:?--answers needs a value}"; shift 2 ;;
        --set)             CLI_OVERRIDES+=("${2:?--set needs KEY=VALUE}"); shift 2 ;;
        --preset)          PRESET="${2:?--preset needs a value}"; shift 2 ;;
        # An empty list is meaningful here — no modules at all — so no :? guard.
        --features)        FEATURES_ARG="${2-}"; FEATURES_GIVEN=1; shift 2 ;;
        --with)            WITH_ARG+=" ${2:?--with needs a value}"; shift 2 ;;
        --without)         WITHOUT_ARG+=" ${2:?--without needs a value}"; shift 2 ;;
        --add-feature)     ADD_ARG+=" ${2:?--add-feature needs a value}"; shift 2 ;;
        --list-features)   LIST_FEATURES=1; shift ;;
        # Skipping existing files is already the default; --merge says so out
        # loud at the call site and pairs with --force. It sets nothing.
        --merge)           shift ;;
        --force)           FORCE=1; shift ;;
        --dry-run)         DRY_RUN=1; shift ;;
        --non-interactive) INTERACTIVE=0; shift ;;
        -h|--help)         usage; exit 0 ;;
        *)                 die "Unknown option: $1 (try --help)" ;;
    esac
done

if (( LIST_FEATURES )); then
    list_features "$PROFILE"
    exit 0
fi

[[ -n "$TARGET" ]] || { usage; die "--target is required."; }
[[ -t 0 ]] || INTERACTIVE=0

# Adding a module to an existing repository replays its recorded answers, so the
# module's files are rendered with the same identity as everything else there.
if [[ -n "$ADD_ARG" ]]; then
    ANSWERS_FILE="${ANSWERS_FILE:-${TARGET}/.template/answers.env}"
    [[ -f "$ANSWERS_FILE" ]] \
        || die "--add-feature needs the repository's answers: ${ANSWERS_FILE} not found (pass --answers)."
    (( FEATURES_GIVEN )) || [[ -n "$PRESET$WITH_ARG$WITHOUT_ARG" ]] \
        && die "--add-feature cannot be combined with --features, --preset, --with or --without."
fi

# ---------------------------------------------------------------------------
# Answer collection
# ---------------------------------------------------------------------------

# ask <KEY> <prompt> <default>
ask() {
    local key="$1" prompt="$2" default="$3" reply
    if [[ -n "${VARS[$key]:-}" ]]; then
        return 0                      # already supplied via --set or --answers
    fi
    if (( ! INTERACTIVE )); then
        [[ -n "$default" ]] || die "Missing required value for ${key} in non-interactive mode."
        VARS[$key]="$default"
        return 0
    fi
    if [[ -n "$default" ]]; then
        read -r -p "$(printf '%s%s%s [%s%s%s]: ' "${C_BOLD}" "$prompt" "${C_OFF}" "${C_DIM}" "$default" "${C_OFF}")" reply
    else
        read -r -p "$(printf '%s%s%s: ' "${C_BOLD}" "$prompt" "${C_OFF}")" reply
    fi
    VARS[$key]="${reply:-$default}"
}

load_answers() {
    local file="$1" line key value
    [[ -f "$file" ]] || die "Answers file not found: $file"
    while IFS= read -r line; do
        [[ "$line" =~ ^[[:space:]]*# ]] && continue
        [[ "$line" =~ ^[[:space:]]*$ ]] && continue
        key="${line%%=*}"
        value="${line#*=}"
        value="${value%\"}"; value="${value#\"}"
        VARS["$key"]="$value"
    done < "$file"
}

slugify()  { printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9]\+/-/g' -e 's/^-//' -e 's/-$//'; }
# grep exits 1 when a name has no capitals at all, which under `set -e` would
# abort the run rather than fall through to the slug.
acronym()  { printf '%s' "$1" | grep -oE '[A-Z]' | tr -d '\n' || true; }

[[ -n "$ANSWERS_FILE" ]] && load_answers "$ANSWERS_FILE"
for override in "${CLI_OVERRIDES[@]:-}"; do
    [[ -z "$override" ]] && continue
    VARS["${override%%=*}"]="${override#*=}"
done

# --- Profile -----------------------------------------------------------------
if [[ -z "$PROFILE" ]]; then
    PROFILE="${VARS[LANG_PROFILE]:-}"
fi
if [[ -z "$PROFILE" ]]; then
    if (( INTERACTIVE )); then
        printf '\n%sLanguage profile%s — python | node | rust | generic\n' "${C_BOLD}" "${C_OFF}"
        read -r -p "Profile [generic]: " PROFILE
        PROFILE="${PROFILE:-generic}"
    else
        PROFILE="generic"
    fi
fi
# available_profiles — every template/<dir> that is not shared scaffolding.
available_profiles() {
    local d name
    for d in "${TEMPLATE_DIR}"/*/; do
        name="$(basename "$d")"
        case "$name" in common|licenses|features) continue ;; esac
        printf '%s ' "$name"
    done
}
[[ -d "${TEMPLATE_DIR}/${PROFILE}" ]] || die "Unknown profile '${PROFILE}'. Available: $(available_profiles)"
VARS[LANG_PROFILE]="$PROFILE"

# Profile-supplied defaults (language name, CodeQL id, ecosystem, ...).
# shellcheck source=/dev/null
source "${TEMPLATE_DIR}/${PROFILE}/profile.env"
for key in PRIMARY_LANGUAGE PRIMARY_LANGUAGE_LOGO MIN_LANG_VERSION CODEQL_LANGUAGE DEPENDABOT_ECOSYSTEM LINTER_NAME; do
    VARS[$key]="${VARS[$key]:-${!key}}"
done

# --- Modules -----------------------------------------------------------------
# Precedence: --features, then the selection recorded in --answers, then the
# preset (full unless told otherwise); --with and --without adjust whichever of
# those applied. The picker only opens when nothing above settled the question.
declare -a NEW_FEATURES=()
if [[ -n "$ADD_ARG" ]]; then
    previous="${VARS[FEATURES]:-}"
    # shellcheck disable=SC2046,SC2086 # word splitting is the point: one argument per module
    selected="$(resolve_features "$PROFILE" ${previous} $(split_words "$ADD_ARG") | tr '\n' ' ')"
    for name in $selected; do
        in_words "$name" "$previous" || NEW_FEATURES+=("$name")
    done
    (( ${#NEW_FEATURES[@]} > 0 )) || die "Nothing to add: $(split_words "$ADD_ARG") already present."
else
    if (( FEATURES_GIVEN )); then
        requested="$(split_words "$FEATURES_ARG")"
    elif [[ -n "${VARS[FEATURES]+set}" && -z "$PRESET" ]]; then
        requested="${VARS[FEATURES]}"
    else
        requested="$(preset_features "${PRESET:-full}" "$PROFILE" | tr '\n' ' ')"
        if (( INTERACTIVE )) && [[ -z "$WITH_ARG$WITHOUT_ARG" ]]; then
            requested="$(choose_features "$PROFILE" "$requested")"
        fi
    fi
    requested="${requested} $(split_words "$WITH_ARG")"
    excluded="$(split_words "$WITHOUT_ARG")"
    kept=""
    for name in $requested; do
        in_words "$name" "$excluded" || kept+=" ${name}"
    done
    # shellcheck disable=SC2086 # word splitting is the point: one argument per module
    selected="$(resolve_features "$PROFILE" $kept | tr '\n' ' ')"
    check_exclusions "$selected" "$excluded"
    for name in $selected; do
        in_words "$name" "$kept" || log "${C_DIM}Adding ${name}: required by the selected modules.${C_OFF}"
    done
    # shellcheck disable=SC2206 # the list is space-separated module names
    NEW_FEATURES=($selected)
fi
VARS[FEATURES]="$(printf '%s' "${selected% }" | sed 's/^ *//')"
has_feature() { in_words "$1" "${VARS[FEATURES]}"; }

# --- Identity ----------------------------------------------------------------
default_slug="$(basename "$(cd "$(dirname "$TARGET")" 2>/dev/null && pwd || echo .)/$(basename "$TARGET")")"

printf '\n%s%s%s\n' "${C_BOLD}" "Project identity" "${C_OFF}"
ask PROJECT_SLUG  "Repository name"                      "$default_slug"
ask PROJECT_NAME  "Human-readable project name"          "${VARS[PROJECT_SLUG]}"
# The acronym of an all-lowercase name is the empty string, and `ask` treats an
# empty default as "no value" and refuses to continue in non-interactive mode.
# Fall back to the slug before asking, not after.
default_short="$(acronym "${VARS[PROJECT_NAME]}" | head -c 8)"
ask PROJECT_SHORT "Short name / acronym"                 "${default_short:-${VARS[PROJECT_SLUG]}}"
ask PROJECT_DESC  "One-line description"                 "TODO: describe ${VARS[PROJECT_NAME]}"

case "$PROFILE" in
    python) default_pkg="$(slugify "${VARS[PROJECT_SHORT]}" | tr '-' '_')" ;;
    *)      default_pkg="$(slugify "${VARS[PROJECT_SHORT]}")" ;;
esac
ask PROJECT_PKG   "Package / module name"                "$default_pkg"
ask PROJECT_DIST  "Distribution name (registry)"         "$(slugify "${VARS[PROJECT_SLUG]}")"

printf '\n%s%s%s\n' "${C_BOLD}" "Ownership" "${C_OFF}"
ask GITHUB_OWNER   "GitHub owner"                        "$(git config --get user.github 2>/dev/null || echo 'TODO(template)-github-owner')"
ask AUTHOR_NAME    "Author name"                         "$(git config --get user.name 2>/dev/null || echo 'TODO(template) author name')"
# A machine with no git identity — a CI runner, a fresh container, a laptop
# somebody just set up — has no user.email to borrow, and an empty default aborts
# a non-interactive run. The contact address is something the template is happy to
# carry as debt, so fall back to the marker `make todo` already surfaces rather
# than refusing to scaffold at all.
ask CONTACT_EMAIL  "Contact email" \
    "$(git config --get user.email 2>/dev/null || echo 'TODO(template)-contact-email')"
ask SECURITY_EMAIL "Security reporting email"            "${VARS[CONTACT_EMAIL]}"
ask LICENSE_ID     "SPDX license identifier"             "MIT"

printf '\n%s%s%s\n' "${C_BOLD}" "Release & documentation" "${C_OFF}"
ask VERSION        "Initial version"                     "0.1.0"
if has_feature mkdocs; then
    ask DOCS_SLUG  "Documentation path segment"          "$(slugify "${VARS[PROJECT_SHORT]}")"
fi
if has_feature pkg-flatpak; then
    # Reverse DNS, and no hyphens: Flathub asks for underscores in their place.
    ask FLATPAK_APP_ID "Flatpak application ID" \
        "io.github.$(printf '%s' "${VARS[GITHUB_OWNER]}" | tr -c 'A-Za-z0-9_\n' '_').$(printf '%s' "${VARS[PROJECT_SLUG]}" | tr -c 'A-Za-z0-9_\n' '_')"
fi
ask OPENSSF_PROJECT_ID "OpenSSF Best Practices project ID (0 if not registered yet)" "0"

# --- Derived values ----------------------------------------------------------
VARS[COPYRIGHT_YEAR]="${VARS[COPYRIGHT_YEAR]:-$(date +%Y)}"
VARS[DATE]="${VARS[DATE]:-$(date +%Y-%m-%d)}"
# Without a documentation site, the README is the documentation: manifests and
# CITATION.cff point there instead of at a GitHub Pages URL that will never exist.
readonly README_URL="https://github.com/${VARS[GITHUB_OWNER]}/${VARS[PROJECT_SLUG]}#readme"
if has_feature mkdocs; then
    # A repository scaffolded without the site and given it later still has the
    # README fallback recorded; the site's own URL replaces it.
    [[ "${VARS[DOCS_URL]:-}" == "$README_URL" ]] && unset 'VARS[DOCS_URL]'
    VARS[DOCS_URL]="${VARS[DOCS_URL]:-https://${VARS[GITHUB_OWNER]}.github.io/${VARS[DOCS_SLUG]}/}"
    VARS[DOCS_SITE_DIR]="${VARS[DOCS_SITE_DIR]:-../${VARS[GITHUB_OWNER]}.github.io/${VARS[DOCS_SLUG]}}"
else
    VARS[DOCS_URL]="${VARS[DOCS_URL]:-$README_URL}"
fi
VARS[PROJECT_ENV_PREFIX]="${VARS[PROJECT_ENV_PREFIX]:-$(printf '%s' "${VARS[PROJECT_SHORT]}" | tr '[:lower:]-' '[:upper:]_')}"
# py310 / py311 style target for Ruff.
VARS[PY_TARGET]="${VARS[PY_TARGET]:-$(printf '%s' "${VARS[MIN_LANG_VERSION]}" | tr -d '.')}"
# Rust resolves a library crate by the package name with hyphens replaced by
# underscores, which is not the same string as PROJECT_PKG.
VARS[CRATE_NAME]="${VARS[CRATE_NAME]:-$(printf '%s' "${VARS[PROJECT_DIST]}" | tr '-' '_')}"

# ---------------------------------------------------------------------------
# Write out
# ---------------------------------------------------------------------------
mkdir -p "$TARGET"
TARGET="$(cd "$TARGET" && pwd)"

declare -i written=0 skipped=0
declare -a SKIPPED_FILES=()
declare -a WRITTEN_FILES=()

# Prefixes of the profile skeleton, set when the target already has its own
# source. Rendered, so they are comparable against the destination path.
declare -a SKELETON_SKIP=()

# is_skeleton <rendered-rel-path> — true if the path belongs to the skipped skeleton.
is_skeleton() {
    local rel="$1" prefix
    for prefix in "${SKELETON_SKIP[@]:-}"; do
        [[ -n "$prefix" ]] || continue
        [[ "$rel" == "$prefix" || "$rel" == "$prefix"/* ]] && return 0
    done
    return 1
}

# Source-relative paths copy_tree must leave alone: a module's profile directory
# overrides its common directory file by file.
declare -A COPY_SKIP=()
# The module being copied, while copy_features runs: names the block that an
# `.append` file adds, so the same block is never added twice.
CURRENT_MODULE=""

# append_block <src> <dst> <rel> — add a module's rendered block to the end of an
# existing file (a Cargo.toml table, .gitignore lines), under a `# Module:` line
# that marks it as added. Every file that takes a block uses `#` comments.
append_block() {
    local src="$1" dst="$2" rel="$3" header="# Module: ${CURRENT_MODULE}" block
    if [[ -f "$dst" ]] && grep -qxF "$header" "$dst"; then
        SKIPPED_FILES+=("${rel} (block already present)"); (( skipped += 1 ))
        return 0
    fi
    if (( DRY_RUN )); then
        printf '  %swould append to%s %s\n' "${C_DIM}" "${C_OFF}" "$rel"
        (( written += 1 ))
        return 0
    fi
    IFS= read -r -d '' block < "$src" || true
    mkdir -p "$(dirname "$dst")"
    # A file without a trailing newline would weld the header onto its last line.
    local gap=""
    if [[ -s "$dst" ]]; then
        gap=$'\n'
        [[ -n "$(tail -c 1 "$dst")" ]] && gap=$'\n\n'
    fi
    { printf '%s%s\n' "$gap" "$header"; render_string "$block"; } >> "$dst"
    WRITTEN_FILES+=("$dst")
    (( written += 1 ))
}

copy_tree() {
    local src_root="$1" rel dst
    [[ -d "$src_root" ]] || return 0
    while IFS= read -r -d '' src; do
        rel="${src#"$src_root"/}"
        # Profile and module metadata is not copied, and neither is a profile's
        # gitignore fragment, which is appended separately. A module's
        # .gitignore.append is an ordinary `.append` block, handled below.
        case "$rel" in
            profile.env|feature.env) continue ;;
            .gitignore.append) [[ -n "$CURRENT_MODULE" ]] || continue ;;
        esac
        [[ -n "${COPY_SKIP[$rel]:-}" ]] && continue
        rel="$(render_path "$rel")"
        # Inside a module, <file>.append adds a block to <file> instead of writing it.
        if [[ -n "$CURRENT_MODULE" && "$rel" == *.append ]]; then
            append_block "$src" "${TARGET}/${rel%.append}" "${rel%.append}"
            continue
        fi
        if is_skeleton "$rel"; then
            SKIPPED_FILES+=("$rel")
            (( skipped += 1 ))
            continue
        fi
        dst="${TARGET}/${rel}"

        if [[ -e "$dst" && $FORCE -eq 0 ]]; then
            SKIPPED_FILES+=("$rel")
            (( skipped += 1 ))
            continue
        fi
        if (( DRY_RUN )); then
            printf '  %swould write%s %s\n' "${C_DIM}" "${C_OFF}" "${dst#"$TARGET"/}"
        else
            render_file "$src" "$dst"
            WRITTEN_FILES+=("$dst")
        fi
        (( written += 1 ))
    done < <(find "$src_root" -type f -print0)
}

# append_gitignore <fragment> <header> — once per header, however often it runs.
append_gitignore() {
    local fragment="$1" header="$2"
    [[ -f "$fragment" && $DRY_RUN -eq 0 ]] || return 0
    grep -qxF "$header" "${TARGET}/.gitignore" 2>/dev/null && return 0
    # A hand-written .gitignore often has no trailing newline, which would
    # otherwise weld the header onto the last existing rule.
    if [[ -s "${TARGET}/.gitignore" ]] && [[ -n "$(tail -c 1 "${TARGET}/.gitignore")" ]]; then
        printf '\n' >> "${TARGET}/.gitignore"
    fi
    { printf '\n%s\n' "$header"; cat "$fragment"; } >> "${TARGET}/.gitignore"
}

# copy_features <name>... — for each module, its <profile>/ directory, or its
# default/ directory when it has none for this profile; then its common/ files,
# except those the first directory already provided. That is how a module ships a
# working implementation for one language and a documented skeleton for the rest.
copy_features() {
    local name dir own rel
    for name in "$@"; do
        dir="$(features_dir)/${name}"
        CURRENT_MODULE="$name"
        own="${dir}/${PROFILE}"
        [[ -d "$own" ]] || own="${dir}/default"
        copy_tree "$own"
        COPY_SKIP=()
        if [[ -d "$own" ]]; then
            while IFS= read -r -d '' rel; do
                COPY_SKIP["${rel#"${own}"/}"]=1
            done < <(find "$own" -type f -print0)
        fi
        copy_tree "${dir}/common"
        COPY_SKIP=()
        CURRENT_MODULE=""
    done
}

if [[ -n "$ADD_ARG" ]]; then
    log "Adding ${C_BOLD}${NEW_FEATURES[*]}${C_OFF} to ${TARGET}"
    copy_features "${NEW_FEATURES[@]}"
else

log "Scaffolding ${C_BOLD}${VARS[PROJECT_NAME]}${C_OFF} (${PROFILE}) into ${TARGET}"
log "Modules: ${VARS[FEATURES]:-none}"
copy_tree "${TEMPLATE_DIR}/common"

# The profile skeleton is a runnable example: a package with a CLI entry point
# and the tests that import it. Writing the tests into a repository that already
# has its own source of the same name leaves a test referencing a module the
# scaffolder deliberately skipped, so the skeleton is written all or not at all.
for path in ${SKELETON_PATHS:-}; do
    rendered="$(render_path "$path")"
    if [[ -e "${TARGET}/${rendered}" ]]; then
        SKELETON_SKIP=()
        for p in ${SKELETON_PATHS}; do SKELETON_SKIP+=("$(render_path "$p")"); done
        log "${C_DIM}${TARGET##*/} already has ${rendered}/ — leaving the ${PROFILE} skeleton out.${C_OFF}"
        break
    fi
done

copy_tree "${TEMPLATE_DIR}/${PROFILE}"

# --- .gitignore: base + profile fragment -------------------------------------
append_gitignore "${TEMPLATE_DIR}/${PROFILE}/.gitignore.append" "# Profile: ${PROFILE}"

# --- Modules ------------------------------------------------------------------
copy_features "${NEW_FEATURES[@]}"

# --- LICENSE ------------------------------------------------------------------
license_src="${TEMPLATE_DIR}/licenses/${VARS[LICENSE_ID]}.txt"
if [[ -f "$license_src" ]]; then
    if [[ ! -e "${TARGET}/LICENSE" || $FORCE -eq 1 ]]; then
        if (( ! DRY_RUN )); then
            render_file "$license_src" "${TARGET}/LICENSE"
            WRITTEN_FILES+=("${TARGET}/LICENSE")
        fi
        (( written += 1 ))
    else
        SKIPPED_FILES+=("LICENSE"); (( skipped += 1 ))
    fi
elif [[ ! -e "${TARGET}/LICENSE" ]]; then
    warn "No bundled text for '${VARS[LICENSE_ID]}'. Fetch it from https://spdx.org/licenses/${VARS[LICENSE_ID]}.html and save it as LICENSE."
fi

fi  # end of the full scaffold; --add-feature writes only the modules above

# --- Record the answers for later replays ------------------------------------
if (( ! DRY_RUN )); then
    mkdir -p "${TARGET}/.template"
    {
        printf '# Generated by TemplateRepository bootstrap.sh on %s\n' "$(date -Iseconds)"
        printf '# Replay with: scripts/bootstrap.sh --target <dir> --answers <this file>\n'
        for key in $(printf '%s\n' "${!VARS[@]}" | sort); do
            printf '%s="%s"\n' "$key" "${VARS[$key]}"
        done
    } > "${TARGET}/.template/answers.env"
fi

# ---------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------
printf '\n'
log "${C_GREEN}Wrote ${written} file(s)${C_OFF}, skipped ${skipped} existing."
if (( skipped > 0 )); then
    printf '%sExisting files left untouched (use --force to overwrite):%s\n' "${C_DIM}" "${C_OFF}"
    printf '  %s\n' "${SKIPPED_FILES[@]}"
fi

if (( ! DRY_RUN )); then
    # A run that wrote nothing — the documented way to pull template fixes into a
    # repository that already exists — leaves WRITTEN_FILES empty. The "${a[@]:-}"
    # idiom would hand grep a single empty filename, and grep exits 2 on a file it
    # cannot open and 1 when nothing matches; under `set -e` with pipefail either
    # one aborted the script here, so a successful merge run exited non-zero after
    # printing its summary. Guard on the length and swallow the no-match status.
    declare -i leftover=0 todos=0
    if (( ${#WRITTEN_FILES[@]} > 0 )); then
        leftover="$(unresolved_placeholders "${WRITTEN_FILES[@]}" | wc -l)"
        if (( leftover > 0 )); then
            warn "${leftover} unresolved {{PLACEHOLDER}} occurrence(s) remain in the rendered files:"
            unresolved_placeholders "${WRITTEN_FILES[@]}" | sed 's/^/    /' >&2
        fi
        todos="$({ grep -Io 'TODO(template)' "${WRITTEN_FILES[@]}" 2>/dev/null || true; } | wc -l)"
    fi
    printf '\n%sNext steps%s\n' "${C_BOLD}" "${C_OFF}"
    if [[ -n "$ADD_ARG" ]]; then
        printf '  1. cd %s && git status      # review what %s added\n' "$TARGET" "${NEW_FEATURES[*]}"
        printf '  2. make todo                  # %s section(s) the new files ask you to fill in\n' "$todos"
        printf '  3. git add -A && git commit -s -m "chore: add %s from TemplateRepository"\n' "${NEW_FEATURES[*]}"
        printf '\n'
        exit 0
    fi
    printf '  1. cd %s\n' "$TARGET"
    printf '  2. git init && git add -A && git commit -s -m "chore: scaffold from TemplateRepository"\n'
    printf '  3. make setup && make install-hooks\n'
    printf '  4. make todo          # %s documentation sections to fill in\n' "$todos"
    printf '  5. %s/scripts/openssf-audit.sh %s   # badge readiness report\n' "$TEMPLATE_ROOT" "$TARGET"
    printf '\n'
fi
