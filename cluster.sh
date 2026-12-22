#!/bin/bash
# cluster.sh [SECONDS]: runs a network of 7 on this machine, and checks that
# - each member can be killed at any time and comes back, for that many seconds,
# - with 2 members down it goes on, with 3 down it stands still, and with 5 up again it goes on,
# - all members have the same block at each height.
# It needs `./build.sh release`. PORT is the first of 7 ports.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

seconds=${1:-60} port=${PORT:-27000} members=7
node=$PWD/build/release/node
folder=$(mktemp -d "${CLUSTER_FOLDER:-/data2/n42-build/ra}/cluster.XXXXXX")
declare -A pids
finish() {
  local status=$?
  for pid in "${pids[@]}"; do kill -KILL "$pid" 2> /dev/null || true; done
  if [ $status = 0 ]; then rm -rf "$folder"; else echo "the logs are in $folder" >&2; fi
}
trap finish EXIT
fail() { echo "CLUSTER FAILED: $*" >&2; exit 1; }

"$node" init "$folder/net" $members "$port"

# The members see nothing of this shell's environment.
start() { env -i "$node" run "$folder/net" "$1" >> "$folder/$1.log" 2>&1 & pids[$1]=$!; }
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
      ((SECONDS < end)) || fail "member $it is at $(height "$it") and not at $goal"
      sleep 0.2
    done
  done
}
all=$(seq 0 $((members - 1)))

for it in $all; do : > "$folder/$it.log"; start "$it"; done
reach 5 60 $all
echo "all members have 5 blocks"

began=$SECONDS first=$(highest) kills=0
while ((SECONDS - began < seconds)); do
  it=$((kills % members)); kills=$((kills + 1))
  stop $it; sleep $((RANDOM % 4)); start $it
  # It has to come back to where the others are now.
  reach "$(($(highest) + 2))" 90 $it
done
echo "$kills kills in $((SECONDS - began)) s, and $(($(highest) - first)) blocks"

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

for it in $all; do stop "$it"; done
# Every line of a height has to have the same hash. A member may say a commit again after a restart.
awk '/^commit /{ if ($2 in hash && hash[$2] != $3) { print "two blocks at height " $2; bad = 1 } hash[$2] = $3; if ($2 > top) top = $2 }
  END { for (h = 1; h <= top; h++) if (!(h in hash)) { print "no block at height " h; bad = 1 } if (!bad) print top " heights, one block each"; exit bad }' \
  $(for it in $all; do echo "$folder/$it.log"; done) || fail "the members disagree"
! grep -hE '^(evidence|warning|stopped)' "$folder"/*.log || fail "a member complained"
echo "CLUSTER OK"
