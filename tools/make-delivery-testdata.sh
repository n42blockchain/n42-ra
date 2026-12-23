#!/bin/bash
# make-delivery-testdata.sh N42_RS COMMIT: flattens the vector V13 of N42's shared standard, for messages that go to one
# member alone (AM42), from n42-rs at a commit. Bytes are hexadecimal without a prefix. Each line begins with its kind:
#   chain ID GENESIS_HASH        sender MEMBER KEY        window MILLISECONDS
#   message NAME FRAMED_REQUEST ENVELOPE
#   step CASE MILLISECONDS PEER MESSAGE RESULT CHECKS_IN_FLIGHT IS_READY HAS_COMMITTEE
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
source=$(mktemp)
trap 'rm -f "$source"' EXIT
git -C "$1" show "$2:crates/n42/h2-consensus/testdata/profile1/AM42/consensus_msg.json" > "$source"
sha256sum < "$source"
jq -r '
  def bare: ltrimstr("0x");
  "chain \(.chainId) \(.genesisHash | bare)", "sender \(.sender.index) \(.sender.blsPublicKey | bare)", "window \(.windowMs)",
  (.messages | to_entries[] | "message \(.key) \(.value.framedRequest | bare) \(.value.envelope | bare)"),
  (.cases[] | .name as $case | .steps[] | "step \($case) \(.atMs) \(.peer) \(.message) \(.result) \(.checksInFlight // 0) " +
    "\(.receiverReady != false) \(.committeeKnown != false)")' "$source" > delivery.txt
