#!/bin/bash
# mutants.sh [SEEDS]: takes one rule at a time out of the code, or makes the simulated machine break one, and checks that
# the simulator notices with every seed. For each it says after how many views. It needs `./build.sh release`.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

seeds=${1:-10} views=${VIEWS:-300000}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/n42-ra-mutants.XXXXXX"); trap 'rm -rf "$scratch"' EXIT
export RATTLE_SOURCE=${RATTLE_SOURCE:-$(realpath ../rattle/rattle)}

# hunt NAME PROGRAM FAULT PATTERN: half of the seeds have 4 members, and half 7.
hunt() {
  local name=$1 program=$2 fault=$3 pattern=$4 status seed caught=0 text= line jobs=()
  for ((seed = 1; seed <= seeds; seed++)); do
    # A run of all views takes a few seconds. A mutant that is still at it after 40 s hangs in an endless loop.
    { timeout -s KILL 40 "$program" $seed "$views" $((seed % 2 == 0 ? 7 : 4)) $fault > "$scratch/$name.$seed" 2>&1 ||
      { status=$?; [ $status != 124 ] && [ $status != 137 ]; } || echo "HANGS" >> "$scratch/$name.$seed"; } 2> /dev/null & jobs+=($!)
  done
  for job in "${jobs[@]}"; do wait "$job" || true; done
  for ((seed = 1; seed <= seeds; seed++)); do
    line=$(grep -m 1 "^BROKEN: $pattern" "$scratch/$name.$seed" || true)
    if [ -n "$line" ]; then caught=$((caught + 1)); text+=" $seed:$(sed -E 's/.*after ([0-9]+) views.*/\1/' <<< "$line")"
    elif [ $name = no-hash-of-blocks ] && grep -q '^HANGS' "$scratch/$name.$seed"; then caught=$((caught + 1)); text+=" $seed:hangs"
    else text+=" $seed:MISSED"; echo "$name, seed $seed: $(tail -n 1 "$scratch/$name.$seed")" >&2; fi
  done
  echo "$name: caught $caught of $seeds; seed:views$text"
  [ $caught = "$seeds" ]
}
# mutant NAME FILE SED FAULT PATTERN
mutant() {
  local there=$scratch/$1.d
  mkdir -p "$there/build"; cp -r build.sh watched.sh crates.list crates "$there/"; cp -r build/library-* "$there/build/"
  sed -i '/^\(storm\|bench\|state\|net\|node\) /d' "$there/crates.list"
  sed -i "$3" "$there/crates/$2"
  ! cmp -s "crates/$2" "$there/crates/$2" || { echo "$1: the rule is no longer where it was" >&2; return 1; }
  "$there/build.sh" release > "$scratch/$1.build" 2>&1 || { cat "$scratch/$1.build" >&2; return 1; }
  hunt "$1" "$there/build/release/sim" "$4" "$5"
}

engine=consensus/src/engine.rt certificate=consensus/src/certificate.rt journal=store/src/journal.rt range=consensus/src/range.rt
jobs=() bad=0
mutant no-lock-rule $engine 's/justify\.view >= self\.lock\.view && //' forks-only FORK & jobs+=($!)
mutant no-lock-in-note $engine 's/Some(note) => (note\.lock, /Some(note) => (Certificate::genesis(genesis), /' '' '.*forgot its lock' & jobs+=($!)
mutant vote-twice $journal 's/^    view > 0 \&\& view >= votes\.floor.*/    view > 0/' '' '.*\(signed twice\|voted backwards\)' & jobs+=($!)
mutant no-vote-order $journal 's/let goes_forward = .*/let goes_forward = view > votes.last[kind.index()].0;/' '' '.*voted backwards' & jobs+=($!)
mutant any-certificate $engine 's/certificate\.is_valid(kind, .*)$/certificate.kind == kind/' '' '.*' & jobs+=($!)
mutant certificate-of-another-view $certificate 's/verifier\.verify(\*member as usize, self\.kind, self\.view, &self\.block, signature)/& || verifier.verify(*member as usize, self.kind, self.view + 1, \&self.block, signature)/' '' '.*' & jobs+=($!)
mutant certificate-of-another-kind $certificate 's/^        if self\.kind != kind {/        if false {/' '' '.*' & jobs+=($!)
mutant certificate-of-another-block $engine 's/if justify\.block != block\.parent$/if false/' '' '.*' & jobs+=($!)
mutant too-few-votes $certificate 's/self\.votes\.len() != committee\.quorum() ||/self.votes.is_empty() ||/' '' '.*' & jobs+=($!)
mutant repeated-votes $certificate 's/if member < next ||/if/' '' '.*' & jobs+=($!)
mutant no-lock-check-at-the-vote $engine 's/ || !may_vote {$/ {/' '' '.*' & jobs+=($!)
mutant no-vote-signatures $engine 's/if !self\.verifier\.verify(from, kind, view, &block, &signature) {/if false {/' '' '.*' & jobs+=($!)
mutant no-hash-of-blocks $engine 's/ || is_full || block\.hash() != wanted {/ || is_full {/' '' '.*' & jobs+=($!)
mutant one-source-of-blocks $engine '/Message::Want { block: fetch\.block }/{n;s/.*//}' '' '.*' & jobs+=($!)
mutant range-without-valid-proof $engine '/is_linked(&range/{n;s/&& .*;/;/}' '' '.*' & jobs+=($!)
mutant range-of-another-block $range 's/ && range\.proof\.block == last$//' '' '.*' & jobs+=($!)
mutant range-with-a-gap $range 's/if header\.parent != last || header\.height != next {/if false {/' '' '.*' & jobs+=($!)
mutant one-source-of-ranges $engine 's/^            sync\.peer = (sync\.peer + 1) % members;$/            let _ = members;/' '' '.*' & jobs+=($!)
mutant no-longer-timers $engine 's/let doubled = .*/let doubled = first;/' '' '.*' & jobs+=($!)
hunt early-votes build/release/sim early-votes '.*' & jobs+=($!)
hunt lost-journals build/release/sim lost-journals '.*' & jobs+=($!)
for job in "${jobs[@]}"; do wait "$job" || bad=1; done
[ $bad = 0 ] || { echo "MUTANTS FAILED: the simulator missed something" >&2; exit 1; }
echo "all mutants caught"
