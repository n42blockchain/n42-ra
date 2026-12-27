#!/bin/bash
# flood.sh [MODE...]: four members make blocks while strangers with no key send each of them forged messages as fast as they can.
# The members know each other by name. For 20 s nobody disturbs them, and then for 30 s the strangers do. The members have to go on at two thirds of the speed.
# MODE is what `stranger` sends, and several run one after the other, BASE the first of four ports, N42 the program of the members, EACH how many strangers there are.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

if [ $# -gt 1 ]; then for mode; do ./flood.sh "$mode"; done; exit; fi

BASE=${BASE:-27130} MODE=${1:-forged} EACH=${EACH:-3}
N42=${N42:-build/release/n42} STRANGER=${STRANGER:-build/release/stranger}
folder=$(mktemp -d "${TMPDIR:-/tmp}/flood.XXXX")
started=()
trap 'kill -KILL "${started[@]}" 2>/dev/null || true; wait 2>/dev/null; rm -r "$folder"' EXIT
"$N42" init testdata/genesis/plain.json "$folder/c" 4 7742 3 > /dev/null
# An older `n42` writes no names, and has another word for the first start.
first=--new
names=(); [ ! -e "$folder/c/names" ] || mapfile -t names < "$folder/c/names"; grep -q -a -e '--new is for' "$N42" || first='--floor 0'
# One that knows no --open lets anybody in.
! grep -q -a -e '--open is only for' "$N42" || first+=' --open'
for me in 0 1 2 3; do
  others=()
  for at in 0 1 2 3; do [ $at = $me ] || others+=("127.0.0.1:$((BASE + at))${names[at]:+/${names[at]}}"); done
  "$N42" "$folder/c/genesis.json" "$folder/c/member-$me" "$folder/c/keys-$me" "127.0.0.1:$((BASE + me))" $first "${others[@]}" > "$folder/log-$me" 2>&1 &
  started+=($!)
done
# The last final block of the member that is furthest behind.
last() { for at in 0 1 2 3; do awk '$2 == "final" { n = $3 } END { print n + 0 }' "$folder/log-$at"; done | sort -n | head -n 1; }
sleep 12
first=$(last); sleep 20; quiet=$(($(last) - first))
for at in 0 1 2 3; do
  "$STRANGER" "$folder/c/genesis.json" "127.0.0.1:$((BASE + at))" "$MODE" "$EACH" 50 > "$folder/stranger-$at" 2>&1 &
  started+=($!)
done
if [ "$MODE" = reused ]; then
  # Without a quorum the members give up their views, so that there are real Timeouts to use again.
  sleep 2; kill -STOP "${started[2]}" "${started[3]}"; sleep 10; kill -CONT "${started[2]}" "${started[3]}"; sleep 6
fi
sleep 2; first=$(last)
if [ "$MODE" = silent ]; then
  # It has to catch up while most of those that it may ask say nothing.
  kill -STOP "${started[3]}"; sleep 12; kill -CONT "${started[3]}"; sleep 18
else
  sleep 30
fi
 loud=$(($(last) - first)); sleep 1
cat "$folder"/stranger-*
echo "final blocks: $quiet in 20 quiet seconds, $loud in 30 s under $MODE"
[ "$quiet" -ge 10 ] && [ $((loud * 20 * 3)) -ge $((quiet * 30 * 2)) ] || { grep -h 'Z odd\|Z view' "$folder"/log-* | tail -n 8; echo "FAILED"; exit 1; }
