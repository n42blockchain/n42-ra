#!/bin/bash
# make-ethereum-engine.sh FIXTURES OUT: flattens Ethereum's tests of the Engine API for Amsterdam into 48 files, OUT/0.txt to 47.txt, and those that change between chains into OUT/reorgs.txt.
# FIXTURES is as in make-ethereum-blocks.sh, and `ETHEREUM_ENGINE=OUT ./build.sh test eth_block` runs them.
#
# For each test: test NAME, rules and before as there, first HASH FIELD... with the 23 fields of the first header, then for each block
# payload REASON|- HASH STATE_ROOT PARAMETERS, where a reason begins with the code of the error if there is one, and after as there. A test that changes between chains has
# steps BLOCKS STEPS in place of payload and after, both in JSON as in the fixtures, where each block is the list of its parameters.
set -euo pipefail
fixtures=$(realpath "$1"); mkdir -p "$2"; out=$(realpath "$2")
cat > "$out/flatten.jq" <<'JQ'
def hex: ltrimstr("0x") | if . == "" then "-" else . end;
def rules: .config.blobSchedule as $all | .network | if test("AtTime15k$")
  then [["0", $all.Amsterdam], ["3a98", $all["Amsterdam" + ltrimstr("AmsterdamTo") | rtrimstr("AtTime15k")]]] else [["0", $all[.]]] end
  | map("\(.[0]) \(.[1] | "\(.target | hex) \(.max | hex) \(.baseFeeUpdateFraction | hex)")") | join(" ");
def accounts($word): to_entries[] | "\($word) \(.key | hex) \(.value.nonce | hex) \(.value.balance | hex) \(.value.code | hex)"
  + ([.value.storage | to_entries[] | " \(.key | hex)=\(.value | hex)"] | join(""));
to_entries[] | .key as $name | .value |
  "test \($name | sub("^tests/"; "") | gsub(" "; "_"))",
  "rules \(rules)",
  (.pre | accounts("before")),
  (.genesisBlockHeader | "first \(.hash | hex) \([.parentHash, .uncleHash, .coinbase, .stateRoot, .transactionsTrie, .receiptTrie, .bloom, .difficulty,
    .number, .gasLimit, .gasUsed, .timestamp, .extraData, .mixHash, .nonce, .baseFeePerGas, .withdrawalsRoot, .blobGasUsed, .excessBlobGas,
    .parentBeaconBlockRoot, .requestsHash, .blockAccessListHash, .slotNumber] | map(hex) | join(" "))"),
  (select(.steps) | "steps \(.blocks | map_values(.payload.params) | tojson) \(.steps | tojson | gsub(" "; "_"))"),
  (.engineNewPayloads // [] | .[] | "payload \(if .errorCode then "\(.errorCode):" else "" end)\(.validationError // "-") \(.params[0].blockHash | hex) \(.params[0].stateRoot | hex) \(.params | tojson)"),
  (.postState // {} | accounts("after"))
JQ
find "$fixtures/blockchain_tests_engine_reorg/for_amsterdam" -name '*.json' -print0 | LC_ALL=C sort -z | xargs -0 jq -r -f "$out/flatten.jq" > "$out/reorgs.txt"
flatten() { find "$fixtures"/blockchain_tests_engine/for_amsterdam* -name '*.json' | LC_ALL=C sort | awk -v n="$1" 'NR % 16 == n' | tr '\n' '\0' |
  xargs -0 jq -r -f "$out/flatten.jq" > "$out/$1.part"; }
for part in {0..15}; do flatten "$part" & done
for part in {0..15}; do wait -n; done
# One test after the other goes to the next file, as the slow ones stand together.
cat "$out"/{0..15}.part | awk -v out="$out" '/^test /{n++} {print > (out "/" n % 48 ".txt")}'
rm "$out"/{0..15}.part "$out/flatten.jq"
