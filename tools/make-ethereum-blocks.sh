#!/bin/bash
# make-ethereum-blocks.sh FIXTURES OUT: flattens Ethereum's block tests for all forks into 48 files, OUT/0.txt to 47.txt.
# FIXTURES is the unpacked fixtures.tar.gz of a release of github.com/ethereum/execution-specs, such as tests@v21.0.3.
# They are too long for this repository. `ETHEREUM_BLOCKS=OUT ./build.sh test eth_block` runs them.
#
# All values are in hexadecimal, and "-" is an empty one. For each test: test NAME, rules [SINCE FORK TARGET MOST FRACTION]..., the last three for blobs, before ADDRESS NONCE BALANCE CODE [SLOT=VALUE ...]
# for each account, genesis HASH RLP, block HASH RLP for each block that is right, wrong REASON RLP for each other, and after ... for all accounts.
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
  "genesis \(.genesisBlockHeader.hash | hex) \(.genesisRLP | hex)",
  (.blocks[] | if .expectException then "wrong \(.expectException) \(.rlp | hex)" else "block \(.blockHeader.hash | hex) \(.rlp | hex)" end),
  (.postState | accounts("after"))
JQ
flatten() { find "$fixtures"/blockchain_tests/for_{frontier,homestead,tangerinewhistle,spuriousdragon,byzantium,constantinoplefix,istanbul,berlin,london,paris,shanghai,cancun,prague,osaka,bpo,amsterdam}* -name '*.json' | LC_ALL=C sort | awk -v n="$1" 'NR % 16 == n' | tr '\n' '\0' |
  xargs -0 jq -r -f "$out/flatten.jq" > "$out/$1.part"; }
for part in {0..15}; do flatten "$part" & done
for part in {0..15}; do wait -n; done
# One test after the other goes to the next file, as the slow ones stand together.
cat "$out"/{0..15}.part | awk -v out="$out" '/^test /{n++} {print > (out "/" n % 48 ".txt")}'
rm "$out"/{0..15}.part "$out/flatten.jq"
