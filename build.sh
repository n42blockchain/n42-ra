#!/bin/bash
# build.sh [build|release|test [CRATE...]]: compiles the crates of crates.list with no proofs, and runs their tests.
# All of it is at O3, a release as one program and the others crate by crate.
#
# It uses the compiler alone, without Bazel. No theorem covers what it builds.
# It yields the machine: it refuses to start, and stops, while another client measures.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"

SOURCE=${RATTLE_SOURCE:-$(realpath ../rattle/rattle)}
RATTLE=${RATTLE:-$SOURCE/build/rattle}
JOBS=${JOBS:-8}
TEST_SECONDS=${TEST_SECONDS:-60}
# How many tests of a crate run at the same time. The six are for all crates at once: name more for one crate alone.
PARTS=${PARTS:-6}
library=(core os access heap global alloc std)
export LC_ALL=C

die() { echo "error: $*" >&2; exit 1; }

source ./watched.sh "$@"

[ -x "$RATTLE" ] || die "there is no compiler at $RATTLE"
mode=${1:-build}; shift || true
case $mode in build|release|test) ;; *) die "usage: build.sh [build|release|test [CRATE...]]" ;; esac

names=(); declare -A kind deps
while read -r name what below; do
  [[ -z $name || $name = \#* ]] && continue
  for it in $below; do
    [ -n "${kind[$it]:-}" ] || die "$name depends on $it, which isn't above it"
    # The own chain takes nothing from the parts beside it, nor one of these from the other (docs/THREE_PARTS.md).
    [[ $it != @(eth|speed)_* || $name = "${it%%_*}"_* ]] || die "$name depends on $it, which is of another part"
  done
  names+=("$name"); kind[$name]=$what; deps[$name]=$below
done < crates.list

root() { if [ "${kind[$1]}" = bin ]; then echo "crates/$1/src/main.rt"; else echo "crates/$1/src/lib.rt"; fi; }

# Outside the Rust dialect, an unproved build checks neither indices nor overflow.
for name in "${names[@]}"; do
  [ "$(head -n 1 "$(root "$name")")" = '#![dialect(Rust)]' ] || die "$(root "$name") must start with #![dialect(Rust)]"
done
if grep -rnE 'dialect\((Rattle|[^R])' crates --include='*.rt'; then die "a module leaves the Rust dialect"; fi
# A chain without real checks of signatures is for tests alone.
if grep -rn 'with_checks_for_tests' crates --include='*.rt' | grep -v '/tests\(/[a-z]*\)\?\.rt:\|/verify/src/chain\.rt:'; then die "a check is left out"; fi
# Only a program for speed may have a node that takes another one's word, and nothing else depends on such a program.
if grep -rnE 'Form::(Leads|Follows)' crates --include='*.rt' | grep -v '^crates/speed_\|/tests\(/[a-z]*\)\?\.rt:\|/verify/src/checks\.rt:\|/host/src/worker\.rt:'; then die "a node may take another's word"; fi
if grep -E '^[^#]* (lib|bin).* speed_' crates.list; then die "a crate depends on one for speed"; fi

out=build/$mode; lib=build/library-o3-with-bodies-$(sha256sum "$RATTLE" | cut -c1-16)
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
  local step it exports=() tests=()
  for step in interface:rti codegen-interface:rtc bodies:rtb; do
    run "${step%:*}" --crate-name "$2" --output "$1/$2.${step#*:}" "${@:4}" "$3"
  done
  # A release is made of the bodies of all crates.
  [ "$1" = "$lib" ] || [ "$mode" != release ] || return 0
  # The code of those below that may be copied into this crate's.
  for it in "${@:4}"; do case $it in *.rti) exports+=("${it%.rti}.export") ;; --tests) tests=(--tests) ;; esac; done
  run export --crate-name "$2" --output "$1/$2.export" "${tests[@]}" "$1/$2.rtb"
  run object --crate-name "$2" --output "$1/$2.rto" "${@:4}" "$1/$2.rtb" "${exports[@]}"
}

if [ ! -e "$lib/done" ]; then
  mkdir -p "$lib"; below=()
  for it in "${library[@]}"; do
    compile "$lib" "$it" "$SOURCE/library/$it/src/lib.rt" "${below[@]}"
    below+=(--interface "$lib/$it.rti" --codegen-interface "$lib/$it.rtc")
  done
  touch "$lib/done"
fi

tests=(); [ "$mode" != test ] || tests=(--tests)
for name in "${names[@]}"; do compile "$out" "$name" "$(root "$name")" "${tests[@]}" $(interfaces "$name"); done

# files EXTENSION NAME: those of the library, of all that the crate needs, and its own.
files() {
  printf "$lib/%s.$1 " "${library[@]}"
  closure "$2" | awk -v out="$out" -v end="$1" '!seen[$0]++ { printf "%s/%s.%s ", out, $0, end }'
  echo "$out/$2.$1"
}

# The only C, for instructions that Rattle doesn't have. A program with it begins in libc.
cc -O3 -Wall -Wextra -Werror -c crates/secp/src/eight.c -o "$out/eight.o"

# link NAME OUTPUT OBJECT...
link() {
  run imports --crate-name "$1" --output "$2.imports.o" "${@:3}"
  cc -static -s "$2.imports.o" "$out/eight.o" -o "$2.image"
  run link --unproved --crate-name "$1" --output "$2" --image "$2.image" "${@:3}"
}

if [ "$mode" != test ]; then
  for name in "${names[@]}"; do
    [ "${kind[$name]}" = bin ] || continue
    objects=($(files rto "$name"))
    if [ "$mode" = release ]; then
      objects=("$out/$name.rts")
      run object -O3 --whole-program --threads "$JOBS" --crate-name "$name" --output "${objects[0]}" $(files rtb "$name")
    fi
    link "$name" "$out/$name" "${objects[@]}"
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
    link harness "$out/$name.harness/$harness" $(files rto "$name") "$out/$name.harness/$harness.rto"
  done
  echo "== $name"
  # The tests of these two crates use the same ports, so one crate waits for the other.
  case $name in stream|peers) exec 9> "$out/ports.lock"; flock 9 ;; esac
  # The tests of this crate share folders, so they run one by one. Others are dealt out to a few runners.
  local parts=$PARTS part failed=0 runners=()
  case $name in store) parts=1 ;; esac
  rm -f "$out/$name.harness/part."*
  split -n "r/$parts" -a 2 -d "$out/$name.tests" "$out/$name.harness/part."
  for part in "$out/$name.harness/part."??; do
    [ -s "$part" ] || continue
    bash "$SOURCE/bazel/run_tests.sh" "$out/$name.harness/"{plain,with_io} "$part" "$TEST_SECONDS" > "$part.log" 2>&1 & runners+=($!)
  done
  for part in "${runners[@]}"; do wait "$part" || failed=1; done
  cat "$out/$name.harness/part."??.log | awk '/^[0-9]+ passed, [0-9]+ failed$/ { passed += $1; failed += $3; next } { print }
    END { print passed + 0 " passed, " failed + 0 " failed" }'
  return $failed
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
