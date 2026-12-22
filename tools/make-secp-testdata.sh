#!/bin/bash
# make-secp-testdata.sh EIP7951: flattens assets/eip-7951/test-vectors.json of Ethereum's EIPs, which come from Project
# Wycheproof. A line is HASH R S X Y and 1 or 0.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
jq -r '.[] | [.Input | scan(".{1,64}")] + [if .Expected == "" then "0" else "1" end] | join(" ")' "$1" > p256.txt
