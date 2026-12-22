#!/bin/bash
# cluster.sh [SECONDS]: runs a network of 7 on this machine, and checks that
# - each member can be killed at any time and comes back, for that many seconds,
# - with 2 members down it goes on, with 3 down it stands still, and with 5 up again it goes on,
# - a member that lost its blocks gets them all from the others,
# - all members have the same block and the same accounts at each height, also when they execute everything again.
# Transfers go in all the time. It needs `./build.sh release`. PORT is the first of 7 ports, and the clients' ports are
# 50 higher. RATE is in transfers per second, and INTERVAL the time between blocks in ms.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

seconds=${1:-60} port=${PORT:-27000} members=7 rate=${RATE:-50} interval=${INTERVAL:-1000}
rpc=$((port + 50))
node=$PWD/build/release/node
folder=$(mktemp -d "${CLUSTER_FOLDER:-/data2/n42-build/ra}/cluster.XXXXXX")
declare -A pids
loader=
finish() {
  local status=$?
  for pid in "${pids[@]}" $loader; do kill -KILL "$pid" 2> /dev/null || true; done
  if [ $status = 0 ]; then rm -rf "$folder"; else echo "the logs are in $folder" >&2; fi
}
trap finish EXIT
fail() { echo "CLUSTER FAILED: $*" >&2; exit 1; }

"$node" init "$folder/net" $members "$port"
sed -i "s/^interval .*/interval $interval/" "$folder/net/genesis"

# The members see nothing of this shell's environment.
start() { env -i "$node" run "$folder/net" "$1" $((rpc + $1)) >> "$folder/$1.log" 2>&1 & pids[$1]=$!; }
# KILL ends a member with no chance to save anything. `wait` then says 137, or that it had ended by itself.
stop() {
  local status=0
  kill -KILL "${pids[$1]}" 2> /dev/null || true
  wait "${pids[$1]}" 2> /dev/null || status=$?
  unset "pids[$1]"
  [ $status = 137 ] || fail "member $1 had ended by itself with status $status: $(tail -n 2 "$folder/$1.log")"
}
height() { awk '/^commit /{ h = $2 } END { print h + 0 }' "$folder/$1.log"; }
highest() { local it best=0 h; for ((it = 0; it < members; it++)); do h=$(height $it); ((h > best)) && best=$h; done; echo "$best"; }
# reach HEIGHT SECONDS MEMBER...: waits until all these members have that height.
reach() {
  local goal=$1 end=$((SECONDS + $2)) it; shift 2
  for it; do
    until (($(height "$it") >= goal)); do
      kill -0 "${pids[$it]}" 2> /dev/null || fail "member $it ended by itself: $(tail -n 1 "$folder/$it.log")"
      ((SECONDS < end)) || fail "member $it is at $(height "$it") and not at $goal"
      sleep 0.2
    done
  done
}
all=$(seq 0 $((members - 1)))

for it in $all; do : > "$folder/$it.log"; start "$it"; done
reach 5 60 $all
echo "all members have 5 blocks"
# It runs until the end, and is stopped there.
env -i "$node" load "$folder/net" $rpc $((seconds + 3600)) "$rate" > "$folder/load" 2>&1 & loader=$!

began=$SECONDS first=$(highest) kills=0
while ((SECONDS - began < seconds)); do
  it=$((kills % members)); kills=$((kills + 1))
  stop $it; sleep $((RANDOM % 4)); start $it
  # It has to come back to where the others are now.
  reach "$(($(highest) + 2))" 90 $it
done
echo "$kills kills in $((SECONDS - began)) s, and $(($(highest) - first)) blocks"

