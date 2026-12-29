# Test vectors

`tools/make-testdata.sh` writes the files of Ed25519 and SHA-2, and `tools/make-profile-testdata.sh`
and `tools/make-bls-testdata.sh` the others, except those that name another source below.

| File | From | Terms |
|---|---|---|
| `ed25519-sign.txt` | `crypto/ed25519/testdata/sign.input.gz` of Go 1.26 (128 signatures; the original is by the authors of Ed25519) | Go's BSD-3-Clause license, as in `LICENSE-CURVE25519-VOI`, which names the Go Authors too |
| `ed25519-wycheproof.txt` | `eddsa_test.json.gz` of curve25519-voi 2ab5a27a1729, which is Project Wycheproof 0.8rc16 | Wycheproof's Apache-2.0 license, whose text is in `../LICENSE-APACHE` |
| `ed25519-edge.txt` | `ed25519vectors.json.gz` of the same, from C2SP's ed25519vectors. The verdicts are ours, from its flags and our rule | `LICENSE-CURVE25519-VOI` (BSD-3-Clause) |
| `sha2.txt` | GNU coreutils' digests of random messages | None |
| `keccak.txt` | OpenSSL's Keccak-256 digests of random messages | None |
| `shake256.txt` | NIST's byte-oriented vectors for SHAKE256 (`shakebytetestvectors.zip` of its Cryptographic Algorithm Validation Program): all short messages, two long ones, and the longest outputs with those about one block | None, as a work of the US government |
| `falcon.txt` | Keys, messages and signatures of Falcon-512 in the padded form, with the verdict. PQClean's `falcon-padded-512` at 0586a824 made the first 20. The others were changed, or have a key that was computed for the signature, by a program that isn't here. The rules are those of the specification v1.2 at falcon-sign.info, and PQClean says the same of each but `without-padding`, which it takes: here a signature has 666 bytes. Test keys only | Our own |
| `falcon-limit.json` | Coefficients of 2,047, 2,048 and 2,100 of both signs, in signatures that are short enough, from the same program. The specification has no limit in this form, and PQClean refuses those above 2,047, which is the rule here. Hex without a prefix | Our own |
| `falcon/{wallet,go}.json` | One transaction of type 5 each, signed by N42's wallet with PQClean and by N42-gov5's branch in Go, from `crates/n42/tx-types/tests/testdata` of N42-rs at 2d7e88b63 | MIT or Apache-2.0, as N42-rs |
| `genesis/pq-digests.json` | The digests of settings with `pqTxBlock`, which N42's clients share | Of the same project: only numbers |
| `falcon/transfers.txt` | The sender, and then 25 transactions of type 5 for chain 1144 with the nonces from 0 on, each one wei to `0x2222…22`. Signed by PQClean's `falcon-padded-512` at 0586a824 with a key that was made for them | Our own |
| `falcon/gaps.json` | Blocks with one transaction of type 5 each, for all clients: two that are good, and six with one thing wrong. Signed by the same program with a key from a fixed seed. `about` in it says what a block stands on | Our own |
| `blake3.txt` | `testdata/vectors.json` of the Go module lukechampine.com/blake3: the lengths and the first 32 bytes of each digest | MIT |
| `bls-hash.txt` | RFC 9380's vectors for BLS12381G2_XMD:SHA-256_SSWU_RO_, from the bindings of blst 0.3.17 | blst's Apache-2.0 license, whose text is in `../LICENSE-APACHE` |
| `bls-points.txt` | Vectors for EIP-2537 from Ethereum's execution tests, as N42-gov5 has them | MIT, by the authors of execution-spec-tests |
| `bls-signatures.txt` | The vectors V1 and V6 of N42's shared standard | As the next line |
| `bls-random.txt` | Random keys, signatures and joined signatures, with what blst 0.3.17 says of them. A small Rust program made it, which isn't here | None |
| `p256.txt` | `assets/eip-7951/test-vectors.json` of Ethereum's EIPs, which are from Project Wycheproof, by `tools/make-secp-testdata.sh` | CC0 for the EIPs, and Wycheproof's Apache-2.0 license |
| `secp256k1.txt` | Random, changed and extreme signatures, with the keys that libsecp256k1 (the crate secp256k1 0.33.1) recovers. A small Rust program made it, which isn't here | None |
| `evm-random.txt` | 300 random transactions and what revm 43.0.3 (MIT) did with each. Its lines are described above `check` in `crates/evm/src/tests.rt`. A longer file of the same kind can be named in `EVM_CASES` | Our own |
| `secp256k1-carry.txt` | Signatures that need a rare carry when numbers are split, with the addresses that libsecp256k1 finds. From the same review as the next line | Our own |
| `kzg-cells.txt` | The proofs of `compute_cells_and_kzg_proofs_case_valid_6` of ethereum/c-kzg-4844: of a blob whose number 3211 is 1 and whose others are 0 | Apache-2.0 |
| `kzg-forged.txt` | Made by us with go-eth-kzg v1.5.0 and gnark-crypto: proofs of cells that would hold if the random number left out its powers, the proofs, the commitment or the blob. The first three have the parts that differ from `kzg-cells.txt`, and the last the numbers of a blob, one for each 64. The program in Go isn't here | Our own |
| `kzg.txt` | Proofs for polynomials of a low degree with the points of Ethereum's KZG ceremony, half of them wrong, from the independent review of the curves. Its program in Python isn't here | Our own |
| `execute-revm.txt` | Transactions that the independent review of the EVM chose, with what revm 43 made of them. The review's program isn't here | Our own |
| `execute-random.txt` | Random blocks that only move ether, with what N42-gov5 at 1259da274 made of them. A test program that isn't here made it | Our own |
| `execute-*.txt`, `genesis/{logs,edges,jumps,plain,requests,amsterdam}.json` | The vectors V2, V3, V4, V5, V10, V10b, V12, FUSED_OPS and P1_NO_0302 of N42's shared standard, by `tools/make-execute-testdata.sh` | As the next line |
| `fork-chains/` | Two signed chains of N42-gov5 at 7953657f, with blocks before and after Amsterdam, and their genesis files. Of `s`, where Osaka comes later too, only the first block. The lines are explained in `crates/verify/src/tests.rt` | As the next line |
| `includability.json` | `p1_includability_vectors.json` of n42-rs, schema 5: what a member votes for and what it imports. One block has 22,858 signatures, which are only checked with `SIGN_ALL=1 TEST_SECONDS=600 ./build.sh test execute`. By `tools/make-include-testdata.sh` | MIT or Apache-2.0 |
| `recorded/` | Blocks of throwaway chains of n42-rs from its RPC interface, by `tools/make-recorded-blocks.sh`, and their genesis files. `transactions.txt` has made-up transactions, from a few lines of Python | MIT or Apache-2.0 |
| `x25519.txt` | `x25519_test.json.gz` of curve25519-voi 2ab5a27a1729, which is from Project Wycheproof, by `tools/make-stream-testdata.sh` | Wycheproof's Apache-2.0 license |
| `chacha20poly1305.txt` | The vectors of golang.org/x/crypto 0.59.0 with nonces of 12 bytes, by the same tool | Go's BSD-3-Clause license, as above |
| `secp256k1-der.txt` | `ecdsa_secp256k1_sha256_bitcoin_test.json` of Project Wycheproof, as libsecp256k1 has it, by the same tool. It refuses an s above half the order | Wycheproof's Apache-2.0 license |
| `secp256k1-ecdh.txt` | `testvectors_v1/ecdh_secp256k1_test.json` of Project Wycheproof cb2308fa39a7, by `tools/make-secp-testdata.sh`. 495 of its 752 cases: the others test how a key in DER is read, which nothing here does | Wycheproof's Apache-2.0 license |
| `eth-blocks.txt` | Made up headers and bodies, and questions for them, as go-ethereum v1.17.12 writes them | None: only output |
| `eth-first-messages.txt` | Status, ranges and questions between go-ethereum v1.17.12 and `eth_wire`, as its head says | None: only output |
| `eth-fork-ids.txt` | Fork ids of three chains, and which others a node takes, from go-ethereum v1.17.12 | None: only output |
| `rlpx-eip8.txt` | The vectors of the RLPx handshake in EIP-8 | CC0 |
| `rlpx-frames.txt` | What go-ethereum v1.17.12 and `eth_wire` sent each other, as its head says | None: only output |
| `rlpx-messages.txt` | The first and last messages between go-ethereum v1.17.12 and `eth_wire`, as its head says | None: only output |
| `secp256k1-sign.txt` | Keys and signatures of the crates libp2p-identity 0.3.1 and k256 0.14.0, whose nonces are RFC 6979's. A small Rust program made it, which isn't here | None |
| `noise.txt` | The vectors of Noise_XX_25519_ChaChaPoly_SHA256 in `cacophony.txt` and `snow.txt` of the crate snow 0.10.0, by the same tool | snow's license, MIT or Apache-2.0 |
| `peers.txt` | Random keys and the peer ids that the crate libp2p-identity 0.3.1 gives them. The same program made it as `secp256k1-sign.txt` | None |
| `shared-messages.txt` | `cross_client_h2_v1.json` of `h2-wire` in n42-rs at 4f9115079, which n42-26 and N42-gov5 have too: each message as it is on the topic for consensus, and a vote as published | MIT or Apache-2.0 |
| `gossip.txt` | The vector V9 of N42's shared standard, by `tools/make-wire-testdata.sh` | As `profile-*.txt` |
| `status.txt` | Five requests and answers of `/rpc/status/1/ssz_snappy`, from `gov5_status_v1.json` of `h2-net` in n42-rs at 0f3cb36e7, which N42-gov5 made | MIT or Apache-2.0 |
| `snappy/` | A part of Newton's Opticks, and what the C++ version of Snappy made of it, from golang/snappy v1.0.0, by the same tool. `plain.sz` has the frames that this module's `NewBufferedWriter` makes of the text | The text is in the public domain, and the module under a BSD license |
| `profile-views.txt` | The vectors V7, AM33, AM36, AM46 and AM48 of N42's shared standard, from n42-rs at 1025d576e, by `tools/make-views-testdata.sh` | MIT or Apache-2.0. V7 and AM33 come from N42-gov5, as in the next line |
| `evidence.txt` | The evidence of the vector V2 of N42's shared standard, and a small pool of gov5's own tests, from n42-rs at 1025d576e, by `tools/make-evidence-testdata.sh` | MIT or Apache-2.0. Both come from N42-gov5, as in the last line |
| `empty-accounts/` | Two chains of 27 blocks with random transactions, and their genesis files, as go-ethereum v1.17.12 makes them. A small Go program that isn't here chose the transactions | None: only output |
| `all-forks/` | `chain.rlp` and `genesis.json` in `tests` of ethereum/execution-apis at 074c220: 60 blocks through all of Ethereum's forks. `questions.txt` has 24 of its files, without their comments. `prestate.txt`: what `prestateTracer` of go-ethereum v1.17.12 says of the transactions of blocks 45 and 56, only output | CC0-1.0 |
| `lost-records-view-1.json` | Two more, in the first view of a chain | Our own |
| `folders-20261223.txt` | The folders of a member as the version of that day wrote them, with a made-up record. A later version has to read them too, so nobody ever makes this file anew | Our own |
| `lost-records.json` | Ten cases in which members lose their records, for N42's shared standard. ra's own, by hand | Our own |
| `withheld-certificate.json` | Members that keep a certificate back whose block they lost, and when they help others on. By hand | Our own |
| `profile-reports.txt` | The vectors V14-1 of N42's shared standard, from n42-rs at 3f1716d97, by `tools/make-reports-testdata.sh` | MIT or Apache-2.0 |
| `delivery.txt` | The vector V13 of N42's shared standard (AM42), from `crates/n42/h2-consensus/testdata/profile1/AM42/consensus_msg.json` (sha256 `c1cdf7757fa86be02b6127f4ac03049d1f2352b6832b6e65e0cc5708d8565d6b`) of n42-rs at 107491b82, by `tools/make-delivery-testdata.sh` | MIT or Apache-2.0 |
| `view-certificates.txt` | The vectors of VIEW_CERT_V1, from `crates/n42/h2-wire/testdata/view_cert_vectors.json` (sha256 `b66f3ee95130f6770765b68a7117d1549b298a40970e43158dffd444fed8a24e`) of n42-rs at 7a37871c6, by `tools/make-view-certificates-testdata.sh` | MIT or Apache-2.0 |
| `profile-*.txt`, `genesis/` | The vectors V1, V3, V6, V8 and AM39 of N42's shared standard, and `lib/qmdb/testdata/cross_client_v1.json`, from N42-gov5 at 1259da274 | Of the same project, whose repository is under GPL-3.0. These are data, and no code of it is here |

The expected verdict of an edge case is refusal if it has the flag `LowOrderA`, `LowOrderResidue`, `NonCanonicalA`
or `NonCanonicalR`. A small-order R alone is allowed.
