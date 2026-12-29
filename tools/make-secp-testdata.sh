#!/bin/bash
# make-secp-testdata.sh EIP7951 ECDH: flattens assets/eip-7951/test-vectors.json of Ethereum's EIPs, which come from Project
# Wycheproof. A line is HASH R S X Y and 1 or 0.
# ECDH is Wycheproof's testvectors_v1/ecdh_secp256k1_test.json. A line is SECRET, the public key with 64 or 33 bytes, and the shared secret, or - if
# the key has to be refused. Keys that aren't in the usual DER are left out, as nothing here reads DER keys.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
jq -r '.[] | [.Input | scan(".{1,64}")] + [if .Expected == "" then "0" else "1" end] | join(" ")' "$1" > p256.txt
jq -r '.testGroups[].tests[] | select(.result != "acceptable" or .flags[0] == "CompressedPublic") | .public as $key
  | (if ($key | length == 176 and startswith("3056301006072a8648ce3d020106052b8104000a03420004")) then $key[48:]
     elif ($key | length == 112 and startswith("3036301006072a8648ce3d020106052b8104000a032200")) then $key[46:] else empty end) as $key
  | "\("0" * 64 + .private | .[-64:]) \($key) \(if .result == "invalid" then "-" else .shared end)"' "$2" > secp256k1-ecdh.txt
