#!/usr/bin/env bash
# Writes testdata/includability.json from the vectors that n42-rs publishes as p1_includability_vectors.json (schema 5):
#   tools/make-include-testdata.sh FILE
# It leaves out the descriptions and the headers' fields, which are in their encoded form too.
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(sha256sum < "$1" | cut -d' ' -f1)" = 1579105f5eb766b2b1b048e33cbddaeb7be6e25570d10b793df165824440fdcc ]
jq -c '{
  schema, chainId: .chain.chainId, secrets: (.keys | map_values(.secret)),
  vectors: [.vectors[] | {
    name, parent, header: .header.rlp, votedBlockHash, maxBlockBytes, parentState, expectedPostStateRoot,
    body: (.body | if .transactionTemplate then .transactionTemplate |= del(.rule) else . end),
    vote: .expected.result, checks: (.expected.check | if . == null then [] elif type == "array" then . else [.] end),
    import: .import.result
  }]
}' "$1" | sed 's/},{"name"/},\n{"name"/g' > testdata/includability.json
