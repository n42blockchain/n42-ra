#!/bin/bash
# lost.sh: a throwaway chain of four members like that of fleet.sh, of whom one loses its record. It has to get a floor
# from the reports of the others, vote for nothing before it holds a commit above that, and then make blocks with them again.
# It needs `./build.sh release`, and six ports from BASE on (27134).
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

base=${BASE:-27134} program=${N42:-$PWD/build/release/n42}
folder=$(mktemp -d "${TMPDIR:-/tmp}/n42-ra-lost.XXXXXX")
members=()
end() { kill -KILL "${members[@]}" 2> /dev/null || true; wait 2> /dev/null || true; [ -n "${KEEP:-}" ] || rm -rf "$folder"; }
trap end EXIT
fail() { echo "LOST FAILED: $1" >&2; tail -n 8 "$folder"/log-* >&2; exit 1; }

"$program" init testdata/genesis/plain.json "$folder" 4 7743 5
mapfile -t names < "$folder/names"
# start MEMBER LOG [OPTION...]
start() {
  local me=$1 log=$2 others=() at; shift 2
  for at in ${OTHERS-0 1 2 3}; do [ "$at" = "$me" ] || others+=("127.0.0.1:$((base + at))/${names[at]}"); done
  "$program" "$folder/genesis.json" "$folder/${IN:-member-$me}" "$folder/keys-$me" "127.0.0.1:${AT:-$((base + me))}" "$@" "${others[@]}" \
    > "$folder/$log" 2>&1 & members[me]=$!
}
last() { awk '$2 == "final" { n = $3 } END { print n + 0 }' "$folder/$1"; }
# within SECONDS WHAT COMMAND...: waits until the command succeeds.
within() {
  local until=$((SECONDS + $1)) what=$2; shift 2
  until "$@"; do [ $SECONDS -lt $until ] || fail "$what"; sleep 0.2; done
}
has() { [ "$(last "$1")" -ge "$2" ]; }
# What the member with --http says at /metrics.
web=(--http $((base + 5)))
shows() { ( exec 9<> "/dev/tcp/127.0.0.1/${web[1]}" && printf 'GET /metrics HTTP/1.1\r\nHost: localhost:1\r\n\r\n' >&9 && grep -q "^n42_signs_nothing $1" <&9 ) 2> /dev/null; }
code() { local status=0; wait "$1" || status=$?; [ $status = "$2" ] || fail "it ended with $status, and not $2"; }

for me in 0 1 2 3; do start $me log-$me --new; done
within 40 "no blocks are final" has log-2 3
kill -KILL "${members[2]}"; wait "${members[2]}" 2> /dev/null || true
mv "$folder/member-2/record" "$folder/record-2"
before=$(last log-2)
sleep 2
# Blocks without anything of a record are no start, whatever the floor. It may have stopped for good.
for word in "" "--floor 1000000"; do
  start 2 log-blocks $word; status=0; wait "${members[2]}" || status=$?
  [ $status = 1 ] && grep -q "nothing of a record" "$folder/log-blocks" && [ ! -e "$folder/member-2/record" ] || fail "it starts beside its blocks without a record"
done
mv "$folder/member-2" "$folder/blocks-2"; mkdir "$folder/member-2"
# Without a word of its operator it asks nobody, and says what it needs.
start 2 log-waits "${web[@]}"
within 20 "it doesn't say what it needs" grep -q 'Z ERROR: signs nothing, as it lost its record: it needs a floor' "$folder/log-waits"
within 20 "its metrics don't say that it signs nothing" shows 1
! grep -q 'Z the reports of the others\|Z proposes or votes' "$folder/log-waits" || fail "it signs without a floor"
kill -KILL "${members[2]}"; wait "${members[2]}" 2> /dev/null || true
start 2 log-again --collect "${web[@]}"
within 60 "it never signs again" grep -q 'Z proposes or votes for the first time' "$folder/log-again"
within 20 "it makes no blocks with the others" has log-again $((before + 6))
within 20 "its metrics don't say that it signs again" shows 0

# What it said, in this order: that its record is lost, the floor, the commit above that, and its first signature.
grep -q 'Z odd: this member goes on without its record' "$folder/log-waits" || fail "it doesn't say that its record is gone"
awk '/Z the reports of the others give the floor/ { given = NR; floor = $NF }
     /Z may sign above view/ { free = NR; above = $6 + 0; commit = $NF }
     /Z proposes or votes for the first time/ { signed = NR; view = $NF }
     END {
       print "floor " floor ", commit of view " commit ", first signature in view " view " and not up to " above
       exit !(given && given < free && free < signed && commit > floor && above >= commit && view > above)
     }' "$folder/log-again" || fail "it signed too early"
