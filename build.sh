#!/bin/bash
# build.sh [build|release|test [CRATE...]]: compiles the crates of crates.list with no proofs, and runs their tests.
# A release is at O3; the others use the baseline code generator, which compiles fastest.
#
# It uses the compiler alone, without Bazel. No theorem covers what it builds.
# It yields the machine: it refuses to start, and stops, while another client measures.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"

SOURCE=${RATTLE_SOURCE:-$(realpath ../rattle/rattle)}
RATTLE=${RATTLE:-$SOURCE/build/rattle}
SLOT=${SLOT_LOCK:-/data/n42-build/perf/SLOT.lock}
JOBS=${JOBS:-8}
TEST_SECONDS=${TEST_SECONDS:-60}
library=(core os access heap global alloc std)
export LC_ALL=C

die() { echo "error: $*" >&2; exit 1; }

# A lock that can't be read as a build turn counts as a measurement.
measuring() { [ -e "$SLOT" ] && ! grep -qsiE '\bBUILD\b' "$SLOT/info"; }

# The work runs in a session of its own, which ends within seconds of a lock.
# Its process group would not do: `timeout` puts each test in another group.
if [ -z "${N42_RA_WATCHED:-}" ]; then
  if measuring; then echo "stopped: $SLOT is held" >&2; exit 75; fi
  N42_RA_WATCHED=1 setsid "$0" "$@" &
  work=$!
  stop() { pkill -TERM -s "$work" || true; sleep 2; pkill -KILL -s "$work" || true; }
  trap 'stop; exit 130' INT TERM
  while kill -0 "$work" 2> /dev/null; do
    if measuring; then stop; echo "stopped: $SLOT was taken; this run is not a result" >&2; exit 75; fi
    sleep 0.2
  done
  status=0; wait "$work" || status=$?
  exit "$status"
fi

[ -x "$RATTLE" ] || die "there is no compiler at $RATTLE"
mode=${1:-build}; shift || true
case $mode in build|release|test) ;; *) die "usage: build.sh [build|release|test [CRATE...]]" ;; esac

names=(); declare -A kind deps
while read -r name what below; do
  [[ -z $name || $name = \#* ]] && continue
  for it in $below; do [ -n "${kind[$it]:-}" ] || die "$name depends on $it, which isn't above it"; done
  names+=("$name"); kind[$name]=$what; deps[$name]=$below
done < crates.list

root() { if [ "${kind[$1]}" = bin ]; then echo "crates/$1/src/main.rt"; else echo "crates/$1/src/lib.rt"; fi; }

# Outside the Rust dialect, an unproved build checks neither indices nor overflow.
for name in "${names[@]}"; do
  [ "$(head -n 1 "$(root "$name")")" = '#![dialect(Rust)]' ] || die "$(root "$name") must start with #![dialect(Rust)]"
done
if grep -rnE 'dialect\((Rattle|[^R])' crates --include='*.rt'; then die "a module leaves the Rust dialect"; fi

out=build/$mode; lib=build/library-$(sha256sum "$RATTLE" | cut -c1-16)
mkdir -p "$out"

# Everything that a crate needs of those below it, even indirectly.
closure() {
  local it
  for it in ${deps[$1]}; do closure "$it"; echo "$it"; done
}
interfaces() {
  local it
  for it in "${library[@]}"; do echo "--interface $lib/$it.rti --codegen-interface $lib/$it.rtc"; done
  for it in $(closure "$1" | awk '!seen[$0]++'); do echo "--interface $out/$it.rti --codegen-interface $out/$it.rtc"; done
}
run() { "$RATTLE" "$1" --library-crates "$(IFS=,; echo "${library[*]}")" "${@:2}"; }

# compile FOLDER NAME ROOT OPTION...
compile() {
  local step
  for step in interface:rti codegen-interface:rtc 'object --baseline:rto'; do
    # The step's words are split on purpose.
    run ${step%:*} --crate-name "$2" --output "$1/$2.${step##*:}" "${@:4}" "$3"
  done
}

if [ "$mode" = release ]; then
  for name in "${names[@]}"; do
    [ "${kind[$name]}" = bin ] || continue
    sources=(); below=
    for it in "${library[@]}"; do sources+=("$it=$SOURCE/library/$it/src/lib.rt$below"); below+=,$it; done
    for it in $(closure "$name" | awk '!seen[$0]++') "$name"; do
      sources+=("$it=$(root "$it"),core,std$(printf ',%s' ${deps[$it]:-} | grep -v '^,$' || true)")
    done
    run build --unproved -O3 --whole-program --threads "$JOBS" --crate-name "$name" --output "$out/$name" "${sources[@]}"
    echo "built $out/$name"
  done
  exit
fi

if [ ! -e "$lib/done" ]; then
  mkdir -p "$lib"; below=()
  for it in "${library[@]}"; do
    compile "$lib" "$it" "$SOURCE/library/$it/src/lib.rt" "${below[@]}"
    below+=(--interface "$lib/$it.rti" --codegen-interface "$lib/$it.rtc")
  done
  touch "$lib/done"
fi

tests=(); [ "$mode" = build ] || tests=(--tests)
for name in "${names[@]}"; do compile "$out" "$name" "$(root "$name")" "${tests[@]}" $(interfaces "$name"); done

objects() {
  printf "$lib/%s.rto " "${library[@]}"
  closure "$1" | awk -v out="$out" '!seen[$0]++ { printf "%s/%s.rto ", out, $0 }'
  echo "$out/$1.rto"
}

if [ "$mode" = build ]; then
  for name in "${names[@]}"; do
    [ "${kind[$name]}" = bin ] || continue
    run link --unproved --crate-name "$name" --output "$out/$name" $(objects "$name")
    echo "built $out/$name"
  done
  exit
fi

# test_crate NAME: builds the official harness for the crate, and runs each test in a process of its own.
test_crate() {
  local name=$1 harness
  # The compiler refuses to list the tests of a crate that has none.
  grep -rqE '^ *#\[test\]' "crates/$name/src" || { echo "== $name: no tests"; return 0; }
  run test-list --crate-name "$name" --output "$out/$name.tests" $(interfaces "$name") "$(root "$name")"
  mkdir -p "$out/$name.harness"
  for harness in plain with_io; do
    run object --baseline --crate-name harness --output "$out/$name.harness/$harness.rto" $(interfaces "$name") \
      --interface "$out/$name.rti" --codegen-interface "$out/$name.rtc" "$SOURCE/bazel/harness/$harness.rt"
    run link --unproved --crate-name harness --output "$out/$name.harness/$harness" \
      $(objects "$name") "$out/$name.harness/$harness.rto"
  done
  echo "== $name"
  bash "$SOURCE/bazel/run_tests.sh" "$out/$name.harness/"{plain,with_io} "$out/$name.tests" "$TEST_SECONDS"
}

[ $# -gt 0 ] || set -- "${names[@]}"
for name; do [ -n "${kind[$name]:-}" ] || die "there is no crate $name"; done
failed=0; jobs=()
for name; do
  [ ${#jobs[@]} -lt "$JOBS" ] || { wait "${jobs[0]}" || failed=1; jobs=("${jobs[@]:1}"); }
  test_crate "$name" > "$out/$name.log" 2>&1 & jobs+=($!)
done
for job in "${jobs[@]}"; do wait "$job" || failed=1; done
for name; do cat "$out/$name.log"; done
[ $failed = 0 ] && echo "all tests passed" || die "a test failed"
