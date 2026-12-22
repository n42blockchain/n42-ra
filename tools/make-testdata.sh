#!/bin/bash
# make-testdata.sh VOI_TESTDATA GO_SIGN_INPUT: flattens published vectors, and makes SHA-2 ones with coreutils.
# Each Ed25519 line is: EXPECTED(1|0) PUBLIC_KEY SIGNATURE MESSAGE|- NOTE. All values are in hexadecimal.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"

zcat "$1/eddsa_test.json.gz" | jq -r '.testGroups[] | .key.pk as $pk | .tests[] |
  "\(if .result == "valid" then 1 else 0 end) \($pk) \(if .sig == "" then "-" else .sig end) \(if .msg == "" then "-" else .msg end) wycheproof-\(.tcId)"' > ed25519-wycheproof.txt

# The rule: cofactorless, no small-order A, and no non-canonical A or R. A small-order R is allowed.
zcat "$1/ed25519vectors.json.gz" | jq -r 'to_entries[] | .key as $at | .value | (.Flags // []) as $f |
  "\(if ($f | any(. == "LowOrderA" or . == "LowOrderResidue" or . == "NonCanonicalA" or . == "NonCanonicalR")) then 0 else 1 end) \(.A) \(.R)\(.S) \(.M | explode | map([(. / 16 | floor), . % 16] | map("0123456789abcdef"[.:.+1]) | join("")) | join("")) edge-\($at):\($f | join(","))"' > ed25519-edge.txt

# SECRET_SEED PUBLIC_KEY SIGNATURE MESSAGE|-
zcat "$2" | awk -F: '{ print substr($1, 1, 64), $2, substr($4, 1, 128), ($3 == "" ? "-" : $3) }' > ed25519-sign.txt

# MESSAGE|- SHA256 SHA512, for random messages of each length up to 300.
for ((n = 0; n <= 300; n++)); do
  head -c "$n" /dev/urandom > message.tmp
  hex=$(od -An -v -tx1 message.tmp | tr -d ' \n')
  echo "${hex:--} $(sha256sum < message.tmp | cut -d' ' -f1) $(sha512sum < message.tmp | cut -d' ' -f1)"
done > sha2.txt
rm message.tmp
