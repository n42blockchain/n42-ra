#!/bin/bash
# make-execute-testdata.sh PROFILE1: flattens the published vectors of execution, from internal/testdata/profile1 of
# N42-gov5. All values are in hexadecimal, except numbers of gas.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
define='def hex: ltrimstr("0x") | if . == "" then "-" else . end;
  def head: "\(.number) \(.timestamp) \(.parentHash | hex) \(.coinbase | hex) \(.gasLimit) \(.baseFeePerGas) \(.parentBeaconBlockRoot | hex)";'

# NAME valid|invalid RAW, each alone in the first block.
jq -r "$define"' .cases[] | "\(.case) \(.verdict) \(.raw | hex)"' "$1/vectors/V4/transactions.json" > execute-validity.txt

# block CHAIN NAME, the header, STATE_ROOT and RECEIPTS_ROOT|-, then its transactions: raw RAW STATUS|- GAS_SO_FAR|-.
{
  jq -r "$define"' .blocks[] | "block state \(.case) \(.header | head) \(.qmdbStateRoot | hex) -", (.transactions[] | "raw \(hex) - -")' \
    "$1/vectors/V3/main.json"
  jq -r "$define"' .cases[] | "block logs \(.case) \(.header | head) \(.qmdbStateRoot | hex) \(.receiptsRoot | hex)",
    (.transactions[] | "raw \(.raw | hex) \(.status) \(.cumulativeGasUsed)")' "$1/vectors/V10/eip7708_transfer_logs.json"
} > execute-blocks.txt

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

# The genesis file of V10. Its codes are in base64.
additions=$(jq -c .allocAdditions "$1/vectors/V10/eip7708_transfer_logs.json")
for address in $(jq -r 'to_entries[] | select(.value.code) | .key' <<< "$additions"); do
  code=0x$(jq -r --arg a "$address" '.[$a].code' <<< "$additions" | base64 -d | od -An -v -tx1 | tr -d ' \n')
  additions=$(jq -c --arg a "$address" --arg code "$code" '.[$a].code = $code | .[$a].nonce |= "0x\(.)"' <<< "$additions")
done
jq --argjson additions "$additions" '.alloc += $additions' "$1/standard_genesis.json" > genesis/logs.json
