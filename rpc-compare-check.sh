#!/bin/bash
# rpc-compare-check.sh DIR: takes the kept answers of ra from DIR for both sides, and checks that rpc-compare.sh passes them, but neither
# one changed answer of each method, nor a method without an answer that both gave.
set -euo pipefail
here=$(dirname "$(realpath "$0")"); d=$(mktemp -d "${TMPDIR:-/tmp}/rpc-check.XXXXXX")
fresh() { for n in blocks hashes state; do cp "$from/$n.q" "$from/$n.ra" "$1/"; cp "$from/$n.ra" "$1/$n.other"; done; }
from=$1; mkdir "$d/same"; fresh "$d/same"
"$here/rpc-compare.sh" "$d/same" > "$d/same/out" || { echo "equal answers don't pass, see $d/same/out"; exit 1; }
one() { # FILE METHOD
  local m=$d/$2 id
  for id in $(jq -r --arg m "$2" 'select(.[0] == $m) | input_line_number' "$from/$1.q"); do
    jq -e --argjson id "$id" 'select(.[0] == $id) | .[1] | . != null and . != [] and (type != "object" or (has("error") | not))' "$from/$1.ra" > /dev/null && break
  done
  mkdir "$m" "$m.gone"; fresh "$m"; fresh "$m.gone"
  jq -c --argjson id "$id" 'if .[0] == $id then .[1] |= (. as $all | first([], paths | select(. as $p | $all | getpath($p) | type | . != "object" and . != "array")) as $p | setpath($p; "changed")) else . end' "$from/$1.ra" > "$m/$1.other"
  for f in blocks hashes state; do
    ids=$(jq -c --arg m "$2" 'select(.[0] == $m) | input_line_number' "$from/$f.q" | jq -sc 'map({(tostring): true}) | add // {}')
    for side in ra other; do jq -c --argjson ids "$ids" 'if $ids[.[0] | tostring] then .[1] = {error: true} else . end' "$from/$f.ra" > "$m.gone/$f.$side"; done
  done
  ! "$here/rpc-compare.sh" "$m" > "$m/out" && grep -q ^DIFFERS "$m/out" || { echo "a changed answer of $2 passes, see $m/out"; return 1; }
  ! "$here/rpc-compare.sh" "$m.gone" > "$m.gone/out" && grep -q "^RED $2:" "$m.gone/out" || { echo "$2 without an answer passes, see $m.gone/out"; return 1; }
  echo "$2: a changed answer and none at all are both noticed"
}
export -f one fresh; export here d from
for f in blocks hashes state; do jq -r '.[0]' "$from/$f.q" | sort -u | sed "s/^/$f /"; done | sort -uk2,2 | xargs -P 6 -L 1 bash -c 'one "$0" "$1"'
rm -r -- "${d:?}"
