# Joining the network of gov5, n42-rs and n42-26

The user's decision of 2026-12-22: ra's chain has to be the same as gov5's custom chain, with its genesis block and
headers, and ra will join a network with the other clients, so its messages have to be the same too. Where ra finds a
better format it may propose it, for all clients to adopt.

gov5's custom chain is defined by a standard that the clients share: `docs/MIXED_PRODUCTION_STANDARD.md` in n42-rs
("profile 1", read at 1025d576e, with amendments up to AM50). gov5 publishes test vectors for it, and its bytes are the
reference. ra is written from the standard and the vectors, and takes no code from gov5, whose license is the GPL.

## What changes

| | ra's own chain (M5) | Profile 1 |
|---|---|---|
| Genesis | A file of ra's | Ethereum's genesis JSON with a `hotstuff` section. Block 0 carries a digest of all settings |
| Header | 4 fields, SHA-256 | RLP of 24 fields (Ethereum's 23, and the root of the phones' registry), Keccak-256 |
| Results of a block | In the block itself | In the next block: state, receipts, gas used, requests |
| State | Merkle tree over accounts | QMDB: a forest of twigs, BLAKE3, in the order of writing |
| Accounts | Ed25519, 64 bits | Ethereum's: secp256k1, 256 bits, with code and storage |
| Transactions | Transfers | Ethereum's types 0, 1, 2 and 4, on the EVM of Amsterdam |
| Fees | None | EIP-1559, with a base fee that moves by up to 1/8 |
| New coins | None | `devBlockReward` for the maker, and as much for a faucet. The genesis file sets it |
| Time | None | A grid from genesis on: 8 s in the standard's test genesis |
| Certificates | A list of Ed25519 signatures | One aggregated BLS12-381 signature and a bitmap |
| Leader | Another in each view | `leaderTenure` views each, and the next one after a timeout |
| Members | Fixed | Fixed as well. Changes wait for Profile 2 |
| Network | TCP with ra's own frames | libp2p: Noise, yamux, GossipSub, and requests in SSZ and Snappy |
| Phones | None | Each member serves the phones that check blocks |

ra's own chain was removed on 2026-12-23, once seven members ran on Profile 1. Its cryptography and its log on the disk are still in use.

## Steps

Each ends with the vectors named, the mutants or attacks that belong to it, and an independent review.

1. **Formats.** Keccak-256, BLAKE3, RLP, 256-bit integers, the genesis file, headers, the state tree. Vectors V1, V3
   (roots), V8, AM39. *Written in `crates/profile` and reviewed.*
2. **BLS12-381.** Fields, both groups, pairing, hashing to the curve, aggregation, subgroup checks. Then seals,
   certificates and all signed messages. V1 (the 8 refusals that need signatures), V6.
   *Written in `crates/bls` and in `certificate.rt` and `message.rt` of `crates/profile`, and reviewed with step 1. Everything
   equals gov5 in V1 and V6, all refused headers of V1 are refused except the two that need the clock or the body, and
   640 random cases have the verdicts of blst. Signatures verify at about 460 per second on one core. The verdicts of V6
   that depend on what a member did before belong to step 5.*
3. **Execution.** secp256k1, transactions, the EVM with its precompiles, receipts, rewards, the committee's evidence.
   V2, V3 (from transactions), V4, V5, V10, V11, and the published Ethereum tests. This is the largest step; its design
   is in [EVM_DESIGN.md](EVM_DESIGN.md). *`crates/secp`,
   `crates/evm` and `crates/execute` run all of it but blobs. Recorded chains of the other clients give the same results,
   and so do the published Ethereum tests, but for those with blobs. `crates/evidence` makes the committee's evidence, as in
   V2 and in 45 recorded headers, and `crates/verify` checks each header with it.*
