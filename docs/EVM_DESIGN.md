# Execution for Profile 1, and an EVM in Rattle

A design, accepted by the coordinator on 2026-12-22. It is step 3 of [PROFILE1.md](PROFILE1.md).

## What blocks use

- The recorded blocks that we could read on this machine are few: 17 files, from the rounds `gate4`, `cp1`, `mx7702b`
  and others. Those with readable transactions have only plain transfers of type 2, up to 952 in a block. This is a
  sample and not a survey: the project's notes also tell of rounds with contract calls, EIP-7702 and requests.
- Every block touches four contracts, whose code is in the genesis file: EIP-4788 (97 bytes), EIP-2935 (83), EIP-7002
  (504) and EIP-7251 (414).
- Every block pays the maker and the faucet.

## Two stages

**A. A follower without an EVM.** It checks headers, certificates, transfers of types 0, 1 and 2, receipts, rewards and
state roots. The effects of the four contracts are written natively. For EIP-4788 the standard allows this, and EIP-2935
only stores one hash. The other two do nothing to the state while their queues are empty. The follower reads their slots
in each block to see that, and stops if a queue isn't empty.

A block that does anything else, such as calling an account with code, a precompile, creation, or type 4, makes the
follower stop with "not supported". It never guesses and never skips. This stage needs secp256k1 recovery, transaction
decoding, gas for transfers, the transfer logs of EIP-7708, blooms and receipts. It can check most recorded blocks early,
and it tests everything around an EVM before there is one.

`execute` is the rule for importing a block. Before a member votes for a block in the first round, the standard asks for
a second check (AM19), which is `include::check`: whether all transactions can be included, judged by the state before the
block. Among other things it refuses legacy transactions without a chain, declared gas above the block's limit in
sum, and senders that spend what they get in the same block.

The order of the rewards comes from a vector, as it may decide the root. If a result differs, the follower stops, and saves
the block, both roots and its write set.

**B. The EVM.** It replaces the native effects and the refusal. The results of stage A stay as a test: both must agree on
every block that A can do.

## One fork only

*Since 2026-12-29 the genesis file may give Amsterdam a later time than 0, and before it blocks follow Osaka. The rules of both are
those of Ethereum's blocks in `crates/evm/src/rules.rt`.*

Profile 1 has all forks up to Amsterdam from block 0, so the EVM has no switch between forks, no old gas tables, no block
access lists (EIP-7928), no builder requests (EIP-8282) and no blob transactions. The hard parts of Amsterdam are:

- **Two kinds of gas (EIP-8037).** New state is paid from a reservoir first and then from regular gas. A block's gas is
  the larger of the two sums. A transaction has at most 2^24 regular gas.
- New prices for access (8038), for a transaction (2780) and for call data (7976, 7981). Larger code (7954). Logs of
  transfers (7708). `SELFDESTRUCT` without burning (8246). `SLOTNUM` (7843), and `DUPN`, `SWAPN` and `EXCHANGE` (8024).

## Structure

| Crate | Contents |
|---|---|
| `secp` | secp256k1 recovery and P-256 verification, on numbers of four limbs, in Montgomery's form where the prime isn't near to 2^256 |
| `evm` | The interpreter, gas, journal and precompiles. Knows no blocks |
| `execute` | Transactions, their checks, receipts, system calls, rewards, and the write set for the state tree |

- **Interpreter.** A loop with one `match` over the opcode. Calls push a frame onto a vector, so that a depth of 1024
  needs no deep native stack. A frame has its own stack of at most 1024 words of 256 bits. All frames share one memory
  buffer. Each code's jump targets are found once and kept by its hash.
- **State.** Three layers: the block's start, the transaction's start (`SSTORE` needs that value) and now. A journal of
  single changes undoes a failed call. After the block the first and last layers give the write set by the standard's
  rules A9 and D5.
- **Hostile code.** A panic stops the node, so code from a transaction must never cause one. Every read of stack, memory,
  code and call data goes through checked functions, and sizes are compared as 256-bit numbers before they become an
  index. Gas is paid before memory grows. With 2^24 gas one frame can reach about 2.9 MB.
- **No `unsafe`,** as in the rest of ra.

