#!/bin/bash
# Use the Bash and command-line tools included with macOS.
set -e -o pipefail

root=$(cd -P -- "$(dirname -- "$0")/.." && pwd)
originals="$root/skills"
cache="$root/.cache"
lockfile="$root/skills.lock.json"
destination="$HOME/.agents/skills"
codex_home="${CODEX_HOME:-$HOME/.codex}"
instructions_source="$root/AGENTS.md"
instructions_target="$codex_home/AGENTS.md"
instructions_action=create
instructions_before=''
name_pattern='^[a-z0-9]+(-[a-z0-9]+)*$'
path_pattern='^[a-z0-9]+(-[a-z0-9]+)*(/[a-z0-9]+(-[a-z0-9]+)*)*$'
commit_pattern='^[0-9a-f]{40}$'

fail() {
    printf 'ai-skills: %s\n' "$*" >&2
    exit 1
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        -h|--help)
            printf 'Usage: %s [--destination DIRECTORY]\n' "$0"
            printf 'Default skill destination: %s\n' "$HOME/.agents/skills"
            printf 'Instructions destination: %s\n' "$instructions_target"
            exit 0
            ;;
        --destination)
            [[ $# -ge 2 && -n $2 && $2 != --* ]] || fail 'Provide a directory after --destination.'
            destination=$2
            shift
            ;;
        *) fail 'Use --help for usage.' ;;
    esac
    shift
done

choose_instructions_action() {
    local override="$codex_home/AGENTS.override.md"
    local source_size choice
    [[ -s $instructions_source ]] || fail "Instructions are missing or empty: $instructions_source"
    if [[ -s $override ]]; then
        printf 'Codex loads this override before AGENTS.md: %s\n' "$override" >&2
    fi
    if [[ ! -e $instructions_target && ! -L $instructions_target ]]; then return; fi
    [[ -f $instructions_target ]] || fail "Expected a regular instructions file: $instructions_target"

    source_size=$(wc -c < "$instructions_source")
    if tail -c "$((source_size))" -- "$instructions_target" | cmp -s -- "$instructions_source" -; then
        printf 'Current repository instructions are already installed: %s\n' "$instructions_target"
        instructions_action=skip
        return
    fi

    [[ -t 0 ]] || fail "Existing instructions differ: $instructions_target. Run the installer in a terminal to choose how to proceed."
    instructions_before=$(shasum -a 256 < "$instructions_target")
    printf 'Existing instructions differ: %s\n' "$instructions_target" >&2
    if [[ -L $instructions_target ]]; then
        printf 'Overwrite and append replace this symbolic link with a regular file.\n' >&2
    fi
    printf '  1) Overwrite with the repository instructions (back up the existing file)\n' >&2
    printf '  2) Skip and keep the existing instructions\n' >&2
    printf '  3) Append the repository instructions (back up the existing file)\n' >&2
    while true; do
        printf 'Choose [1/2/3]: ' >&2
        IFS= read -r choice || fail 'No instructions option selected.'
        case "$choice" in
            1) instructions_action=overwrite; return ;;
            2) instructions_action=skip; printf 'Existing instructions kept: %s\n' "$instructions_target"; return ;;
            3) instructions_action=append; return ;;
            *) printf 'Enter 1, 2, or 3.\n' >&2 ;;
        esac
    done
}

install_instructions() (
    local staged backup
    if [[ $instructions_action == skip ]]; then exit 0; fi
    mkdir -p -- "$codex_home"
    staged=$(mktemp "$codex_home/.ai-skills-agents.XXXXXX")
    trap 'rm -f -- "$staged"' EXIT

    if [[ $instructions_action == create ]]; then
        cat "$instructions_source" > "$staged"
        [[ ! -e $instructions_target && ! -L $instructions_target ]] || fail "Instructions appeared during installation. Run the installer again."
        ln -h -- "$staged" "$instructions_target" || fail "Could not create instructions: $instructions_target"
    else
        [[ -f $instructions_target && $(shasum -a 256 < "$instructions_target") == "$instructions_before" ]] ||
            fail 'Existing instructions changed. Run the installer again.'
        backup=$(mktemp "$codex_home/AGENTS.md.backup.XXXXXX")
        cp -p -- "$instructions_target" "$backup"
        printf 'Backed up existing instructions: %s\n' "$backup"
        cp -p -- "$backup" "$staged"
        if [[ $instructions_action == append ]]; then
            printf '\n\n' >> "$staged"
            cat "$instructions_source" >> "$staged"
        else
            cat "$instructions_source" > "$staged"
        fi
        [[ $(shasum -a 256 < "$backup") == "$instructions_before" ]] && cmp -s -- "$backup" "$instructions_target" ||
            fail 'Existing instructions changed. Run the installer again.'
        mv -fh -- "$staged" "$instructions_target"
    fi
    printf 'Installed instructions: %s\n' "$instructions_target"
)

choose_instructions_action

names=()
locations=()

