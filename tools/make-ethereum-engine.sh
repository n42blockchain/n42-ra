#!/bin/bash
# make-ethereum-engine.sh FIXTURES OUT: flattens Ethereum's tests of the Engine API for the forks since Paris into 48 files, OUT/0.txt to 47.txt, and those that change between chains into OUT/reorgs.txt.
# FIXTURES is as in make-ethereum-blocks.sh, and `ETHEREUM_ENGINE=OUT ./build.sh test eth_block` runs them.
#
# For each test: test NAME, rules and before as there, first HASH FIELD... with the fields of the first header, then for each block
# payload REASON|- HASH STATE_ROOT PARAMETERS VERSION, the last one that of the method, where a reason begins with the code of the error if there is one, and after as there. A test that changes between chains has
# steps BLOCKS STEPS in place of payload and after, both in JSON as in the fixtures, where each block is the list of its parameters and the version of the method.
set -euo pipefail
fixtures=$(realpath "$1"); mkdir -p "$2"; out=$(realpath "$2")
cat > "$out/flatten.jq" <<'JQ'
def hex: ltrimstr("0x") | if . == "" then "-" else . end;
def rules: (.config.blobSchedule // {}) as $all | (.network | rtrimstr("AtTime15k") | split("To")) as [$first, $then]
  | [["0", $first], (select($then) | ["3a98", if $all[$then] or ($then | startswith("BPO") | not) then $then else $first + $then end])]
  | map("\(.[0]) \(.[1] | sub("^BPO.*"; "Osaka") | sub("^Amsterdam.*"; "Amsterdam")) \($all[.[1]] // {target: "0", max: "0", baseFeeUpdateFraction: "0"} | "\(.target | hex) \(.max | hex) \(.baseFeeUpdateFraction | hex)")") | join(" ");
def accounts($word): to_entries[] | "\($word) \(.key | hex) \(.value.nonce | hex) \(.value.balance | hex) \(.value.code | hex)"
  + ([.value.storage | to_entries[] | " \(.key | hex)=\(.value | hex)"] | join(""));
to_entries[] | .key as $name | .value |
  "test \($name | sub("^tests/"; "") | gsub(" "; "_"))",
  "rules \(rules)",
  (.pre | accounts("before")),
  (.genesisBlockHeader | "first \(.hash | hex) \([.parentHash, .uncleHash, .coinbase, .stateRoot, .transactionsTrie, .receiptTrie, .bloom, .difficulty,
    .number, .gasLimit, .gasUsed, .timestamp, .extraData, .mixHash, .nonce, .baseFeePerGas, .withdrawalsRoot, .blobGasUsed, .excessBlobGas,
    .parentBeaconBlockRoot, .requestsHash, .blockAccessListHash, .slotNumber] | map(values | hex) | join(" "))"),
  (select(.steps) | "steps \(.blocks | map_values(.payload.params + [.payload.newPayloadVersion]) | tojson) \(.steps | tojson | gsub(" "; "_"))"),
  (.engineNewPayloads // [] | .[] | "payload \(if .errorCode then "\(.errorCode):" else "" end)\(.validationError // "-") \(.params[0].blockHash | hex) \(.params[0].stateRoot | hex) \(.params | tojson) \(.newPayloadVersion)"),
  (.postState // {} | accounts("after"))
JQ
find "$fixtures"/blockchain_tests_engine_reorg/for_{paris,shanghai,cancun,prague,osaka,bpo,amsterdam}* -name '*.json' -print0 | LC_ALL=C sort -z | xargs -0 jq -r -f "$out/flatten.jq" > "$out/reorgs.txt"
flatten() { find "$fixtures"/blockchain_tests_engine/for_{paris,shanghai,cancun,prague,osaka,bpo,amsterdam}* -name '*.json' | LC_ALL=C sort | awk -v n="$1" 'NR % 16 == n' | tr '\n' '\0' |
  xargs -0 jq -r -f "$out/flatten.jq" > "$out/$1.part"; }
for part in {0..15}; do flatten "$part" & done
for part in {0..15}; do wait -n; done
# One test after the other goes to the next file, as the slow ones stand together.
cat "$out"/{0..15}.part | awk -v out="$out" '/^test /{n++} {print > (out "/" n % 48 ".txt")}'
rm "$out"/{0..15}.part "$out/flatten.jq"
