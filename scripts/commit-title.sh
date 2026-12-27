#!/bin/sh
# Checks a commit message: one Conventional Commits title, with no body or trailers.
# usage: scripts/commit-title.sh MESSAGE_FILE
set -eu

fail() {
    echo "commit title: $1" >&2
    echo "Example: feat(kdbx-reader): open key files" >&2
    exit 1
}

# With an editor, Git removes its own comment lines after this hook. With `git commit -m`, a line
# that starts with # is part of the message.
if [ "${GIT_EDITOR:-}" = ":" ]; then
    message=$(cat "$1")
else
    message=$(sed -e '/^# -* >8 -*$/,$d' -e '/^#/d' "$1")
fi

[ -n "$message" ] || fail "write a title"
[ "$(printf '%s\n' "$message" | wc -l)" -eq 1 ] || fail "use one title only, without a body or trailers"

types='build|chore|ci|docs|feat|fix|perf|refactor|revert|style|test'
printf '%s\n' "$message" | grep -Eq "^($types)(\([a-z0-9]+(-[a-z0-9]+)*\))?!?: " ||
    fail "start with type: or type(scope): using one of $(echo "$types" | tr '|' ' ')"
printf '%s\n' "$message" | grep -Eq '^[^:]*: [^[:space:]]' || fail "write a description after one space"
printf '%s\n' "$message" | grep -Eq '[[:space:].]$' && fail "remove the final period or space"

# Characters, not bytes: drop UTF-8 continuation bytes before counting.
length=$(printf '%s' "$message" | LC_ALL=C tr -d '\200-\277' | wc -c)
[ "$length" -le 72 ] || fail "limit the title to 72 characters, not $((length))"