register_skill() {
    local location=$1 name existing
    name=${location##*/}
    [[ $name =~ $name_pattern ]] || fail "Invalid skill name: $name"
    for existing in "${names[@]}"; do
        [[ $existing != "$name" ]] || fail "Duplicate skill name: $name"
    done
    names+=("$name")
    locations+=("$location")
}

lock_value() {
    /usr/bin/plutil -extract "$1" raw -expect "$2" -o - "$lockfile"
}

read_git() {
    git -C "$1" -c core.hooksPath=/dev/null "${@:2}"
}

fetch_skills() (
    local pack=$1 url=$2 commit=$3
    shift 3
    local staging entry folder header filename mode blob_type object relative

    mkdir -p -- "${pack%/*}"
    mkdir -- "$pack.lock" 2>/dev/null || fail "Could not lock the cache for $commit: $pack.lock"
    staging=''
    trap 'if [[ -n $staging ]]; then rm -rf -- "$staging"; fi; rmdir -- "$pack.lock"' EXIT
    staging=$(mktemp -d "$cache/fetch.XXXXXX")
    read_git "$staging" init --quiet
    printf 'Fetching %s at %.12s\n' "$url" "$commit"
    read_git "$staging" fetch --quiet --depth=1 --no-tags "$url" "$commit"
    [[ $(read_git "$staging" rev-parse FETCH_HEAD) == "$commit" ]] || fail "Unexpected Git commit from $url"

    for folder in "$@"; do
        read_git "$staging" ls-tree -r -z "$commit" -- "$folder" > "$staging/entries"
        while IFS= read -r -d '' entry; do
            header=${entry%%$'\t'*}
            filename=${entry#*$'\t'}
            read -r mode blob_type object <<< "$header"
            [[ $blob_type == blob && ( $mode == 100644 || $mode == 100755 ) ]] || fail "Expected a regular file: $filename"
            [[ $filename == "$folder/"* ]] || fail "Unexpected Git path: $filename"
            relative=${filename#"$folder/"}
            mkdir -p -- "$staging/files/$folder/$(dirname -- "$relative")"
            read_git "$staging" cat-file blob "$object" > "$staging/files/$filename"
            if [[ $mode == 100755 ]]; then chmod 755 -- "$staging/files/$filename"; fi
        done < "$staging/entries"
        [[ -f $staging/files/$folder/SKILL.md ]] || fail "SKILL.md is missing from $folder at $commit"
    done
    for folder in "$@"; do
        if [[ ! -e $pack/$folder ]]; then
            mkdir -p -- "$pack/$(dirname -- "$folder")"
            mv -- "$staging/files/$folder" "$pack/$folder"
        fi
    done
)

for original in "$originals"/*; do
    if [[ -f $original/SKILL.md ]]; then register_skill "$original"; fi
done

source_count=$(lock_value sources array) || fail 'Unable to read the sources array from skills.lock.json.'
for ((i = 0; i < source_count; i++)); do
    url=$(lock_value "sources.$i.url" string)
    commit=$(lock_value "sources.$i.commit" string)
    [[ $url == https://* && $commit =~ $commit_pattern ]] || fail "Expected an HTTPS Git URL and a full commit SHA: $url"
    checksum=$(printf '%s' "$url" | shasum -a 256)
    pack="$cache/${checksum:0:16}/$commit"
    path_count=$(lock_value "sources.$i.paths" array)
    missing=()
    for ((j = 0; j < path_count; j++)); do
        folder=$(lock_value "sources.$i.paths.$j" string)
        [[ $folder =~ $path_pattern ]] || fail "Invalid skill path: $folder"
        register_skill "$pack/$folder"
        if [[ ! -f $pack/$folder/SKILL.md ]]; then
            [[ ! -e $pack/$folder ]] || fail "Incomplete cache. Move this directory aside and retry: $pack/$folder"
            missing+=("$folder")
        fi
    done
    if [[ ${#missing[@]} -gt 0 ]]; then fetch_skills "$pack" "$url" "$commit" "${missing[@]}"; fi
done

changes=()
conflicts=()
for ((i = 0; i < ${#names[@]}; i++)); do
    name=${names[i]}
    location=${locations[i]}
    link="$destination/$name"
    current=''
    if [[ -L $link ]]; then current=$(readlink -- "$link"); fi
    case "$current" in
        "$location") printf 'Already linked: %s\n' "$name" ;;
        "$originals/$name"|"$cache/"*"/$name") changes+=("$i") ;;
        *)
            if [[ ! -e $link && ! -L $link ]]; then
                changes+=("$i")
            elif [[ -d $link ]] && diff -qr -x .DS_Store "$link/" "$location/" >/dev/null; then
                printf 'Matching installation kept: %s\n' "$name"
            else
                conflicts+=("$link")
            fi
            ;;
    esac
done
if [[ ${#conflicts[@]} -gt 0 ]]; then
    printf 'Existing skills differ. Move them out of the scan directory and retry:\n' >&2
    printf '  %s\n' "${conflicts[@]}" >&2
    exit 1
fi

mkdir -p -- "$destination"
for i in "${changes[@]}"; do
    name=${names[i]}
    link="$destination/$name"
    if [[ -L $link ]]; then
        (
            stage=$(mktemp -d "$destination/.ai-skills.XXXXXX")
            trap 'rm -rf -- "$stage"' EXIT
            ln -s -- "${locations[i]}" "$stage/$name"
            mv -fh -- "$stage/$name" "$link"
        )
    else
        ln -sh -- "${locations[i]}" "$link"
    fi
    printf 'Linked: %s\n' "$name"
done

install_instructions
