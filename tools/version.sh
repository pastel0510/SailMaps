#!/bin/sh
# The version of the commit checked out, for CI (docs/09-ci-and-release.md):
#
#     tools/version.sh [main]
#
# prints version=X.Y.N and release=R, in the form of $GITHUB_OUTPUT.
#
# X.Y.Z is the spec's Version. N is Z plus the number of commits on main's
# first-parent line since the commit that last changed that Version line, so
# every commit that lands on main gets a version higher than the one before,
# and raising X or Y in the spec starts again at X.Y.Z. With `main`, release
# is 1; otherwise (a branch or pull request) it is 0.<commits in HEAD>, which
# sorts below the main build of the same version (Harbour allows only digits,
# periods and underscores in a release).
#
# Needs the whole history (actions/checkout with fetch-depth: 0).
set -eu
cd "$(dirname "$0")/.."
SPEC=harbour-sailmaps/rpm/harbour-sailmaps.spec
if [ "$(git rev-parse --is-shallow-repository)" = true ]; then
    echo "version.sh: needs the whole history (fetch-depth: 0)" >&2; exit 1
fi
spec=$(awk '/^Version:/ { print $2; exit }' "$SPEC")
case "$spec" in
    [0-9]*.[0-9]*.[0-9]*) ;;
    *) echo "version.sh: $SPEC: Version $spec is not X.Y.Z" >&2; exit 1 ;;
esac
base=$(git log -1 --format=%H -G '^Version:' -- "$SPEC")
n=$(git rev-list --count --first-parent "$base..HEAD")
echo "version=${spec%.*}.$(( ${spec##*.} + n ))"
if [ "${1:-}" = main ]; then
    echo "release=1"
else
    echo "release=0.$(git rev-list --count HEAD)"
fi
