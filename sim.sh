#!/bin/bash
# sim.sh [VIEWS]: runs committees of 4 and 7 in simulated time, with bad networks, crashes and traitors, until they have
# lived that many views in all, and looks for forks. It needs `./build.sh release`.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

views=${1:-1000000} workers=${WORKERS:-16}
sim=$PWD/build/release/sim
folder=$(mktemp -d "${TMPDIR:-/tmp}/n42-ra-sim.XXXXXX")
trap 'rm -rf "$folder"' EXIT
seed=${SEED:-$(date +%s)}
echo "seed $seed"

jobs=() bad=0
for ((i = 0; i < workers; i++)); do
  "$sim" $((seed + i * 1000003)) $((views / workers + 1)) $((i % 2 == 0 ? 4 : 7)) > "$folder/$i" 2>&1 & jobs+=($!)
done
# In a world of this one, a member far behind asks two traitors in a row, and waits long for each.
"$sim" 1800997721 6900 7 > "$folder/$workers" 2>&1 & jobs+=($!)
for job in "${jobs[@]}"; do wait "$job" || bad=1; done
[ $bad = 0 ] || { grep -h '^BROKEN\|panicked' "$folder"/* >&2; echo "SIMULATION FAILED" >&2; exit 1; }
[ "$(grep -hc '^no fork$' "$folder"/* | sort -u)" = 1 ] || { echo "SIMULATION FAILED: a run ended without a verdict" >&2; exit 1; }
for members in 4 7; do
  echo "$members members:"
  files=(); for ((i = 0; i < workers; i++)); do ((i % 2 == (members == 7))) && files+=("$folder/$i"); done
  awk 'NF == 2 && $1 != "no" { if (!($1 in n)) order[++k] = $1; if ($1 ~ /^max-/) { if ($2 > n[$1]) n[$1] = $2 } else n[$1] += $2; n[$1] += 0 }
    END { for (i = 1; i <= k; i++) printf "  %s %d\n", order[i], n[order[i]] }' "${files[@]}"
done
echo "no fork"