# A second process with the key of member 2 begins with nothing, and the first one ends. It hears what its key signed, and stops for good.
# While member 3 stands still each certificate needs that key. With four members a second process may hear nothing of it, and signs.
# The first one had a floor. It goes on.
first=${members[2]}; mkdir "$folder/second"
IN=second start 2 log-head --consensus.first-start-head 0:0x00; code "${members[2]}" 1
genesis=$(grep -o -m 1 "0:0x[0-9a-f]*" "$folder/log-head")
[ -n "$genesis" ] && [ -z "$(ls "$folder/second")" ] || fail "it begins with another block"
kill -STOP "${members[3]}"; sleep 1; before_stop=$(last log-0)
within 40 "three members make no blocks" has log-0 $((before_stop + 2))
IN=second AT=$((base + 4)) start 2 log-second-key --consensus.first-start-head "$genesis"; members+=("$first")
sleep 2; kill -0 "$first" || fail "the first process ended"
kill -KILL "$first"; wait "$first" 2> /dev/null || true
within 60 "it doesn't hear its own key" grep -q "Z ERROR: this member has stopped for good, and signs nothing: this member's key signed elsewhere" "$folder/log-second-key"
sleep 5; kill -KILL "${members[2]}"; wait "${members[2]}" 2> /dev/null || true
! awk '/Z ERROR: this member has stopped for good/ { over = 1 } /Z own signature/ && (over || !/kind=timeout view=1 /)' "$folder/log-second-key" | grep . || fail "it signs"
# The word of a first start keeps nobody away who has a record.
kill -CONT "${members[3]}"; start 2 log-first-on --consensus.first-start-head "$genesis"; members=("${members[@]:0:4}")
within 40 "the first one doesn't go on" grep -q "Z own signature" "$folder/log-first-on"
# The same happens to another one, which first starts without a floor, and then its operator gives one. Its record of the first
# start knows nothing, so the operator is heard.
kill -KILL "${members[1]}"; wait "${members[1]}" 2> /dev/null || true
mv "$folder/member-1/record/record" "$folder/record-1"
# It knows nobody, and nobody finds it, so that no reports give it a floor before it is stopped.
OTHERS='' AT=$((base + 4)) start 1 log-silent
within 10 "it doesn't say that its record is gone" grep -q 'Z odd: this member goes on without its record' "$folder/log-silent"
kill -KILL "${members[1]}"; wait "${members[1]}" 2> /dev/null || true
start 1 log-floor --floor $(($(last log-0) + 60))
within 10 "the operator isn't heard" grep -q 'Z the operator gives the floor' "$folder/log-floor"
within 20 "it follows no more" has log-floor $(($(last log-0) + 3))
! grep -q 'Z proposes or votes for the first time' "$folder/log-floor" || fail "it voted below the floor"

for me in 0 1 2 3; do kill -0 "${members[me]}" 2> /dev/null || fail "member $me has ended"; done
# A service may start a member again after 75 and not after 1. No second process gets a folder, and a port that is taken is no fault of the member's.
first=${members[3]}; AT=$((base + 4)) start 3 log-second; code "${members[3]}" 1
# By then the folder of an import tells already that something has started there.
kill -KILL "$first"; wait "$first" 2> /dev/null || true; mkdir "$folder/member-3/imported"
AT=$base start 3 log-port; code "${members[3]}" 75; [ -e "$folder/member-3/started" ] || fail "a start after an import leaves no sign"
# No start makes the folder of a member that is lost.
kill -KILL "${members[1]}"; wait "${members[1]}" 2> /dev/null || true
mv "$folder/member-1" "$folder/away"
for word in "" "--new" "--floor 1000000"; do start 1 log-none $word; code "${members[1]}" 1; [ ! -e "$folder/member-1" ] || fail "it made a folder"; done; unset 'members[1]'
# A record without the blocks that belong to it is no start.
for part in blocks archive; do
  mv "$folder/member-3/$part" "$folder/part"; start 3 "log-no-$part"; code "${members[3]}" 1
  grep -q "$part is lost" "$folder/log-no-$part" && [ ! -e "$folder/member-3/$part" ] || fail "it goes on without its $part"; mv "$folder/part" "$folder/member-3/$part"
done
# What stopped a member for good holds, also without its record, and says why at each start.
mkdir "$folder/kept"; cp -r "$folder/member-3" "$folder/kept/"; : > "$folder/member-3/record/halted"
start 3 log-halted "${web[@]}"; within 20 "its metrics don't say that it has stopped for good" shows 1; kill -KILL "${members[3]}"; wait "${members[3]}" 2> /dev/null || true
rm -r "$folder/member-3/record/record"; start 3 log-halted-again; sleep 8; kill -KILL "${members[3]}"; wait "${members[3]}" 2> /dev/null || true
for log in log-halted log-halted-again; do
  grep -q "Z ERROR: this member has stopped for good" "$folder/$log" || fail "it doesn't say that it stopped"
  ! grep -q "own signature" "$folder/$log" || fail "a member that stopped for good signs"
done
rm -r "$folder/member-3"; mv "$folder/kept/member-3" "$folder/member-3"
# It ends in good order before the disk is full.
start 3 log-full --room 1000000000; code "${members[3]}" 1; grep -q "STOPPED: disk space" "$folder/log-full" && [ ! -e "$folder/member-3/stop_reason.txt" ] || fail "it ended for another reason, or left something"
free() { df -BM --output=avail "$folder" | tail -n 1 | tr -dc 0-9; }
# Others write to this disk too, so its room is counted in parts of what is free.
room=$(free); start 3 log-less --room $((room - room / 20)); sleep 5; kill -0 "${members[3]}" || fail "it ended with room"
fallocate -l $((room / 10))M "$folder/filled"; code "${members[3]}" 1; rm "$folder/filled"; unset 'members[3]'
grep -q "STOPPED: disk space" "$folder/member-3/stop_reason.txt" || fail "it doesn't say why it ended"
# No start reads that.
start 3 log-room; sleep 5; kill -0 "${members[3]}" || fail "it doesn't start again"
grep -o "Z own signature.*" "$folder/log-0" | sort | uniq -d | grep . && fail "it says a signature twice"
grep -q "own signature kind=commit_vote view=[0-9]* block=0x" "$folder/log-0" || fail "it doesn't say what it signs"

# The same number with two hashes is a fork.
[ -z "$(awk '$2 == "final" { print $3, $4 }' "$folder"/log-* | sort -u | awk '{ print $1 }' | uniq -d)" ] || fail "FORK"
echo "final blocks: $(last log-0) $(last log-floor) $(last log-again) $(last log-3); member 2 lost its record after $before"
grep -ho 'Z odd.*' "$folder"/log-* | sort | uniq -c | head -n 20
echo "no fork"
