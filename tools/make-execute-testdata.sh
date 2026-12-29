#!/bin/bash
# make-execute-testdata.sh PROFILE1: flattens the published vectors of execution, from internal/testdata/profile1 of
# N42-gov5. All values are in hexadecimal, except numbers of gas.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
define='def hex: ltrimstr("0x") | if . == "" then "-" else . end;
  def head: "\(.number) \(.timestamp) \(.parentHash | hex) \(.coinbase | hex) \(.gasLimit) \(.baseFeePerGas) \(.parentBeaconBlockRoot | hex) \(.prevRandao | hex)";
  def number: ltrimstr("0x") | reduce explode[] as $digit (0; . * 16 + ($digit | if . > 57 then . - 87 else . - 48 end));'

# NAME valid|invalid RAW, each alone in the first block.
jq -r "$define"' .cases[] | "\(.case) \(.verdict) \(.raw | hex)"' "$1/vectors/V4/transactions.json" > execute-validity.txt

# genesis CHAIN, then its blocks. block NAME, the header, STATE_ROOT, and RECEIPTS_ROOT, GAS_USED and REQUESTS_HASH or -,
# then its transactions: raw RAW STATUS|- GAS_SO_FAR|-. V12 has them on both sides of the time of Amsterdam.
{
  jq -r "$define"' "genesis state", (.blocks[] | "block \(.case) \(.header | head) \(.qmdbStateRoot | hex) - - -",
    (.transactions[] | "raw \(hex) - -"))' "$1/vectors/V3/main.json"
  for chain in logs:V10/eip7708_transfer_logs edges:V10b/eip7708_edge_cases; do
    jq -r --arg name "${chain%%:*}" "$define"' "genesis \($name)", (.cases[] |
      "block \(.case) \(.header | head) \(.qmdbStateRoot | hex) \(.receiptsRoot | hex) - -",
      (.transactions[] | "raw \(.raw | hex) \(.status) \(.cumulativeGasUsed)"))' "$1/vectors/${chain#*:}.json"
  done
  jq -r "$define"' "genesis amsterdam", (.blocks[] |
    "block \(.case)-\(.header.number) \(.header | .prevRandao = "0x" + "0" * 64 | head) \(.qmdbStateRoot | hex) \(.receiptsRoot | hex) - \(.requestsHash | hex)",
    (.transactions[] | "raw \(.raw | hex) \(.status) \(.cumulativeGasUsed)"))' "$1/vectors/V12/amsterdam_time.json"
  for chain in jumps:FUSED_OPS/fused_ops_vectors plain:P1_NO_0302/p1_no_0302_vectors; do
    jq -r --arg name "${chain%%:*}" "$define"' "genesis \($name)",
      "block \($name) \(.header | head) \(.qmdbStateRoot | hex) \(.receiptsRoot | hex) \(.gasUsed) -",
      (.transactions[] | "raw \(.raw | hex) \(.expected.status) \(.expected.cumulativeGasUsed)")' "$1/vectors/${chain#*:}.json"
  done
  jq -r "$define"' "genesis requests", (.blocks[] |
    (.header | .number |= number | .baseFeePerGas |= number | .coinbase = .miner | .prevRandao = .mixHash) as $header |
    "block \(.name) \($header | head) \(.executed | "\(.stateRoot | hex) \(.receiptsRoot | hex) \(.gasUsed) \(.requestsHash | hex)")",
    (.transactions[] | "raw \(hex) - -"))' "$1/vectors/V5/header_validity.json"
} > execute-blocks.txt

# NUMBER RAW CASE, each refused in the block of this number of the genesis "amsterdam", after its transactions.
jq -r "$define"' .refusals[] | "\(.block) \(.raw | hex) \(.case | gsub(" "; "-"))"' "$1/vectors/V12/amsterdam_time.json" > execute-refusals.txt

# receipt STATUS GAS_SO_FAR ENCODING ADDRESS:TOPIC/..:DATA,..|-, root INDEX,..|- ROOT, rewards ADDRESS:WEI,..|- ROOT, and
# for two blocks of V5 with one transfer each: bloom RAW BLOOM RECEIPTS_ROOT.
{
  jq -r "$define"' (.receipts[] | "receipt \(.status) \(.cumulativeGasUsed) \(.encoding | hex) \([.logs[] | "\(.address | hex):\([.topics[] | hex] | join("/")):\(.data | hex)"] | join(",") | if . == "" then "-" else . end)"),
    (.receiptsRoots[] | "root \(.receiptIndexes | join(",") | if . == "" then "-" else . end) \(.receiptsRoot | hex)"),
    (.withdrawalsRoots[] | "rewards \([.rewards[] | "\(.address | hex):\(.amountWei)"] | join(",") | if . == "" then "-" else . end) \(.withdrawalsRoot | hex)")' \
    "$1/vectors/V2/roots.json"
  jq -r "$define"' .blocks[] | select(.name | endswith("-transfer")) |
    "bloom \(.transactions[0] | hex) \(.executed.logsBloom | hex) \(.executed.receiptsRoot | hex)"' "$1/vectors/V5/header_validity.json"
} > execute-roots.txt

# extend BASE VECTOR NAME: the genesis file of a vector. Some have their codes in base64.
extend() {
  local additions address code
  additions=$(jq -c .allocAdditions "$2")
  for address in $(jq -r 'to_entries[] | select(.value.code) | .key' <<< "$additions"); do
    code=$(jq -r --arg a "$address" '.[$a].code' <<< "$additions")
    [[ $code = 0x* ]] || code=0x$(base64 -d <<< "$code" | od -An -v -tx1 | tr -d ' \n')
    additions=$(jq -c --arg a "$address" --arg code "$code" '.[$a].code = $code | .[$a].nonce |= "0x\(. // 0)"' <<< "$additions")
  done
  jq --argjson additions "$additions" '.alloc += $additions' "$1" > "genesis/$3.json"
}
extend "$1/standard_genesis.json" "$1/vectors/V10/eip7708_transfer_logs.json" logs
extend "$1/standard_genesis.json" "$1/vectors/V10b/eip7708_edge_cases.json" edges
extend "$1/standard_genesis.json" "$1/vectors/FUSED_OPS/fused_ops_vectors.json" jumps
extend "$1/standard_genesis.json" "$1/vectors/P1_NO_0302/p1_no_0302_vectors.json" plain
extend "$1/standard_genesis.json" "$1/vectors/V12/amsterdam_time.json" amsterdam
jq '.config.amsterdamTime = 1795564803' genesis/amsterdam.json > genesis/new.json && mv genesis/new.json genesis/amsterdam.json
extend "$1/vectors/V1/genesis_8s.json" "$1/vectors/V5/header_validity.json" requests
