#!/bin/sh
# Check the selected revision without signing, rewriting or publishing.
set -eu

fail() {
    printf 'Archive stopped: %s\n' "$1" >&2
    exit 1
}

ref=refs/heads/main
[ "${GITHUB_REF:?}" = "$ref" ] || fail "dispatch from main only"
[ "$(git symbolic-ref HEAD)" = "$ref" ] || fail "expected a local main branch"
git diff --cached --quiet HEAD -- || fail "index differs from HEAD"

# Filtering changes commit IDs. Compare the tracked paths, modes and blob
# IDs outside the three generated outputs instead of comparing new commits.
archive="archive/${GITHUB_REPOSITORY##*/}.tar.gz"
snapshot="${RUNNER_TEMP:?}/archive-input"
git ls-files --stage -z -- . ":(exclude)$archive" \
    ":(exclude)$archive.sha256" ":(exclude)$archive.sig" > "$snapshot.current"
case $1 in
    start)
        [ "$(git rev-parse HEAD)" = "${GITHUB_SHA:?}" ] || fail "checkout differs from dispatch"
        mv "$snapshot.current" "$snapshot"
        ;;
    publish)
        cmp -s "$snapshot" "$snapshot.current" || fail "source changed during archival"
        ;;
    *) fail "expected start or publish" ;;
esac

# Check last to minimize the gap. This cannot lock main against later pushes.
tip=$(git ls-remote --exit-code origin "$ref") || fail "cannot read remote main"
[ "$tip" = "$(printf '%s\t%s' "${GITHUB_SHA:?}" "$ref")" ] ||
    fail "main changed since dispatch, start a new run"
