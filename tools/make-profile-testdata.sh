#!/bin/bash
# make-profile-testdata.sh PROFILE1 QMDB BLAKE3: flattens the vectors of N42's shared standard, Profile 1.
# PROFILE1 is internal/testdata/profile1 of N42-gov5, QMDB its lib/qmdb/testdata/cross_client_v1.json, and BLAKE3 the
# testdata/vectors.json of the Go module lukechampine.com/blake3. All values are in hexadecimal; "-" is an empty one.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
rm -rf genesis; mkdir -p genesis/accepted genesis/refused
define='def hex: ltrimstr("0x") | if . == "" then "-" else . end;'

# MESSAGE|- KECCAK256, for random messages of each length up to 300.
for ((n = 0; n <= 300; n++)); do
  head -c "$n" /dev/urandom > message.tmp
  hex=$(od -An -v -tx1 message.tmp | tr -d ' \n')
  echo "${hex:--} $(openssl dgst -keccak-256 -r message.tmp | cut -d' ' -f1)"
done > keccak.txt
rm message.tmp

# LENGTH DIGEST, where the message is the bytes 0 to 250, repeated.
jq -r '.cases[] | "\(.input_len) \(.hash[:64])"' "$3" > blake3.txt

# RULE|valid NAME HASH SEAL_HASH|- RLP. The first is the genesis header; the next two follow it.
{
  jq -r "$define"' "valid genesis \(.genesis.hash | hex) - \(.genesis.rlp | hex)",
    (.headers[] | "valid \(.name | gsub(" "; "-")) \(.hash | hex) \(.sealHash | hex) \(.rlp | hex)"),
    (.refusals[] | "\(.rule) \(.name | gsub(" "; "-")) \(.hash | hex) - \(.rlp | hex)")' "$1/vectors/V1/header_profile_v1.json"
} > profile-headers.txt

# NAME ROOT, then the transactions of the block.
jq -r "$define"' .blocks[] | [.name, (.header.transactionsRoot | hex), (.transactions[] | hex)] | join(" ")' \
  "$1/vectors/V5/header_validity.json" > profile-transactions.txt

# NAME SIGNED_BYTES SIGNATURE WIRE ENVELOPE, then the same decide and new view of 100 members with their keys.
jq -r "$define"' (.messages[] | "\(.name) \(.signingPreimage | hex) \(.signature | hex) \(.wire | hex) \(.h2v4Envelope | hex)"),
  (.sizes[] | select(.n == 100) | "hundred \([.blsPublicKeys[] | hex] | join(",")) \(.decideWire | hex) \(.newViewWire | hex)")' \
  "$1/vectors/V6/consensus_messages_v6.json" > profile-messages.txt

# block ROOT, then its changes: account KEY_HASH VALUE|- ADDRESS NONCE BALANCE CODE_HASH, or slot KEY_HASH VALUE|- ADDRESS SLOT.
jq -r "$define"' "genesis \(.genesisQmdbStateRoot | hex)", (.blocks[] | "block \(.qmdbStateRoot | hex)",
    (.accountOps[] | "account \(.qmdbKeyHash | hex) \(if .op == "write" then .qmdbValue | hex else "-" end) \(.address | hex) \(.nonce // 0) \(.balance // "0x0") \(.codeHash // "-" | hex)"),
    (.storageOps[] | "slot \(.qmdbKeyHash | hex) \(if .op == "write" then .value | hex else "-" end) \(.address | hex) \(.slot | hex)"))' \
  "$1/vectors/V3/main.json" > profile-state.txt
jq -s '.[0].alloc += .[1].allocAdditions | .[0]' "$1/standard_genesis.json" "$1/vectors/V3/main.json" > genesis/state.json

jq -r '.checkpoints | "\(.insert_root) \(.update_root) \(.delete_root) \(.next_slot) \(.live_count)"' "$2" > profile-tree.txt

# NAME DIGEST of the settings, and files that must be refused.
cp "$1/vectors/V1/genesis_8s.json" genesis/unbound.json
cp "$1/am39/genesis-mxa1-am39.json" genesis/accepted/
jq -r 'to_entries[] | "\(.key) \(.value.configDigest | ltrimstr("0x"))"' "$1/am39/expected_digests.json" > genesis/digests.txt
cp "$1/am39/"genesis-mx{a1,d1,d2}.json genesis/
sed -i -nE '/mx(a1|d1|d2)\.json/p' genesis/digests.txt
for file in "$1/refused/"*.json; do [ "${file##*/}" = expected_errors.json ] || cp "$file" "genesis/refused/plain-${file##*/}"; done
for file in "$1/am39/refused/"*.json; do [ "${file##*/}" = expected_errors.json ] || cp "$file" "genesis/refused/bound-${file##*/}"; done
