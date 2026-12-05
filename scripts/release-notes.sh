#!/bin/sh
# Prints the CHANGELOG.md section for a version, without its heading.
#
#   scripts/release-notes.sh 0.2.0

set -eu

[ $# -eq 1 ] || { echo "usage: $0 <version>" >&2; exit 64; }
version="${1#v}"

notes="$(awk -v v="$version" '
    index($0, "## [" v "]") == 1 { found = 1; next }
    found && /^## \[/ { exit }
    found { print }
' CHANGELOG.md)"

[ -n "$(printf '%s' "$notes" | tr -d '[:space:]')" ] || {
    echo "error: no CHANGELOG.md entry for ${version}" >&2
    exit 1
}
printf '%s\n' "$notes"
