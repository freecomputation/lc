#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-only
# Run with make test-client on NetBSD or Linux. All traffic ends in a stub.
set -eu
cd "$(dirname "$0")/.."
umask 077
LC_ALL=C
export LC_ALL
tmp=$(mktemp -d "${TMPDIR:-/tmp}/lc.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
export LC_TEST_DIR="$tmp"
cat >"$tmp/ssh" <<'EOF'
#!/bin/sh
set -eu
printf 'x' >>"$LC_TEST_DIR/calls"
[ "$1" = -T ]
shift
for opt in BatchMode=yes StrictHostKeyChecking=yes ClearAllForwardings=yes ForwardAgent=no ForwardX11=no ConnectTimeout=10; do
    [ "$1" = -o ] && [ "$2" = "$opt" ] || exit 91
    shift 2
done
[ "$#" = 3 ] && [ "$1" = lc-linux ] && [ "$2" = LC1 ] || exit 92
printf '%s' "$3" >"$LC_TEST_DIR/argv"
if [ -f "$LC_TEST_DIR/interrupt" ]; then
    dd bs=1 count=8 2>/dev/null
    exit 255
fi
cat
EOF
chmod 700 "$tmp/ssh"
export PATH="$tmp:/bin:/usr/bin"
[ "$(command -v ssh)" = "$tmp/ssh" ]
: >"$tmp/calls"
reject() {
    code=$1
    shift
    status=0
    ./lc "$@" </dev/null >"$tmp/out" 2>"$tmp/err" || status=$?
    [ "$status" = "$code" ] && [ ! -s "$tmp/out" ] && [ -s "$tmp/err" ] || exit 1
}
reject 64 list extra
reject 64 run
set -- cat
i=1
while [ "$i" -lt 64 ]; do set -- "$@" x; i=$((i + 1)); done
reject 64 run "$@" x
long=$(awk 'BEGIN {for (i=0;i<4095;i++) printf "a"}')
reject 65 run "${long}a"
[ ! -s "$tmp/calls" ]
./lc run "$@" </dev/null
[ "$(wc -c <"$tmp/argv")" -eq 260 ]
./lc run "$long" </dev/null
[ "$(wc -c <"$tmp/argv")" -eq 8192 ]
./lc list </dev/null
[ "$(cat "$tmp/argv")" = 406c69737400 ]
./lc run t 'a b' '' '$*' "$(printf '\377')" </dev/null
[ "$(cat "$tmp/argv")" = 74006120620000242a00ff00 ]
# A partial result must never cause an implicit retry or poison a fresh stream.
printf 'abc\000\377xyz' >"$tmp/prefix"
cat "$tmp/prefix" >"$tmp/input"
dd if=/dev/zero bs=8192 count=128 >>"$tmp/input" 2>/dev/null
cat "$tmp/prefix" >>"$tmp/input"
: >"$tmp/interrupt"
status=0
./lc run cat <"$tmp/input" >"$tmp/out" || status=$?
[ "$status" = 255 ]
cmp "$tmp/prefix" "$tmp/out"
rm "$tmp/interrupt"
./lc run cat <"$tmp/input" >"$tmp/out"
cmp "$tmp/input" "$tmp/out"
[ "$(cat "$tmp/calls")" = xxxxxx ]
echo 'lc offline client checks passed'