# Its votes stay, as without them it must not run.
# It is so far behind that it takes ranges. With all members up, blocks come fastest.
far=${FAR:-150}
reach "$far" $((60 + far * (interval + 250) / 1000)) $all
stop 6; behind=$(highest)
rm "$folder/net/6/chain/"*; : > "$folder/6.log"; start 6
reach "$(($(highest) + 2))" 120 6
grep -qh '^range from 1 .* for member 6$' "$folder"/*.log || fail "nobody served a range"
echo "member 6 got $behind blocks again"

stop 0; stop 1
reach "$(($(highest) + 5))" 120 2 3 4 5 6
echo "it goes on with 5 of 7"

stop 2
sleep 3; still=$(highest)
sleep 20
[ "$(highest)" = "$still" ] || fail "4 of 7 committed blocks"
echo "it stands still with 4 of 7"

for it in 0 1 2; do start $it; done
reach $((still + 5)) 180 $all
echo "it goes on with 7 of 7"

# What clients see: all members agree, a transfer has arrived, and nonsense gets an answer and does no harm.
ask() { curl -s -m 10 "http://127.0.0.1:$((rpc + $1))/$2" "${@:3}"; }
# A killed member takes transfers with it. Their accounts have to go on without a restart of anyone.
for account in $(awk '/^account /{ print $2 }' "$folder/net/genesis"); do
  end=$((SECONDS + 60))
  until [[ $(ask 3 "account/$account") =~ '"nonce":'[1-9] ]]; do
    ((SECONDS < end)) || fail "account $account can't send"
    sleep 0.5
  done
done
one=$(ask 0 block/5)
[[ $one == '{"height":5,'*'"transfers":['* ]] || fail "block 5 is $one"
for it in $all; do [ "$(ask "$it" block/5)" = "$one" ] || fail "member $it shows another block 5"; done
[[ $(ask 3 height) == '{"height":'* ]] || fail "wrong height"
for path in block/999999999 block/x account/12 "" ../key transfer; do
  [[ $(ask 3 "$path") == '{"error":'* ]] || fail "no error for $path"
done
for body in "" zz "$(printf '0%.0s' {1..288})" "$(printf '0%.0s' {1..5000})"; do
  [[ $(ask 3 transfer -d "$body") == '{"error":'* ]] || fail "a bad transfer got in"
done
echo "clients get right answers"

kill "$loader" 2> /dev/null || fail "the load had ended: $(cat "$folder/load")"
wait "$loader" 2> /dev/null || true; loader=
for it in $all; do stop "$it"; done
# Every line of a height has to have the same hash. A member may say a commit again after a restart.
awk '/^commit /{ it = $3 " " $5; if ($2 in hash && hash[$2] != it) { print "two blocks or roots at height " $2; bad = 1 } hash[$2] = it; if ($2 > top) top = $2 }
  END { for (h = 1; h <= top; h++) if (!(h in hash)) { print "no block at height " h; bad = 1 } if (!bad) print top " heights, one block each"; exit bad }' \
  $(for it in $all; do echo "$folder/$it.log"; done) || fail "the members disagree"
# A member that found a contradiction doesn't run again by itself.
echo test > "$folder/net/3/DIVERGED"; status=0
timeout 10 "$node" run "$folder/net" 3 > "$folder/diverged" 2>&1 || status=$?
[ $status = 4 ] && grep -q 'disagreed with a certified block' "$folder/diverged" || fail "it ran after a contradiction"
rm "$folder/net/3/DIVERGED"

for it in $all; do "$node" replay "$folder/net" "$it" > "$folder/$it.replay" 2>&1 & pids[r$it]=$!; done
for it in $all; do
  wait "${pids[r$it]}" || fail "replay of member $it: $(tail -n 1 "$folder/$it.replay")"
  unset "pids[r$it]"
done
awk '/^root /{ it = $3 " " $4; if ($2 in hash && hash[$2] != it) { print "replay differs at height " $2; bad = 1 } hash[$2] = it }
  /^commit /{ if ($2 in hash && hash[$2] != $3 " " $5) { print "replay and run differ at height " $2; bad = 1 } }
  END { exit bad }' $(for it in $all; do echo "$folder/$it.replay"; done) $(for it in $all; do echo "$folder/$it.log"; done) || fail "the accounts disagree"
tail -qn 1 "$folder"/*.replay | sort | uniq -c
echo "$(cat "$folder"/*.log | grep -c '^range ' || true) ranges served"
! grep -hE '^(evidence|warning|stopped)' "$folder"/*.log || fail "a member complained"
echo "CLUSTER OK"
