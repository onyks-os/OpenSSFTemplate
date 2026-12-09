#!/usr/bin/env bash
#
# features.sh — optional modules, chosen when a repository is scaffolded.
#
# A module is a directory under template/features/<name>/:
#
#   feature.env        metadata (below); parsed, never sourced
#   common/            files written for every profile
#   <profile>/         files written only for that profile; a file here replaces
#                      the file of the same name in common/
#   default/           files written for every profile that has no directory of
#                      its own here — typically a skeleton to fill in, where one
#                      profile has a working implementation
#
# Inside common/ or <profile>/, a file named <path>.append is not written: its
# rendered content is added to the end of <path> under a `# Module: <name>` line,
# once. That is how a module extends a file it does not own — lines for
# .gitignore, a [package.metadata.*] table for Cargo.toml — without the file
# naming the module when the module is absent.
#
# feature.env keys:
#
#   TITLE            one line, shown in the picker
#   DESCRIPTION      one sentence: what the module adds and what it costs
#   PROFILES         profiles it supports; empty means every profile
#   REQUIRES         modules it cannot work without; added automatically
#   PRESETS          presets that include it: standard, full (minimal has none)
#   PRESET_PROFILES  when set, presets include it only on these profiles — for a
#                    module that works everywhere but is only complete on some
#   HIDDEN           1 for support modules that are only ever pulled in by REQUIRES
#
# A module owns its files outright: nothing outside its directory names it, so
# leaving it out never leaves a dangling reference behind. Makefile fragments go
# in make/features/<name>.mk, which the generated Makefile includes by wildcard.
#
# Expects TEMPLATE_DIR, and die() from the caller.

[[ -n "${_TPL_FEATURES_SH:-}" ]] && return 0
_TPL_FEATURES_SH=1

readonly PRESETS="minimal standard full"

features_dir() { printf '%s/features' "$TEMPLATE_DIR"; }

# feature_field <name> <KEY> -> the value, unquoted; empty when absent.
feature_field() {
    local file line
    file="$(features_dir)/$1/feature.env"
    [[ -f "$file" ]] || return 1
    while IFS= read -r line; do
        [[ "$line" == "$2="* ]] || continue
        line="${line#*=}"; line="${line%\"}"; line="${line#\"}"
        printf '%s' "$line"
        return 0
    done < "$file"
    return 0
}

