#!/bin/bash
# rpc-compare.sh RA OTHER [BLOCKS]: asks two nodes the same, at the last blocks that both have, and compares each field that both answers have.
# RAW=1 also asks for the raw forms and the calls of transactions, which the nodes give only with their debug names on.
# Prints how many answers were compared, each differing field with an example, and the fields that only one of them has. Status 1 if a value differs.
# With each method: how many answers were compared, and RED if there was none, or one that only one node gave.
# rpc-compare.sh DIR compares the kept answers of an earlier run again.
set -uo pipefail
if [ -d "$1" ]; then d=$1; else
ra=$1 other=$2 blocks=${3:-200}; d=$(mktemp -d "${TMPDIR:-/tmp}/rpc.XXXXXX"); echo "$d"
ask() { curl -sf --max-time 30 -H 'content-type: application/json' --data-binary @- "$1"; }
newest() { echo '{"jsonrpc":"2.0","id":1,"method":"eth_blockNumber","params":[]}' | ask "$1" | jq -r .result; }
a=$(newest "$ra") b=$(newest "$other"); [ -n "$a" ] && [ -n "$b" ] || { echo "a node doesn't answer"; exit 2; }
last=$((a < b ? a : b)); first=$((last - blocks + 1)); [ $first -ge 0 ] || first=0
# QUESTIONS NAME: the questions of a file, one per line as [METHOD, PARAMS], go to both in parts of 100.
both() {
  jq -c '{jsonrpc:"2.0", id:input_line_number, method:.[0], params:.[1]}' "$d/$1.q" | split -l 100 - "$d/$1.part."
  for part in "$d/$1".part.*; do for side in ra other; do jq -cs . "$part" | ask "${!side}" | jq -c '.[] | [.id, (if has("error") then {error: .error.code} else .result end)]' >> "$d/$1.$side" || echo "no answer to $1" >&2; done; done
}
for ((n = first; n <= last; n++)); do printf '["eth_getBlockByNumber",["0x%x",true]]\n["eth_getBlockReceipts",["0x%x"]]\n["eth_getLogs",[{"fromBlock":"0x%x","toBlock":"0x%x"}]]\n["eth_getBlockTransactionCountByNumber",["0x%x"]]\n' $n $n $n $n $n; done > "$d/blocks.q"
[ -z "${RAW:-}" ] || for ((n = first; n <= last; n++)); do printf '["debug_getRawHeader",["0x%x"]]\n["debug_getRawBlock",["0x%x"]]\n["debug_getRawReceipts",["0x%x"]]\n' $n $n $n; done >> "$d/blocks.q"
both blocks
jq -r '.[1] | objects | .transactions[]? | .hash' "$d/blocks.ra" | head -n 300 | jq -Rc --arg raw "${RAW:-}" '["eth_getTransactionByHash",[.]], ["eth_getTransactionReceipt",[.]], ["eth_getRawTransactionByHash",[.]], (if $raw == "" then empty else ["debug_getRawTransaction",[.]], ["debug_traceTransaction",[.,{tracer:"callTracer"}]], ["trace_transaction",[.]] end)' > "$d/hashes.q"
[ ! -s "$d/hashes.q" ] || both hashes
# The state after the last one of the blocks, and after one up to 100 before it, for the leaders too, who get fees with each block.
jq -r '.[1] | objects | .miner, (.transactions[]? | .from, .to // empty)' "$d/blocks.ra" | sort -u | head -n 100 |
  jq -Rc --arg new "$(printf 0x%x "$last")" --arg old "$(printf 0x%x $((last - 100 > first ? last - 100 : first)))" '($new, $old) as $at | ["eth_getBalance",[.,$at]], ["eth_getTransactionCount",[.,$at]], ["eth_getCode",[.,$at]], ["eth_getStorageAt",[.,"0x0",$at]], ["eth_call",[{to:.},$at]], ["eth_estimateGas",[{to:.},$at]]' > "$d/state.q"
printf '["eth_feeHistory",["0x14","0x%x",[10,50,90]]]\n["eth_chainId",[]]\n["net_version",[]]\n["eth_getBlockByNumber",["earliest",false]]\n' "$last" >> "$d/state.q"
jq -r '.[1] | objects | .hash // empty' "$d/blocks.ra" | grep -E '^0x' | head -n 50 | jq -Rc '["eth_getBlockByHash",[.,false]], ["eth_getTransactionByBlockHashAndIndex",[.,"0x0"]]' >> "$d/state.q"
both state
fi
status=0
# For each method: answers that both gave, refusals of both, null from both, and all else, such as an answer that only one gave.
for name in blocks hashes state; do
  [ -s "$d/$name.q" ] || continue
  for side in ra other; do jq -r '[.[0], (.[1] | if . == null then "null" elif type == "object" and has("error") then "refused" else "value" end)] | @tsv' "$d/$name.$side" | sort -u > "$d/$name.$side.kinds"; done
  jq -r '.[0]' "$d/$name.q" | awk -v OFS='\t' '{ print NR, $0 }' | awk -F'\t' 'FNR == 1 { part++ } part == 1 { ra[$1] = $2 } part == 2 { other[$1] = $2 } part == 3 { print $2, ra[$1] "", ra[$1] == other[$1] }' OFS='\t' "$d/$name.ra.kinds" "$d/$name.other.kinds" -
done | awk -F'\t' '{ all[$1]++; if ($3 && $2 != "") n[$1, $2]++; else odd[$1]++ }
  END { for (m in all) { v = n[m, "value"] + 0; bad = !v || odd[m]; red += bad; printf "%s%s: %d compared, %d refused by both, %d null at both, %d not comparable\n", bad ? "RED " : "", m, v, n[m, "refused"], n[m, "null"], odd[m] }; exit red > 0 || !NR }' | sort > "$d/methods"
[ "${PIPESTATUS[1]}" = 0 ] || status=1
cat "$d/methods"
for name in blocks hashes state; do
  [ -s "$d/$name.ra" ] || continue
  # Each value by its path, with the places in lists left out of the name.
  for side in ra other; do jq -r '.[0] as $id | .[1] | ([], paths) as $p | select(getpath($p) | (type != "object" and type != "array") or length == 0) | [($id|tostring) + "/" + ($p|map(tostring)|join(".")), (getpath($p)|tojson)] | @tsv' "$d/$name.$side" | LC_ALL=C sort -t$'\t' -k1,1 > "$d/$name.$side.tsv"; done
  echo "== $name: $(wc -l < "$d/$name.ra.tsv") values of ra, $(wc -l < "$d/$name.other.tsv") of the other"
  LC_ALL=C join -t$'\t' "$d/$name.ra.tsv" "$d/$name.other.tsv" | awk -F'\t' '$2 != $3 { f = $1; gsub(/[0-9]+/, "N", f); n[f]++; if (!(f in e)) e[f] = $0 } END { for (f in n) print "DIFFERS", n[f], f, substr(e[f], 1, 300) }' > "$d/$name.differs"
  cat "$d/$name.differs"; [ ! -s "$d/$name.differs" ] || status=1
  for side in 1 2; do LC_ALL=C join -t$'\t' -v $side "$d/$name.ra.tsv" "$d/$name.other.tsv" | cut -f1 | sed 's/[0-9]\+/N/g' | sort | uniq -c | sed "s/^/only in $side:/"; done
done
exit $status
