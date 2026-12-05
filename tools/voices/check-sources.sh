#!/bin/bash
# Can the source of every voices component be fetched at its pinned ref?
#
#   tools/voices/check-sources.sh
#
# Each release that ships the built-in voices also ships their complete
# source (source-bundle.sh): espeak-ng's GPL-3.0 asks for it. If any of it
# cannot be fetched, CI builds and releases without the voices (build.yml,
# docs/06-voices.md) until it can again. Prints each component that cannot
# be fetched and exits 1 if there is one. Fetches only commit objects
# (no file contents), so it takes seconds.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
. "$HERE/components.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
missing=0
while IFS='|' read -r name spdx url ref files role where; do
    if ! GIT_TERMINAL_PROMPT=0 git -c init.defaultBranch=main init -q --bare "$TMP/$name" ||
       ! GIT_TERMINAL_PROMPT=0 git -C "$TMP/$name" fetch -q --depth 1 --filter=tree:0 "$url" "$ref" 2>/dev/null; then
        echo "$name $ref: cannot be fetched from $url"
        missing=1
    fi
done < <(components)
exit $missing
