#!/bin/sh
# Exercise the standalone compiler and its generated IR with local tools.
set -eu

root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
scratch=$(mktemp -d)
trap 'rm -rf -- "$scratch"' 0
cd "$scratch"

compile() {
  "${SBCL:-sbcl}" --script "$root/src/lcc-cli.lisp" "$@"
}

check_status() {
  expected=$1
  shift
  status=0
  "$@" || status=$?
  if [ "$status" -ne "$expected" ]; then
    printf 'Expected exit status %s, got %s from %s\n' "$expected" "$status" "$1" >&2
    exit 1
  fi
}

printf '%s\n' 'int main(void) { return 42; }' > 'sample with spaces.c'
compile 'sample with spaces.c' > sample.ll 2> diagnostics
test ! -s diagnostics
"${LLVM_AS:-llvm-as}" sample.ll -o sample.bc
check_status 42 "${LLI:-lli}" sample.bc

printf '%s\n' 'int main() { return -1; }' | compile - > stdin.ll 2> diagnostics
test ! -s diagnostics
"${LLVM_AS:-llvm-as}" stdin.ll -o stdin.bc
check_status 255 "${LLI:-lli}" stdin.bc

cp 'sample with spaces.c' ./-source.c
compile -- -source.c > escaped.ll 2> diagnostics
test ! -s diagnostics
cmp sample.ll escaped.ll

compile --help > usage 2> diagnostics
grep -q '^Usage:' usage
test ! -s diagnostics

check_status 2 compile > invalid.ll 2> diagnostics
test ! -s invalid.ll
grep -q '^Usage:' diagnostics

check_status 1 compile missing.c > invalid.ll 2> diagnostics
test ! -s invalid.ll
grep -q 'missing.c' diagnostics

printf '%s\n' 'int main() { return x; }' | check_status 1 compile - > invalid.ll 2> diagnostics
test ! -s invalid.ll
grep -q '^lcc: <stdin>:1:21:' diagnostics

printf '%s\n' 'lcc: CLI and LLVM smoke checks passed.'
