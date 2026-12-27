#!/bin/sh
# Checks formatting, Markdown and every Blood sample. Checks the files on disk, not only what is
# staged.
# usage: scripts/check.sh           everything, including tests
#        scripts/check.sh --quick   skip the tests
#        scripts/check.sh --fix     fix formatting, then stop
set -eu

mode=${1:-}
case $mode in
    '' | --quick | --fix) ;;
    *) echo "usage: scripts/check.sh [--quick | --fix]" >&2; exit 2 ;;
esac

cd "$(git rev-parse --show-toplevel)"
PATH=$PATH:$HOME/.blood/bin
failed=0
problem() { echo "check: $1" >&2; failed=1; }
need() { command -v "$1" >/dev/null || { echo "check: install $1 first: $2" >&2; exit 1; }; }
need rumdl https://github.com/rvben/rumdl

text_files=$(git grep -Il '' || true)
samples=$(git ls-files 'package.blood' '*/package.blood')

if [ "$mode" = --fix ]; then
    echo "$text_files" | while IFS= read -r file; do
        perl -pi -e 's/[ \t\r]+(?=\n?\z)//' "$file"
        [ -z "$(tail -c 1 "$file")" ] || echo >> "$file"
    done
    rumdl fmt .
    exit
fi

# Blood has no formatter yet, so these cover its source files too.
git grep -nIE "[[:blank:]$(printf '\r')]+\$" && problem "trailing spaces or Windows line endings"
git grep -nI "$(printf '\t')" -- '*.blood' && problem "tabs in Blood source"
while IFS= read -r file; do
    [ -z "$(tail -c 1 "$file")" ] || problem "$file has no final newline"
done <<EOF
$text_files
EOF
rumdl check . || problem "Markdown lint"
rumdl fmt --check . >/dev/null || problem "Markdown formatting"
[ "$failed" -eq 0 ] || echo "check: scripts/check.sh --fix corrects formatting" >&2

# Hooks run with Git's own variables set. Clear them so they can't reach Blood or the tests.
# shellcheck disable=SC2046
unset $(git rev-parse --local-env-vars)

[ -z "$samples" ] || need blood https://github.com/anomalyco/blood#get-started
own_store=${BLOOD_STD_STORE:-}
for package in $samples; do
    sample=$(dirname "$package")
    echo "== $sample"
    unset BLOOD_STD_STORE
    # `.std-store` names the changed standard library a sample needs, under ~/.cache.
    if [ -f "$sample/.std-store" ]; then
        BLOOD_STD_STORE=${own_store:-$HOME/.cache/$(cat "$sample/.std-store")}
        export BLOOD_STD_STORE
        if [ ! -d "$BLOOD_STD_STORE" ]; then
            problem "$sample needs a changed Blood. Build it first: $sample/README.md"
            continue
        fi
    fi
    (cd "$sample" && blood check && blood lint) || problem "$sample: check or lint"
    [ "$mode" = --quick ] || (cd "$sample" && blood test) || problem "$sample: tests"
done

exit "$failed"
