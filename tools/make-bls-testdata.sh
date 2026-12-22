#!/bin/bash
# make-bls-testdata.sh PROFILE1 EIP2537 HASH: flattens published vectors for BLS12-381. All values are in hexadecimal.
# PROFILE1 is internal/testdata/profile1 of N42-gov5, EIP2537 a folder with the vectors of that EIP from Ethereum's
# execution tests, and HASH the file BLS12381G2_XMD_SHA-256_SSWU_RO_.json of RFC 9380's vectors, as blst has it.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
header=$1/vectors/V1/header_profile_v1.json messages=$1/vectors/V6/consensus_messages_v6.json
define='def hex: ltrimstr("0x"); def reversed: split(",") | "\(.[1] | hex) \(.[0] | hex)";'

# MESSAGE|- and the point: the parts of x and of y with u, each before the one without.
jq -r "$define"' .vectors[] | "\(if .msg == "" then "-" else (.msg | explode | map([(. / 16 | floor), . % 16] | map("0123456789abcdef"[.:.+1]) | join("")) | join("")) end) \(.P.x | reversed) \(.P.y | reversed)"' "$3" > bls-hash.txt

# one SECRET PUBLIC MESSAGE SIGNATURE, or many PUBLIC,.. MESSAGE SIGNATURE.
{
  jq -r "$define"' .validators as $all | .headers[] | $all[.signerIndex] as $who |
    "one \($who.blsSecretKey | hex) \($who.blsPublicKey | hex) \(.sealHash | hex) \(.seal | hex)"' "$header"
  jq -r "$define"' .validators as $all | .messages[] | select(.signer | test("^validator [0-9]+( |$)")) | select(.type != "newView") |
    $all[.signer | capture("^validator (?<n>[0-9]+)").n | tonumber] as $who |
    "one \($who.blsSecretKey | hex) \($who.blsPublicKey | hex) \(.signingPreimage | hex) \(.signature | hex)"' "$messages"
  jq -r "$define"' .validators as $all | .messages[] | select(.signer == "validators 0,1,2") |
    "many \([$all[0:3][].blsPublicKey | hex] | join(",")) \(.signingPreimage | hex) \(.signature | hex)"' "$messages"
  # The same message, signed by 67 of 100: in the wire bytes the signature comes after two hashes and its length.
  jq -r "$define"' (.messages[] | select(.type == "decide") | .signingPreimage | hex) as $message |
    .sizes[] | select(.n == 100) | "many \([.blsPublicKeys[0:67][] | hex] | join(",")) \($message) \(.decideWire | hex | .[202:394])"' "$messages"
} > bls-signatures.txt

# pairing INPUT 1|0|refused, or first|second INPUT EXPECTED for a multiple of a point.
{
  jq -r '.[] | "pairing \(.Input) \(.Expected[-1:])"' "$2/pairing_check_bls.json"
  jq -r '.[] | select((.Input | length) > 0 and (.Input | length) % 768 == 0) | "pairing \(.Input) refused"' "$2/fail-pairing_check_bls.json"
  jq -r '.[] | "first \(.Input) \(.Expected)"' "$2/mul_G1_bls.json"
  jq -r '.[] | "second \(.Input) \(.Expected)"' "$2/mul_G2_bls.json"
} > bls-points.txt
