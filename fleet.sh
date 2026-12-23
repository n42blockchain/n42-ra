#!/bin/bash
# fleet.sh [SECONDS]: a throwaway chain of four members of Profile 1 on this machine. One of them is killed without a
# warning and started again. All have to agree on every final block, and the killed one has to get back to the others.
# It needs `./build.sh release`, and the ports from BASE on (27120).
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

seconds=${1:-60} base=${BASE:-27120}
program=$PWD/build/release/n42 follow=$PWD/build/release/follow
folder=$(mktemp -d "${TMPDIR:-/tmp}/n42-ra-fleet.XXXXXX")
members=() # process ids
end() { kill -KILL "${members[@]}" 2> /dev/null || true; wait 2> /dev/null || true; [ -n "${KEEP:-}" ] || rm -rf "$folder"; }
trap end EXIT
fail() { echo "FLEET FAILED: $1" >&2; tail -n 5 "$folder"/log-* >&2; exit 1; }

"$program" init testdata/genesis/plain.json "$folder" 4 7742 5
# start MEMBER [OPTION...]
start() {
  local me=$1 others=() at; shift
  for at in 0 1 2 3; do [ "$at" = "$me" ] || others+=("127.0.0.1:$((base + at))"); done
  "$program" "$folder/genesis.json" "$folder/member-$me" "$folder/keys-$me" "127.0.0.1:$((base + me))" "$@" "${others[@]}" \
    >> "$folder/log-$me" 2>&1 & members[me]=$!
}
last() { awk '$1 == "final" { n = $2 } END { print n + 0 }' "$folder/log-$1"; }

for me in 0 1 2 3; do start $me --floor 0; done
sleep $((seconds / 3))
[ "$(last 2)" -gt 0 ] || fail "no block is final"
kill -KILL "${members[2]}"; wait "${members[2]}" 2> /dev/null || true
before=$(last 2)
sleep $((seconds / 6))
start 2
sleep $((seconds / 2))
# Another program runs all blocks again from genesis, and checks every seal, result and root.
name=$(awk '$1 == "listens" { print $NF; exit }' "$folder/log-1")
timeout 60 "$follow" --live "$folder/genesis.json" "127.0.0.1:$((base + 1))/$name" "$before" > "$folder/log-follow" 2>&1 \
  || fail "follow finds something else"
for me in 0 1 2 3; do kill -0 "${members[me]}" 2> /dev/null || fail "member $me has ended"; done

# The same number with two hashes is a fork.
[ -z "$(awk '$1 == "final" { print $2, $3 }' "$folder"/log-* | sort -u | awk '{ print $1 }' | uniq -d)" ] || fail "FORK"
heights=($(last 0) $(last 1) $(last 2) $(last 3))
echo "final blocks: ${heights[*]}; member 2 was killed after $before"
[ "${heights[2]}" -gt "$before" ] || fail "member 2 didn't go on"
[ $((heights[0] - heights[2])) -le 5 ] || fail "member 2 is behind"
[ "${heights[0]}" -ge $((seconds / 4)) ] || fail "the chain is slow"
grep -h '^odd' "$folder"/log-* | sort | uniq -c | head -n 20
tail -n 2 "$folder/log-follow"
echo "no fork"
