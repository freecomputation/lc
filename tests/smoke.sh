#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
set -eu
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
uname -s
lc list
test "$(lc run uname -s)" = Linux
echo 'PASS Linux identity'
test "$(printf 'one\ntwo\n' | lc run wc -l | tr -d '[:space:]')" = 2
echo 'PASS line count'
dd if=/dev/urandom of="$d/in" bs=65536 count=16 2>/dev/null
lc run cat <"$d/in" >"$d/out"
cmp "$d/in" "$d/out"
echo 'PASS 1 MiB binary stream'
literal='$(uname) ; *'
test "$(lc run echo 'first word' '' "$literal")" = "first word  $literal"
echo 'PASS literal arguments'
status=0
lc run unknown >"$d/out" 2>"$d/err" || status=$?
test "$status" = 64
test ! -s "$d/out"
grep -q 'unsupported program' "$d/err"
echo 'PASS exit status and stderr'
test "$(printf 'axb\na.b\n' | lc run grep -F 'a.b')" = 'a.b'
test "$(printf 'one\n-f\n' | lc run grep -F '-f')" = '-f'
status=0
lc run grep -F missing </dev/null >"$d/out" 2>"$d/err" || status=$?
test "$status" = 1
test ! -s "$d/out"
test ! -s "$d/err"
echo 'PASS fixed strings and no-match status'
