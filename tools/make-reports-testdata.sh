#!/bin/bash
# make-reports-testdata.sh N42_RS COMMIT: flattens the vectors of the reports on views, V14-1 of N42's shared standard,
# from n42-rs at a commit. Bytes are hexadecimal without a prefix, and `-` stands for nothing. Each line begins with its
# kind:
#   key KEY, of each member, the first one first       chain ID GENESIS_HASH
#   report NAME TENURE EPOCH_LENGTH NONCE BODY PREIMAGE accept LEADS_TO|-  or  refuse CHECK[,CHECK...]
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
git -C "$1" show "$2:crates/n42/h2-wire/testdata/v14_draft_vectors.json" | jq -r '
  def bare: if . then ltrimstr("0x") else "-" end;
  def reports($tenure; $epoch): .nonce as $nonce | to_entries[] | select(.value | type == "object" and has("result")) |
    [ "report", .key, $tenure, $epoch, (.value.checked_against_nonce // $nonce | bare), (.value.response_body | bare),
      (.value.preimage | bare) ] +
    (if .value.result.accept then ["accept", .value.result.enter // "-"]
     else ["refuse", ([.value.result.check] | flatten | join(","))] end) | map(tostring) | join(" ");
  (.pubkeys[] | "key " + bare), "chain \(.chain_id) \(.genesis_hash | bare)",
  (.item1_view_report | reports(1; 0)),
  (.item1_view_report_tenure8 | reports(.leader_tenure; .epoch_length))' > profile-reports.txt
