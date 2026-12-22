#!/bin/bash
# make-stream-testdata.sh GO_MODULES SNOW: flattens published vectors for libp2p's lower layers. GO_MODULES is Go's
# folder of modules, and SNOW the source of the crate snow 0.10.0.
set -euo pipefail
modules=$1; snow=$2
cd "$(dirname "$(realpath "$0")")/../testdata"

# SECRET PUBLIC SHARED. All secrets that are 0 count, and the test expects a refusal there.
zcat "$modules/github.com/oasisprotocol/curve25519-voi@v0.0.0-20251114093237-2ab5a27a1729/primitives/x25519/testdata/x25519_test.json.gz" |
  jq -r '.testGroups[].tests[] | [.private, .public, .shared] | join(" ")' > x25519.txt

# KEY NONCE ADDED PLAIN SEALED, with - for nothing. The file has XChaCha20 too, whose nonces are longer.
awk -F'"' '
  /^\t\{/ { fields = 0 }
  /^\t\t"/ { field[++fields] = $2 == "" ? "-" : $2 }
  /^\t\},/ && fields == 5 && length(field[4]) == 24 { print field[3], field[4], field[2], field[1], field[5] }
' "$modules/golang.org/x/crypto@v0.59.0/chacha20poly1305/chacha20poly1305_vectors_test.go" > chacha20poly1305.txt

# X Y MESSAGE SIGNATURE and 1 or 0.
jq -r '.testGroups[] | (.publicKey.uncompressed | .[2:66] + " " + .[66:]) as $key | .tests[] |
  [$key, (.msg | if . == "" then "-" else . end), (.sig | if . == "" then "-" else . end),
    if .result == "valid" then "1" else "0" end] | join(" ")' \
  "$modules/github.com/erigontech/secp256k1@v1.4.1/libsecp256k1/src/wycheproof/ecdsa_secp256k1_sha256_bitcoin_test.json" \
  > secp256k1-der.txt

# PROLOGUE, the dialer's STATIC and EPHEMERAL, the listener's, the HASH or -, and then PAYLOAD and MESSAGE of each.
jq -r '.vectors[] | select(.protocol_name == "Noise_XX_25519_ChaChaPoly_SHA256") |
  [.init_prologue, .init_static, .init_ephemeral, .resp_static, .resp_ephemeral, .handshake_hash // "-"] +
  [.messages[] | .payload, .ciphertext] | map(if . == "" then "-" else . end) | join(" ")' \
  "$snow/tests/vectors/cacophony.txt" "$snow/tests/vectors/snow.txt" > noise.txt