| Precompile | State |
|---|---|
| SHA-256, identity, BLS12-381 (7 of them) | `crypto` and `bls` have the parts. Left: gas, encodings, multiples of many points, and the maps from field to curve |
| ecrecover, P-256 | `secp`, new |
| RIPEMD-160, BLAKE2f | Small, new |
| ModExp | New: numbers of up to 1024 bytes |
| BN254 | New: another tower and pairing, with the structure of `bls` |
| Point evaluation (KZG) | One pairing of BLS12-381 and a constant of Ethereum's ceremony |

## Sources

The EIPs, Ethereum's `execution-specs` (public domain), and revm 43 (MIT) where the text is unclear. gov5 is under the
GPL, so only its published vectors are used, no code. The standard's V-files decide where sources differ.

## How it is checked

1. **The standard's vectors.** V2, V3, V4, V5, V10, V10b, V11, `FUSED_OPS`, `P1_7702_OOG` and `P1_NO_0302`.
2. **Ethereum's tests for Amsterdam.** 4133 cases are on this machine (`bal-v7.1.1`), with the full state after each.
   They cover the precompiles, EIP-7702, static calls and some blob rules. **They don't cover the ordinary opcodes, and
   the other set here (v5.4.0) ends at Osaka, whose gas differs.** The complete set for Amsterdam would close this gap.
3. **Comparison with revm 43** at Amsterdam on random programs and random transactions: status, both kinds of gas, logs
   and state. Its source is in this machine's cargo cache. The comparing program would be in Rust and stay outside of the
   repository, as the one for BLS did.
4. **Recorded blocks** of the rehearsals, from genesis on, with the root after each.
5. **Mutants**, as for consensus: a wrong price, a missed refund, a journal that forgets one change. Each must be caught.
6. **Bad inputs**: random bytes as code, changed bits in transactions. Nothing may panic, and time must follow gas.

Speed is measured from the first version on. The need is modest: rounds use 150 transactions per second, and a slot is
8 s. The largest block is another matter: 480 million gas has to fit into the slot, and that decides about optimizing
the interpreter and the pairing.

A block full of one operation has to run at 60 million gas per second to end within the slot. On one core, with an
optimized build, all precompiles do. These were the slowest, in the worst case of each (million gas per second, measured
2026-12-22, the best of three runs on one core, before and after the work on the curves):

| Operation | Before | Now | Full block now |
|---|---|---|---|
| Multiples on BLS12-381's second group (0x0e), one point | 43 | 143 | 3.4 s |
| The same, 32 to 600 points | 42 to 58 | 138 to 154 | 3.5 s |
| Multiples on the first group (0x0c), one to 1,000 points | 59 to 80 | 113 to 132 | 4.2 s |
| A multiple on BN254 (0x07) | 58 | 204 | 2.4 s |
| Pairings on BN254 (0x08), 1 to 20 pairs | 63 | 83 to 89 | 5.8 s |
| Pairings on BLS12-381 (0x0f), 1 to 20 pairs | 71 | 100 to 111 | 4.8 s |
| A KZG proof (0x0a) | 34 | 65 | 7.4 s |
| BLAKE2 (0x09), a million rounds | 64 | 84 | 5.7 s |
| Hashing to the first group (0x10) | 68 | 92 | 5.2 s |

Recovering a key (0x01) runs at 81. A block's own signatures are checked before it runs, by 8 threads.

KZG proofs and long inputs of Keccak-256 are the slowest now. A KZG proof reads and checks two points of the first group
and pairs two pairs, with lines that are computed once. BLAKE2 with a few rounds pays mostly for the call, which costs
the caller more gas than the rounds. Nobody sends such blocks today, but somebody could.

## Order

1. `secp`, transactions and receipts: V4, V5, V10.
2. Stage A on recorded blocks: V2, and the parts of V3 without contracts.
3. The interpreter without precompiles: the rest of V3, V10b, `FUSED_OPS`, comparison with revm.
4. The precompiles: V11 and Ethereum's tests.
5. All recorded blocks, stage A against B. An independent review after 2 and after 5.

## Open questions

1. **Blocks to follow.** Stage A needs an unbroken run from genesis with bodies, one with plain load and one with
   contracts, as RLP or JSON. The coordinator has asked n42-rs for them. The databases of the clients are no good for ra.
2. **Ethereum's complete tests for Amsterdam** would have to be downloaded, which the user has to allow.
3. **Accounts whose storage alone changed.** V3's notes leave open whether their account entry is written again, which
   changes the root. ra will do what gov5's vectors show, and the case gets written down for the standard.
