#!/bin/bash
# ci.sh: builds, runs every test, and then checks that each guard in build.sh really refuses.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
fail() { echo "CI FAILED: $*" >&2; exit 1; }

# What still runs here uses the build folder, so a failure waits for it too.
scratch=$(mktemp -d); trap 'wait; rm -rf "$scratch"' EXIT

# The guards run on copies, each with its own build folder, and against a lock of their own.
export RATTLE_SOURCE=${RATTLE_SOURCE:-$(realpath ../rattle/rattle)}
copy() { mkdir "$scratch/$1"; cp -r build.sh watched.sh crates.list crates "$scratch/$1/"; mkdir "$scratch/$1/build"; cp -r build/library-* "$scratch/$1/build/"; }

no_dialect() {
  copy dialect; sed -i 1d "$scratch/dialect/crates/prim/src/lib.rt"
  ! "$scratch/dialect/build.sh" > "$scratch/dialect.log" 2>&1 && grep -q 'must start with' "$scratch/dialect.log"
}
leaves_dialect() {
  copy leaves; printf '#![dialect(Rattle)]\n' > "$scratch/leaves/crates/prim/src/plain.rt"
  ! "$scratch/leaves/build.sh" > "$scratch/leaves.log" 2>&1 && grep -q 'leaves the Rust dialect' "$scratch/leaves.log"
}
failing_test() {
  copy failing; sed -i 's/vec!\[2u8, 1, 6, 5, 4, 3\]/vec![9u8, 1, 6, 5, 4, 3]/' "$scratch/failing/crates/prim/src/tests.rt"
  ! "$scratch/failing/build.sh" test prim > "$scratch/failing.log" 2>&1 && grep -q '^FAILED  prim::tests::integers_are_little_endian' "$scratch/failing.log"
}
upward_dependency() {
  copy upward; sed -i 's/^prim lib$/prim lib host/' "$scratch/upward/crates.list"
  ! "$scratch/upward/build.sh" > "$scratch/upward.log" 2>&1 && grep -q "isn't above it" "$scratch/upward.log"
}
left_out_check() {
  copy left; sed -i '2i use verify::chain::with_checks_for_tests;' "$scratch/left/crates/host/src/worker.rt"
  ! "$scratch/left/build.sh" > "$scratch/left.log" 2>&1 && grep -q 'a check is left out' "$scratch/left.log"
}
held_slot() {
  local status=0
  mkdir "$scratch/held.lock"; printf 'owner=rs\ncase=PERF/MEASURING\n  /data/n42-build/perf/WAITING.gov5\n' > "$scratch/held.lock/info"
  SLOT_LOCK=$scratch/held.lock ./build.sh > "$scratch/held.log" 2>&1 || status=$?
  [ $status = 75 ]
}
# A lock that appears while a test hangs has to end the run, and the test's process, within 10 s.
taken_slot() {
  copy taken; local status=0 started
  sed -i 's|^fn round_trip() {|&\n    std::thread::sleep(std::time::Duration::from_secs(40));|' "$scratch/taken/crates/prim/src/tests.rt"
  SLOT_LOCK=$scratch/taken.lock "$scratch/taken/build.sh" test prim > "$scratch/taken.log" 2>&1 & local run=$!
  for _ in {1..100}; do pgrep -f "$scratch/taken/build/test/prim.harness/plain" > /dev/null && break; sleep 0.1; done
  sleep 0.5; kill -0 $run || return 1
  mkdir "$scratch/taken.lock"; echo 'owner=x kind=MEASURING' > "$scratch/taken.lock/info"; started=$SECONDS
  wait $run || status=$?
  [ $status = 75 ] && [ $((SECONDS - started)) -le 10 ] && ! pgrep -f "$scratch/taken/build" > /dev/null
}

check_guards() {
  local guards=(no_dialect leaves_dialect failing_test upward_dependency left_out_check held_slot taken_slot) guard bad=0
  local -A jobs
  for guard in "${guards[@]}"; do $guard & jobs[$guard]=$!; done
  for guard in "${guards[@]}"; do
    if wait "${jobs[$guard]}"; then echo "guard ok   $guard"; else echo "guard FAIL $guard"; cat "$scratch/"*.log; bad=1; fi
  done
  return $bad
}

[ -d "${ETHEREUM_TESTS:-}" ] && [ -d "${ETHEREUM_BLOCKS:-}" ] && [ -d "${ETHEREUM_ENGINE:-}" ] || fail "ETHEREUM_TESTS, ETHEREUM_BLOCKS and ETHEREUM_ENGINE have to name what tools/make-ethereum-*.sh wrote"
[ -d "${CONSENSUS_TESTS:-}/minimal" ] && [ -d "$CONSENSUS_TESTS/mainnet" ] || fail "CONSENSUS_TESTS has to name the folder tests of the vectors of ethereum/consensus-specs v1.7.4"
./table.sh
./trial-mutants.sh lines || fail "a mutant has nothing to change"
./build.sh build
# The tests and fleets open fixed ports, which the connections of nodes that were killed hold for a minute.
for _ in {1..90}; do [ -n "$(ss -Htan 'sport >= :27000 and sport <= :27139')" ] || break; sleep 1; done
# Each has a folder of its own, so they don't disturb each other.
# A file of Ethereum's blocks takes half a minute with a core for itself.
TEST_SECONDS=${TEST_SECONDS:-180} ./build.sh test > "$scratch/test" 2>&1 & testing=$!
./build.sh release > "$scratch/release" 2>&1 & releasing=$!
check_guards > "$scratch/guards" 2>&1 & guarding=$!
wait $releasing || { cat "$scratch/release"; fail "the release build"; }

# The tests run each crate's own object, so this checks the cryptography as a release has it, optimized as one program.
[ "$(./build/release/bench)" = "913 verdicts, 128 signatures, 10 of BLS, 2749 of ECDSA, 852 of links and 10 of evidence hold" ] || fail "the optimized cryptography is wrong"

# Short runs, all at once. `./storm.sh`, `./trial.sh`, `./trial-mutants.sh` and `./fleet.sh 600` alone are the long ones.
logs=$scratch/logs; mkdir "$logs"
parts=("storm.sh 32000 640" "trial.sh 30000" "fleet.sh 40" "flood.sh fresh paupers" "lost.sh")
# `fleet.sh` has as many members as the chain that ra is made for.
export MEMBERS=7
declare -A running
for part in "${parts[@]}"; do ./$part > "$logs/${part%% *}" 2>&1 & running[$part]=$!; done
broken=
for part in "${parts[@]}"; do
  wait "${running[$part]}" || broken+=" $part"
  echo "== $part"; cat "$logs/${part%% *}"
done
wait $testing || broken+=" test"
./ethereum-tally.sh "$scratch/test" || broken+=" ethereum"
wait $guarding || broken+=" guards"
cat "$scratch/test" "$scratch/guards"
[ -z "$broken" ] || fail "$broken"
echo "CI passed"
