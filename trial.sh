#!/bin/bash
# trial.sh [WORLDS]: runs that many committees of 4 to 13 members of Profile 1 in simulated time, and looks for forks
# and for anything that is signed too early. Then it runs worlds that lose blocks everywhere, which
# the chain must survive, and four that break a rule, which must be noticed. It needs
# `./build.sh release`.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

worlds=${1:-100000} workers=${WORKERS:-15}
trial=$PWD/build/release/trial
folder=$(mktemp -d "${TMPDIR:-/tmp}/n42-ra-trial.XXXXXX")
trap 'rm -rf "$folder"' EXIT
seed=${SEED:-$(date +%s)} sizes=(4 7 10 5 6 8 13)
echo "seed $seed"

jobs=() bad=0
for ((i = 0; i < workers; i++)); do
  "$trial" $((seed + i * 1000003)) $((worlds / workers + 1)) ${sizes[i % ${#sizes[@]}]} > "$folder/$i" 2>&1 & jobs+=($!)
done
for job in "${jobs[@]}"; do wait "$job" || bad=1; done
[ $bad = 0 ] || { grep -h -A14 '^BROKEN\|panicked' "$folder"/* >&2; echo "TRIAL FAILED" >&2; exit 1; }
[ "$(grep -hc '^no fork$' "$folder"/* | sort -u)" = 1 ] || { echo "TRIAL FAILED: a run ended without a verdict" >&2; exit 1; }
awk 'NF == 2 && $1 != "no" { if (!($1 in n)) order[++k] = $1; if ($1 ~ /^max-/) { if ($2 > n[$1]) n[$1] = $2 } else n[$1] += $2 }
  END { for (i = 1; i <= k; i++) printf "%s %d\n", order[i], n[order[i]] }' "$folder"/*

# notices FAULT MEMBERS PATTERN
notices() {
  timeout 60 "$trial" 5 20000 $2 $1 > "$folder/$1" 2>&1 || true
  grep -q "^BROKEN: .*$3" "$folder/$1" || { echo "TRIAL FAILED: nobody noticed $1" >&2; exit 1; }
  echo "noticed $1"
}
# survives FAULT MEMBERS WORLDS COUNT
survives() {
  timeout 60 "$trial" 7 $3 $2 $1 > "$folder/$1-$2" 2>&1 || true
  grep -q '^no fork$' "$folder/$1-$2" || { grep -A14 '^BROKEN\|panicked' "$folder/$1-$2" >&2; echo "TRIAL FAILED: $1" >&2; exit 1; }
  # A run where it never happened says nothing.
  grep -q "^$4 [1-9]" "$folder/$1-$2" || { echo "TRIAL FAILED: no $4" >&2; exit 1; }
  echo "survived $1 with $2 members"
}
survives lost-bodies 4 300 helps
survives lost-bodies 7 1500 helps
survives lost-bodies 10 150 helps
survives lost-in-turn 4 200 reports-after-a-loss
survives lost-in-turn 7 100 reports-by-joining
survives lost-once 4 200 silent
survives lost-once 7 200 silent-with-absent
notices early-records 7 'on the disk\|recorded'
notices old-start 7 FORK
notices lost-locks 7 FORK
notices forks-only 4 FORK
echo "no fork"
