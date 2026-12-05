# shellcheck shell=bash
# Sourced by fetch-sherpa.sh and source-bundle.sh: reads components.txt.
#   components            -> prints "name|spdx|url|ref|files|role" lines, trimmed
#   fetch_tree NAME URL REF DIR [--full]
#                         -> DIR holds the commit as FETCH_HEAD (blobs on demand
#                            unless --full)
components() {
    grep -v '^\s*#' "$HERE/components.txt" | grep -v '^\s*$' | sed 's/\s*|\s*/|/g; s/^\s*//; s/\s*$//'
}
fetch_tree() {
    local url=$2 ref=$3 dir=$4 filter=--filter=blob:none
    [ "${5:-}" = --full ] && filter=
    if [ ! -d "$dir/.git" ]; then
        git init -q "$dir"
    fi
    git -C "$dir" fetch -q --depth 1 $filter "$url" "$ref"
}
