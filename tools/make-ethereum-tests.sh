#!/bin/bash
# make-ethereum-tests.sh FIXTURES OUT: flattens Ethereum's state tests for all forks into 48 files, OUT/0.txt to 47.txt, and those of transactions without a state into OUT/alone.txt.
# FIXTURES is the unpacked fixtures.tar.gz of a release of github.com/ethereum/execution-specs, such as tests@v21.0.3.
# They are too long for this repository. `ETHEREUM_TESTS=OUT ./build.sh test eth_block` runs them.
#
# All values are in hexadecimal, and "-" is an empty one. For each test: test NAME, block CHAIN NUMBER TIME MAKER
# GAS_LIMIT BASE_FEE RANDOM SLOT EXCESS_BLOB_GAS FORK TARGET MOST FRACTION, the last three for blobs, before ADDRESS NONCE BALANCE CODE [SLOT=VALUE ...] for each account, tx RAW, then
# refused REASON, or result STATUS GAS (none before Byzantium) with log ADDRESS TOPIC,..|- DATA for each log, and after ... for all accounts.
set -euo pipefail
fixtures=$(realpath "$1"); mkdir -p "$2"; out=$(realpath "$2")
cat > "$out/flatten.jq" <<'JQ'
def hex: ltrimstr("0x") | if . == "" then "-" else . end;
def accounts($word): to_entries[] | "\($word) \(.key | hex) \(.value.nonce | hex) \(.value.balance | hex) \(.value.code | hex)"
  + ([.value.storage | to_entries[] | " \(.key | hex)=\(.value | hex)"] | join(""));
to_entries[] | .key as $name | .value as $test | $test.post | to_entries[] | .key as $fork | .value | to_entries[] | .key as $at | .value as $post |
  ($test.config.blobSchedule[$fork] // {target: "0", max: "0", baseFeeUpdateFraction: "0"} | "\($fork) \(.target | hex) \(.max | hex) \(.baseFeeUpdateFraction | hex)") as $rules |
  "test \($name | sub("^tests/"; "") | gsub(" "; "_"))/\($at)",
  ($test.env | "block \($test.config.chainid | hex) \(.currentNumber | hex) \(.currentTimestamp | hex) \(.currentCoinbase | hex) \(.currentGasLimit | hex) \(.currentBaseFee // "0" | hex) \(if .currentRandom and (.currentDifficulty // "0x00") == "0x00" then .currentRandom else .currentDifficulty end | hex) \(.slotNumber // "0" | hex) \(.currentExcessBlobGas // "0" | hex) \($rules)"),
  ($test.pre | accounts("before")),
  "tx \($post.txbytes | hex)",
  (if $post.expectException then "refused \($post.expectException | gsub("TransactionException."; ""))"
   elif $post.receipt == null then "result - -"
   else ($post.receipt | "result \(if .status then 1 else 0 end) \(.cumulativeGasUsed | hex)",
     (.logs[] | "log \(.address | hex) \([.topics[] | hex] | join(",") | if . == "" then "-" else . end) \(.data | hex)")) end),
  ($post.state | accounts("after"))
JQ
# Those of a transaction by itself go into alone.txt: test NAME, then alone RAW REASON FORK, or alone RAW - HASH SENDER GAS FORK.
find "$fixtures"/transaction_tests/for_{frontier,homestead,tangerinewhistle,spuriousdragon,byzantium,constantinoplefix,istanbul,berlin,london,paris,shanghai,cancun,prague,osaka,amsterdam} -name '*.json' -print0 | LC_ALL=C sort -z | xargs -0 jq -r 'def hex: ltrimstr("0x") | if . == "" then "-" else . end;
  to_entries[] | "test \(.key | sub("^tests/"; "") | gsub(" "; "_"))", (.value | .txbytes as $raw | .result | to_entries[] | .key as $fork | .value |
  "alone \($raw | hex) \(.exception // "- \(.hash | hex) \(.sender | hex) \(.intrinsicGas | hex)") \($fork)")' > "$out/alone.txt"
flatten() { find "$fixtures"/state_tests/for_{frontier,homestead,tangerinewhistle,spuriousdragon,byzantium,constantinoplefix,istanbul,berlin,london,paris,shanghai,cancun,prague,osaka,amsterdam}* -name '*.json' | LC_ALL=C sort | awk -v n="$1" 'NR % 16 == n' | tr '\n' '\0' |
  xargs -0 jq -r -f "$out/flatten.jq" > "$out/$1.part"; }
for part in {0..15}; do flatten "$part" & done
for part in {0..15}; do wait -n; done
# One test after the other goes to the next file, as the slow ones stand together.
cat "$out"/{0..15}.part | awk -v out="$out" '/^test /{n++} {print > (out "/" n % 48 ".txt")}'
rm "$out"/{0..15}.part "$out/flatten.jq"
