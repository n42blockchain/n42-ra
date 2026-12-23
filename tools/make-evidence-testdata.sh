#!/bin/bash
# make-evidence-testdata.sh N42_RS COMMIT: flattens the vectors of the committee's evidence, from n42-rs at a commit. Each
# line is KIND NUMBER HASH RECEIPTS_ROOT ACTIVE EVIDENCE ROOT, for the evidence of the block with this number and hash.
# The kind says which pool it is: that of the standard's genesis file, or the small one of a test of gov5.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
from() { git -C "$1" show "$2:crates/n42/h2-consensus/testdata/$3"; }
{
  from "$1" "$2" profile1/gov5/V2/roots.json | jq -r '.committeeEvidence[] | ["standard", .parentNumber, .parentHash,
    .parentReceiptsRoot, .activePoolSize, .evidence, .parentBeaconRoot] | map(tostring | ltrimstr("0x")) | join(" ")'
  # Its hash and receipts root are only in the evidence itself.
  from "$1" "$2" gov5_committee_evidence.txt | awk '$1 == "FIXTURE" && $2 == "small" {
      for (at = 3; at <= NF; at++) if (split($at, pair, "=") == 2) value[pair[1]] = pair[2] }
    END { print "small", 50, substr(value["ce"], 17, 64), substr(value["ce"], 281, 64), value["active"], value["ce"], value["root"] }'
} > evidence.txt
