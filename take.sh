#!/bin/bash
# take.sh: a throwaway chain of four members of ra that give their state. A node without a member's key takes it after 60 blocks, and goes on.
# It ends then, starts without the flag, and once more. Then member 3 stops for good, takes the state into an empty folder, with one try cut off, and votes again with a floor.
# Refused have to be: the flag again, and a member without a floor, or on the folder of another node.
# BASE is the first of six ports (27141). It needs `./build.sh release`. All stays in the folder that it prints.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"
n42=${N42:-$PWD/build/release/n42} base=${BASE:-27141}
folder=$(mktemp -d "${TMPDIR:-/tmp}/n42-ra-take.XXXXXX"); echo "$folder"; pids=()
trap 'kill "${pids[@]}" 2> /dev/null; wait' EXIT
for at in 0 1 2 3 4 5; do [ -z "$(ss -Hltn "sport = :$((base + at))")" ] || { echo "port $((base + at)) is taken"; exit 2; }; done
"$n42" init "testdata/genesis/plain.json" "$folder" 4 7745 5
mapfile -t names < "$folder/names"
others() { for at in 0 1 2 3; do [ "$at" = "$1" ] || echo "127.0.0.1:$((base + at))/${names[at]}"; done; }
for me in 0 1 2 3; do
  "$n42" "$folder/genesis.json" "$folder/member-$me" "$folder/keys-$me" "127.0.0.1:$((base + me))" --open --new --give-state $(others $me) > "$folder/log-$me" 2>&1 & pids+=($!)
done
"$n42" load --work "$folder" 20 600 0 "127.0.0.1:$base" "127.0.0.1:$((base + 1))" > "$folder/work" 2> "$folder/load" & pids+=($!)
last() { awk '$2 == "final" { n = $3 } END { print n + 0 }' "$folder/$1"; }
fail() { echo "FAILED: $1"; tail -n 8 "$folder/${2:-log-0}"; exit 1; }
reach() { # LOG BLOCK SECONDS
  local until=$((SECONDS + $3)); until [ "$(last "$1")" -ge "$2" ]; do [ $SECONDS -lt $until ] || fail "$1 is at $(last "$1") and not at $2" "$1"; sleep 0.5; done
}
same() { local n; n=$(last "$1"); reach log-1 "$n" 10; [ "$(grep -o "Z final $n .*" "$folder/$1" | tail -n 1)" = "$(grep -o "Z final $n .*" "$folder/log-1")" ] || fail "another block $n" "$1"; echo "$1: the same block $n as the members"; }
key() { echo "network $(head -c 32 /dev/urandom | od -An -tx1 | tr -d ' \n')" > "$folder/keys-$1"; chmod 600 "$folder/keys-$1"; }
begin() { # NAME PORT LOG WORD...: a node without a member's key
  local name=$1 port=$2 log=$3; shift 3
  "$n42" "$folder/genesis.json" "$folder/$name" "$folder/keys-$name" "127.0.0.1:$port" --open "$@" > "$folder/$log" 2>&1 & pids+=($!); new=$!
}
refused() { # LOG: whether the one that has just begun ends by itself, and not well
  for _ in {1..20}; do kill -0 "$new" 2> /dev/null || break; sleep 0.5; done
  if kill -0 "$new" 2> /dev/null || wait "$new"; then fail "it wasn't refused" "$1"; fi; echo "refused: $(tail -n 1 "$folder/$1" | cut -c1-160)"
}
reach log-0 60 240; key first
from=$(last log-0) since=$SECONDS; begin first $((base + 4)) log-first --take-state $(others 9)
for _ in {1..180}; do kill -0 "$new" 2> /dev/null || break; sleep 0.5; done
kill -0 "$new" 2> /dev/null && fail "it has no state after 90 s" log-first; wait "$new" || fail "it didn't end well" log-first
echo "the state was here after $((SECONDS - since)) s: $(($(stat -c %s "$folder/first/state/entries") / 128)) entries"; cat "$folder/log-first"
begin first $((base + 4)) log-again --take-state $(others 9); refused log-again
# With a member's key it may not go on from there once it has started, and never as a new one.
{ grep "^bls" "$folder/keys-0"; cat "$folder/keys-first"; } > "$folder/keys-member"; chmod 600 "$folder/keys-member"; cp -r "$folder/first" "$folder/member"
begin member $((base + 5)) log-member --new $(others 9); refused log-member
begin first $((base + 4)) log-after $(others 9); reach log-after $((from + 20)) 60; same log-after
least=$(awk '$2 == "final" { print $3; exit }' "$folder/log-after"); [ "$least" -gt $((from - 10)) ] || fail "it ran old blocks, from $least" log-after
kill "$new"; wait "$new" || true
begin first $((base + 4)) log-later $(others 9); reach log-later $(($(last log-0) + 5)) 60; same log-later
# The three others go on without member 3. The least floor is two tenures of 8 views above all that it may have signed.
kill "${pids[3]}"; wait "${pids[3]}" || true
signed() { sed -n 's/.*own signature .* view=\([0-9]*\) .*/\1/p' "$folder/$1" | sort -n; }
floor=$(($(signed log-3 | tail -n 1) + 24))
mkdir "$folder/back"; cp "$folder/keys-3" "$folder/keys-back"
# The first try is cut off before anybody answers, and the second one goes on in the same folder.
begin back $((base + 3)) log-back-cut --take-state $(others 3); until [ -d "$folder/back/state" ]; do sleep 0.02; done; kill -9 "$new"; wait "$new" || true
[ ! -e "$folder/back/imported" ] || fail "the first try wasn't cut off" log-back-cut
begin back $((base + 3)) log-back-takes --take-state $(others 3); wait "$new" || fail "member 3 got no state" log-back-takes
begin back $((base + 3)) log-back-refused $(others 3); refused log-back-refused
begin back $((base + 3)) log-back --floor "$floor" $(others 3)
since=$SECONDS; until [ -n "$(signed log-back)" ]; do [ $((SECONDS - since)) -lt 120 ] || fail "member 3 never signs again" log-back; sleep 0.5; done
[ "$(signed log-back | head -n 1)" -gt "$floor" ] || fail "member 3 signed below its floor $floor" log-back
awk '/may sign above view/ { may = 1 } /own signature/ { exit !may }' "$folder/log-back" || fail "member 3 signed before a commit above its floor" log-back
same log-back; echo "member 3 signed up to view $((floor - 24)), and with the floor $floor again from view $(signed log-back | head -n 1) on"
echo "passed in $SECONDS s: the first block that it ran is $least"
