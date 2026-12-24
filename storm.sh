#!/bin/bash
# storm.sh [CRASHES [KILLS]]: crashes the store on simulated disks, and kills processes that use it on a real one.
# It needs `./build.sh release`. The real folders are below $STORM_FOLDER, and are removed at the end.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

crashes=${1:-200000} kills=${2:-10240} workers=${WORKERS:-16}
storm=$PWD/build/release/storm
folder=$(mktemp -d "${STORM_FOLDER:-/data2/n42-build/ra}/storm.XXXXXX")
trap 'rm -rf "$folder"' EXIT
seed=${SEED:-$(date +%s)}
echo "seed $seed"

simulate() { "$storm" sim $((seed + $1)) $((crashes / workers)) > "$folder/sim.$1" 2>&1; }

kill_often() {
  local here=$folder/real.$1 round status
  mkdir -p "$here/log"
  for ((round = 0; round < kills / workers; round++)); do
    status=0
    # Every fourth life is ended from outside by SIGKILL, and the others end themselves at each operation in turn.
    # `timeout` of GNU does not wait for the process that it kills, so the next life would find its lock.
    if ((round % 4 == 3)); then
      { "$storm" real "$here" $((seed + $1 * 1000003 + round)) 1000000 & sleep 0.0$((RANDOM % 90 + 10)); kill -KILL $!; wait $!; } > "$here/out" 2>&1 || status=$?
    else
      { "$storm" real "$here" $((seed + $1 * 1000003 + round)) $(((round + $1) % 40)); } > "$here/out" 2>&1 || status=$?
    fi
    [ $status = 137 ] || { echo "status $status in round $round: $(cat "$here/out")"; return 1; }
  done 2> /dev/null
  echo "$round lives, $(wc -l < "$here/ledger") promises"
}

jobs=() bad=0
for ((i = 0; i < workers; i++)); do
  simulate $i & jobs+=($!)
  kill_often $i > "$folder/kills.$i" & jobs+=($!)
done
for job in "${jobs[@]}"; do wait "$job" || bad=1; done
[ $bad = 0 ] || { grep -h . "$folder"/sim.* "$folder"/kills.* | grep -vE '^ |kept$| lives' >&2; echo "STORM FAILED" >&2; exit 1; }

awk '/ ends, /{ c += $1; p += $3; f += $9 } /^  at /{ n = $NF; $NF = ""; at[$0] += n }
  END { print c " simulated ends, " p " with a power loss and " f " with a failed operation"; for (i in at) print "  " i at[i] | "sort" }' "$folder"/sim.*
awk '{ l += $1; p += $3 } END { print l " kills on a real disk, with " p " promises kept" }' "$folder"/kills.*

# Without a sync, the storm has to notice. Otherwise it shows nothing.
for liar in log names snapshot; do
  if "$storm" sim "$seed" 20000 $liar > "$folder/liar" 2>&1; then echo "STORM FAILED: it missed that syncs of $liar do nothing" >&2; exit 1; fi
  grep -q '^BROKEN: ' "$folder/liar" || { echo "STORM FAILED: without syncs of $liar it ended without a verdict" >&2; exit 1; }
  echo "without syncs of $liar: $(tail -1 "$folder/liar")"
done
