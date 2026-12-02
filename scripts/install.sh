#!/bin/bash
# Use the Bash and command-line tools included with macOS.
set -e -o pipefail

root=$(cd -P -- "$(dirname -- "$0")/.." && pwd)
originals="$root/skills"
cache="$root/.cache"
lockfile="$root/skills.lock.json"
destination="$HOME/.agents/skills"
codex_home="${CODEX_HOME:-$HOME/.codex}"
with_instructions=false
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
            printf 'Usage: %s [--destination DIRECTORY] [--with-instructions]\n' "$0"
            printf 'Default skill destination: %s\n' "$HOME/.agents/skills"
            printf 'Instructions destination with --with-instructions: %s\n' "$codex_home/AGENTS.md"
            exit 0
            ;;
        --destination)
            [[ $# -ge 2 && -n $2 && $2 != --* ]] || fail 'Provide a directory after --destination.'
            destination=$2
            shift
            ;;
        --with-instructions) with_instructions=true ;;
        *) fail 'Use --help for usage.' ;;
    esac
    shift
done

check_instructions() {
    local source="$root/AGENTS.md"
    local target="$codex_home/AGENTS.md"
    local override="$codex_home/AGENTS.override.md"
    [[ -s $source ]] || fail "Instructions are missing or empty: $source"
    if [[ -s $override ]] && ! cmp -s -- "$source" "$override"; then
        fail "Active override takes precedence: $override. Review it before installing instructions."
    fi
    if [[ -e $target || -L $target ]]; then
        [[ -f $target ]] && cmp -s -- "$source" "$target" ||
            fail "Existing instructions differ: $target. Merge the changes manually."
    fi
}

install_instructions() (
    local target="$codex_home/AGENTS.md" staged
    check_instructions
    if [[ -f $target ]]; then
        printf 'Matching instructions kept: %s\n' "$target"
        exit 0
    fi
    mkdir -p -- "$codex_home"
    staged=$(mktemp "$codex_home/.ai-skills-agents.XXXXXX")
    trap 'rm -f -- "$staged"' EXIT
    cat "$root/AGENTS.md" > "$staged"
    # Publish the completed copy without replacing a file created concurrently.
    ln -h -- "$staged" "$target" || fail "Could not create instructions: $target"
    printf 'Installed instructions: %s\n' "$target"
)

if $with_instructions; then check_instructions; fi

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

if $with_instructions; then install_instructions; fi