# all_features -> every module name, sorted, one per line.
all_features() {
    local d
    for d in "$(features_dir)"/*/; do
        [[ -f "${d}feature.env" ]] && basename "$d"
    done | LC_ALL=C sort
}

feature_exists() { [[ -f "$(features_dir)/$1/feature.env" ]]; }

# in_words <word> <space-separated list>
in_words() {
    local w
    for w in $2; do [[ "$w" == "$1" ]] && return 0; done
    return 1
}

# feature_supports <name> <profile>
feature_supports() {
    local profiles
    profiles="$(feature_field "$1" PROFILES)"
    [[ -z "$profiles" ]] || in_words "$2" "$profiles"
}

feature_hidden() { [[ "$(feature_field "$1" HIDDEN)" == 1 ]]; }

# preset_features <preset> <profile> -> the modules the preset selects.
preset_features() {
    local preset="$1" profile="$2" name only
    in_words "$preset" "$PRESETS" || die "Unknown preset '${preset}'. Available: ${PRESETS}"
    [[ "$preset" == minimal ]] && return 0
    while IFS= read -r name; do
        feature_supports "$name" "$profile" || continue
        in_words "$preset" "$(feature_field "$name" PRESETS)" || continue
        only="$(feature_field "$name" PRESET_PROFILES)"
        [[ -z "$only" ]] || in_words "$profile" "$only" || continue
        printf '%s\n' "$name"
    done < <(all_features)
}

# split_words <text> -> the text with commas turned into spaces.
split_words() { printf '%s' "${1//,/ }"; }

# resolve_features <profile> <names...> -> the closure under REQUIRES, sorted.
# Fails on an unknown module or one the profile does not support: a request
# that cannot be honoured is refused rather than quietly dropped.
resolve_features() {
    local profile="$1"; shift
    local -a queue=("$@") done_list=()
    local name req
    while (( ${#queue[@]} > 0 )); do
        name="${queue[0]}"; queue=("${queue[@]:1}")
        [[ -n "$name" ]] || continue
        in_words "$name" "${done_list[*]:-}" && continue
        feature_exists "$name" \
            || die "Unknown module '${name}'. Run: scripts/bootstrap.sh --list-features"
        feature_supports "$name" "$profile" \
            || die "Module '${name}' does not support the ${profile} profile (supports: $(feature_field "$name" PROFILES))."
        done_list+=("$name")
        for req in $(feature_field "$name" REQUIRES); do
            queue+=("$req")
        done
    done
    printf '%s\n' "${done_list[@]:-}" | sed '/^$/d' | LC_ALL=C sort
}

# check_exclusions <selected> <excluded> — an excluded module that a selected
# one requires is a contradiction, not something to resolve by guessing.
check_exclusions() {
    local selected="$1" excluded="$2" name req
    for name in $selected; do
        for req in $(feature_field "$name" REQUIRES); do
            in_words "$req" "$excluded" \
                && die "Module '${name}' requires '${req}', which was excluded. Exclude '${name}' too, or keep '${req}'."
        done
    done
    return 0
}

# list_features [profile] — the catalogue, for --list-features.
list_features() {
    local profile="${1:-}" name title profiles presets requires only
    printf '%-18s %-22s %-15s %s\n' MODULE PROFILES PRESETS DESCRIPTION
    while IFS= read -r name; do
        feature_hidden "$name" && continue
        [[ -n "$profile" ]] && ! feature_supports "$name" "$profile" && continue
        title="$(feature_field "$name" TITLE)"
        profiles="$(feature_field "$name" PROFILES)"
        presets="$(feature_field "$name" PRESETS)"
        only="$(feature_field "$name" PRESET_PROFILES)"
        requires="$(feature_field "$name" REQUIRES)"
        [[ -n "$only" && -n "$presets" ]] && presets="${presets} (${only// /,})"
        printf '%-18s %-22s %-15s %s%s\n' "$name" "${profiles:-all}" "${presets:--}" "$title" \
            "${requires:+ — needs ${requires}}"
    done < <(all_features)
}

# choose_features <profile> <preselected> -> the final selection, space-separated.
#
# whiptail when it is installed, otherwise a numbered toggle list, so the picker
# works on a bare container as well as on a desktop. TEMPLATE_NO_TUI=1 forces the
# plain list.
choose_features() {
    local profile="$1" preselected="$2" name
    local -a names=()
    while IFS= read -r name; do
        feature_hidden "$name" && continue
        feature_supports "$name" "$profile" && names+=("$name")
    done < <(all_features)
    (( ${#names[@]} > 0 )) || return 0

    if command -v whiptail >/dev/null 2>&1 && [[ -z "${TEMPLATE_NO_TUI:-}" && -n "${TERM:-}" && "${TERM}" != dumb ]]; then
        local -a items=()
        local state out
        for name in "${names[@]}"; do
            state=OFF; in_words "$name" "$preselected" && state=ON
            items+=("$name" "$(feature_field "$name" TITLE)" "$state")
        done
        out="$(whiptail --title "Modules — ${profile} profile" --separate-output \
            --checklist "Space toggles a module, Enter confirms. Required modules are added afterwards." \
            22 96 14 "${items[@]}" 3>&1 1>&2 2>&3)" || die "Module selection cancelled."
        printf '%s' "$(printf '%s' "$out" | tr '\n' ' ')"
        return 0
    fi

    local -a on=()
    local i reply n
    for name in "${names[@]}"; do
        if in_words "$name" "$preselected"; then on+=(1); else on+=(0); fi
    done
    while true; do
        printf '\n%sModules%s — toggle by number, Enter to confirm\n' "${C_BOLD:-}" "${C_OFF:-}" >&2
        for i in "${!names[@]}"; do
            printf '  %2d [%s] %-18s %s\n' "$((i + 1))" "$([[ ${on[$i]} == 1 ]] && echo x || echo ' ')" \
                "${names[$i]}" "$(feature_field "${names[$i]}" TITLE)" >&2
        done
        read -r -p "Toggle: " reply
        [[ -z "$reply" ]] && break
        for n in $(split_words "$reply"); do
            if [[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= ${#names[@]} )); then
                on[n - 1]=$(( 1 - on[n - 1] ))
            else
                printf '  ignoring "%s"\n' "$n" >&2
            fi
        done
    done
    for i in "${!names[@]}"; do
        [[ ${on[$i]} == 1 ]] && printf '%s ' "${names[$i]}"
    done
    return 0
}
