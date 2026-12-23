#!/bin/bash
# make-wire-testdata.sh PROFILE1 SNAPPY: PROFILE1 is internal/testdata/profile1 of N42-gov5, and SNAPPY the Go module
# github.com/golang/snappy v1.0.0.
#
# gossip-parameters.txt has NAME VALUE, with times in milliseconds or beats. gossip.txt has: genesis HASH, topic NAME, id TOPIC DATA|- ID, limits DECODED ENCODED.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
jq -r 'def hex: ltrimstr("0x") | if . == "" then "-" else . end;
  "genesis \(.genesisHash | hex)", (.topics[] | select(.inG2) | "topic \(.topic)"),
  (.messageIds[] | "id \(.topic) \(.data | hex) \(.messageId | hex)"),
  "limits \(.router.maxDecodedMessageBytes) \(.router.maxMessageSizeBytes)"' \
  "$1/vectors/V9/gossipsub_parameters.json" > gossip.txt
jq -r '"seenMessagesTTLMs \(.router.seenMessagesTTLMs)", (.gossipSubParams | to_entries[] | "\(.key) \(.value)")' \
  "$1/vectors/V9/gossipsub_parameters.json" > gossip-parameters.txt
mkdir -p snappy
cp --no-preserve=mode "$2/testdata/Isaac.Newton-Opticks.txt" snappy/plain.txt
cp --no-preserve=mode "$2/testdata/Isaac.Newton-Opticks.txt.rawsnappy" snappy/plain.snappy