4. **Network.** libp2p and its parts, GossipSub with the standard's parameters, SSZ, Snappy, range sync. V9, and a
   session with a running gov5 on this machine. *`crates/wire` has Snappy, the topics, and the names of messages.
   `crates/stream` has all below GossipSub: multistream-select, Noise, yamux and identify. It has talked to rust-libp2p
   0.57.1 and go-libp2p 0.50.0, both ways. `crates/gossip` has GossipSub 1.2, which has passed messages between
   go-libp2p-pubsub 0.19.0 and libp2p-gossipsub 0.50.1. `crates/peers` keeps the connections, and has the requests for
   the status and for blocks. `n42` uses all of this. No session with another N42 client yet.*
5. **Consensus rules of the profile.** Tenure, timers, view synchronisation, restarts. V7, AM33 to AM50, and the
   simulator with the new rules. *The numbers are in `views.rt` of `crates/profile`: leaders, the view after a timeout,
   timers, which votes are still allowed, and the view to restart in, with the vectors V7, AM33, AM36, AM46a and AM48.
   The engine is `crates/member`, by the design in [ENGINE_DESIGN.md](ENGINE_DESIGN.md), which says what it lacks.*
6. **Phones.** The registry and the service for them, which each member must run. *`crates/phones` has the registry, the
   receipts, the certificates and the packets that phones check, with gov5's own requests and answers. Registrations
   have their own room in `crates/gossip`, and no node subscribes to them yet. Still missing: the listener. and somebody who
   makes the packets. ra can't, as they list the reads of gov5's state in its order. gov5's `mobileverify-packetd` can work beside a
   member, which takes packets from this computer only. But at 48b9ab057 it refuses each block of this profile, as the header has the
   parent's receipts root, and so does gov5's own leader. n42-rs's `docs/spec/LIGHT_CLIENT_PROOF_V1.md` says in section 5 how a phone
   is to check such a block, by the next header. ra doesn't subscribe to the topic for packets, where long ones would hold up votes. Until then a leader repeats its parent's registry root, as AM21 allows.*
7. **A mixed round** on a new test genesis with throwaway keys: first ra follows, then it votes, then it leads.

ra must not vote in a network with others before step 7, and no real key may ever be given to it: Rattle is a research
preview, and `--unproved` builds carry no guarantee.

## What `crates/profile` refuses beyond the standard

Messages without their last field: the older clients leave out an empty timeout certificate, and n42-rs still reads such
messages. The published ones all have the field.

Messages with a change of members (`changesHash`) other than zero, which this profile doesn't have. The others decode
such messages. ra also refuses certificates in a message that name another view or block than the message itself.

A genesis file with escapes or bytes outside ASCII in a string, with an unknown field in `alloc` or at the top level,
with a nonce, difficulty, `mixHash` or `coinbase` other than 0, or with settings written as text where the published
files have numbers. Validators with the address 0, which gov5 refuses too, or with a key that isn't one, as in n42-rs.
Refusing is safe: such a member doesn't start, and never starts on another chain.

ra is more lenient in one place: it reads a storage slot or value with an odd number of digits, such as `"0x1"`, which
gov5 and n42-rs refuse. AM39 has such a slot as an example, so the clients should settle this.

## A risk in the standard

Joined signatures are only sound if each member has proved that it holds its key. Otherwise a member can choose its key
as its own minus all the others, and then its signature alone passes for one of everybody; blst accepts that too, and
`crates/bls` has such cases in its tests. The standard has only a draft for proofs of possession in the genesis file. ra
can check them, but until the draft is adopted, whoever writes a genesis file must have checked the keys.

## Changes to propose

Candidates only. Each would change every genesis hash, so they fit Profile 2, or the next time that all chains restart.
Until the others agree, ra does what the standard says.

1. **`ommersHash`.** The standard wants zero. Ethereum has the hash of the empty list there, and AM24 rules that N42
   takes Ethereum's value wherever there is one. A tool of Ethereum that checks the field refuses ours.
2. **Empty roots.** B6 and B7 give `keccak("")` for a block with no rewards or receipts, but genesis and block 1 carry
   the root of an empty tree for the same thing. One value would do.
3. **`receiptsRoot` as a tree.** It is a hash over all receipts in a row, so to prove one receipt to a phone or another
   chain one must send all of them. Ethereum's tree, or a binary one, needs a few hundred bytes.

Better messages and sync come after step 4, with measurements.
