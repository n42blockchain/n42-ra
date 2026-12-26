#!/bin/bash
# fleet.sh [SECONDS]: a throwaway chain of MEMBERS (4) members of Profile 1 on this machine, which gets RATE (50) transfers per
# second. For most of the time one member after the other is killed without a warning, at random moments that follow from
# SEED, and started again. All have to agree on every final block and to come together in the end, and `follow` has to find
# the same results.
# One more node has no key of a member. It is killed like the others, has to follow them, and may sign nothing.
# With LINE=1 each member knows only the ones before and after it, only the first gets the transfers, and only the last is killed. So all that others hear
# was passed on.
# It needs `./build.sh release`, and one port more than members from BASE on (27120).
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

seconds=${1:-60} rate=${RATE:-50} base=${BASE:-27120}
program=$PWD/build/release/n42 follow=$PWD/build/release/follow
SECONDS=0 RANDOM=${SEED:=$(date +%s)}
echo "seed $SEED"
folder=$(mktemp -d "${TMPDIR:-/tmp}/n42-ra-fleet.XXXXXX")
many=${MEMBERS:-4}; all=($(seq 0 $((many - 1))))
nodes=("${all[@]}" "$many") members=() before=("${nodes[@]/*/0}") load= # process ids
end() { kill -KILL "${members[@]}" $load 2> /dev/null || true; wait 2> /dev/null || true; [ -n "${KEEP:-}" ] && echo "kept $folder" || rm -rf "$folder"; }
trap end EXIT
fail() { echo "FLEET FAILED: $1" >&2; tail -n 5 "$folder"/log-* >&2; exit 1; }

"$program" init testdata/genesis/plain.json "$folder" "$many" 7742 5
mapfile -t names < "$folder/names"
echo "network $(od -An -v -tx1 -N32 /dev/urandom | tr -d ' \n')" > "$folder/keys-$many"
# start MEMBER [OPTION...]
start() {
  local me=$1 others=() at; shift
  for at in "${all[@]}"; do [ "$at" = "$me" ] || { [ -n "${LINE:-}" ] && [ $(((at - me) ** 2)) -gt 1 ]; } || others+=("127.0.0.1:$((base + at))${names[at]:+/${names[at]}}"); done
  "$program" "$folder/genesis.json" "$folder/member-$me" "$folder/keys-$me" "127.0.0.1:$((base + me))" --open "$@" "${others[@]}" \
    >> "$folder/log-$me" 2>&1 & members[me]=$!
}
last() { awk '$2 == "final" { n = $3 } END { print n + 0 }' "$folder/log-$1"; }

for me in "${all[@]}"; do start $me --new; done
start "$many"
# All get them, as any may be dead for a while.
"$program" load "$folder" "$rate" $((seconds / 2)) $((seconds * 7 / 20)) $(for at in $([ -n "${LINE:-}" ] && echo 0 || echo "${all[@]}"); do echo "127.0.0.1:$((base + at))"; done) \
  > "$folder/log-load" 2>&1 & load=$!
sleep 10
for me in "${all[@]}"; do [ "$(last $me)" -gt 0 ] || fail "no block is final"; done
kills=0
while [ $SECONDS -lt $((seconds * 3 / 4)) ]; do
  me=$([ -n "${LINE:-}" ] && echo $((many - 1)) || echo $((RANDOM % ${#nodes[@]})))
  kill -KILL "${members[me]}" 2> /dev/null || fail "member $me has ended by itself"
  wait "${members[me]}" 2> /dev/null || true
  before[me]=$(last $me) kills=$((kills + 1))
  sleep $((RANDOM % 3)).$((RANDOM % 10))
  start $me
  # Also so soon that it hasn't caught up yet, or not even started.
  sleep $((RANDOM % 4)).$((RANDOM % 10))
done
sleep $((seconds - SECONDS))
wait "$load" || fail "the transfers"
# Another program runs all blocks again from genesis, and checks every seal, result and root.
height=$(last 1)
timeout 60 "$follow" "$folder/genesis.json" "$folder/member-1/archive" > "$folder/log-follow" 2>&1 || fail "follow finds something else"
[ "$(awk '/ transactions, all as recorded$/ { print $1 }' "$folder/log-follow")" -ge "$height" ] || fail "follow had not all blocks"
sent=$(awk '$1 == "sent" { print $2 }' "$folder/log-load")
grep -q "with $sent transactions" "$folder/log-follow" || { cat "$folder/log-load"; tail -n 3 "$folder/log-follow"; fail "not all transfers are final"; }
for me in "${nodes[@]}"; do kill -0 "${members[me]}" 2> /dev/null || fail "member $me has ended"; done

# The same number with two hashes is a fork.
[ -z "$(awk '$2 == "final" { print $3, $4 }' "$folder"/log-* | sort -u | awk '{ print $1 }' | uniq -d)" ] || fail "FORK"
heights=($(for me in "${nodes[@]}"; do last "$me"; done))
echo "final blocks: ${heights[*]}; $kills kills"
newest=$(printf '%s\n' "${heights[@]}" | sort -n | tail -n 1)
for me in "${nodes[@]}"; do
  [ "${heights[me]}" -gt "${before[me]}" ] || fail "member $me didn't go on"
  [ $((newest - heights[me])) -le 5 ] || fail "member $me is behind"
done
! grep -q "for the first time\|may sign\| [1-9][0-9]* votes sent" "$folder/log-$many" || fail "who is no member signs"
[ "$newest" -ge $((seconds / 5)) ] || fail "the chain is slow"
{ grep -ho 'Z odd.*' "$folder"/log-* || true; } | sort | uniq -c | head -n 20
cat "$folder/log-load"; grep "transactions" "$folder/log-follow" | tail -n 1
echo "no fork"
