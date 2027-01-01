# n42-ra

An N42 blockchain node, written from scratch in [Rattle](https://github.com/anthropics/rattle), a language like Rust
whose programs can be proved correct down to the machine code.

> [!WARNING]
> This is research. It isn't audited, hardly anything in it is proved yet, and the language is a research preview itself.
> It is not for real networks, and not for a member with a real key. Never use it with real value. See
> [the known limits](docs/KNOWN_LIMITS.md).

It uses no library but Rattle's own: cryptography, storage, consensus and networking are all in this repository.

## Where it stands

- **Seven members make a chain.** They agree on blocks with HotStuff-2 by the rules of Profile 1, run them on an EVM, survive
  kills and restarts, and catch up when they fall behind.
- **It makes blocks together with the other N42 clients.** gov5 (Go), n42-rs and n42-26 (Rust) share a standard, Profile 1. In
  test chains with seven members of all four kinds, ra proposes and votes, and all get the same blocks and states. The longest
  such run had 7,049 blocks and 101,133 transactions. All members were on one machine, with throwaway keys. A node
  that doesn't vote has followed a chain of seven ra members from a second one, over a local network.
- **It is a normal node that answers questions.** With `--http` it has a part of Ethereum's JSON-RPC, also over WebSocket, with the state after each of the last 256
  final blocks, and `n42_getProof` with proofs of the binary state tree, the same bytes as those of gov5 and n42-rs. A node without a
  member's key follows the chain and answers too.
- **Transactions can have a post-quantum signature.** Where the genesis file allows it, those of type 5 carry one of Falcon-512. The members' own votes don't.
- **A new node can take the state from its peers.** `--give-state` and `--take-state` are off by default. A member may start from
  it as after `--import`: with `--floor`, and silent until the others have a commit above that.
- **An experiment on branches of their own measures how fast it can get.** `speed_node` took 1,030,117 transfers a second, the median of three times 120 seconds. That isn't the speed of `n42`:
  seven voters share one node that executes, on one machine. [THREE_PARTS.md](docs/THREE_PARTS.md) (in Chinese) has the conditions.
- **`n42` is only for throwaway chains.** [PROFILE1.md](docs/PROFILE1.md) has the steps to more, and [NODE_DESIGN.md](docs/NODE_DESIGN.md) the design
  of the node.

## Building

You need x86-64 Linux and a Rattle compiler built from source, in `../rattle/rattle` or where `RATTLE_SOURCE` says.
Bazel isn't needed.

```sh
./build.sh release  # the programs, optimized, in build/release
./build.sh test     # all tests, or those of the crates named after it
./ci.sh             # everything: builds, tests, and short runs of the checks below
```

## Trying it

This makes a chain of 7 members with new test keys, and runs it on this machine for a minute. It kills members at random
and starts them again, and in the end `follow` runs all blocks again and compares the results:

```sh
MEMBERS=7 KEEP=1 ./fleet.sh 60
```

With `KEEP=1` the folder stays, with the genesis file, the keys and a log for each member. `fleet.sh` shows how `n42` is
started by hand.

With `--http PORT`, `n42` shows how it is at `/metrics`. Raise an alarm if `n42_report_time_seconds` is more than 60 seconds old, if `n42_final_block` doesn't
move, if `n42_disk_free_bytes` is under 10 GiB (the node ends at 5), if `n42_signs_nothing` is 1: then this
member lost its record of votes, heard its own key sign elsewhere, or has stopped for good, as its log says, or if `n42_equivocations_total` grows: then a member signed two things in one view.

## What is here

| Crate | Contents |
|---|---|
| `prim` | The canonical encoding |
| `crypto` | Hashes, ciphers, key exchange and signatures, but for those on the curves of the next two |
| `bls` | BLS signatures on BLS12-381 |
| `secp` | ECDSA for the EVM: keys recovered on secp256k1, signatures verified on P-256 |
| `profile` | The genesis file, headers, consensus messages and state tree of Profile 1 |
| `evidence` | The hash of the simulated committee's evidence, which each header of Profile 1 has for its parent |
| `bn254` | Sums, multiples and pairings on BN254, for the EVM |
| `evm` | Ethereum's virtual machine with the rules of all of Ethereum's forks; the own chain has Amsterdam's, and Osaka's before the time that its genesis file gives |
| `execute` | Transactions, receipts, requests, and whole blocks of Profile 1 |
| `verify` | Reads, checks and runs the blocks of a Profile 1 chain in a row, and keeps them on the disk |
| `pool` | Transactions of Profile 1 that wait for a block, without input or output |
| `follow` | A program that runs the blocks of a Profile 1 chain, recorded ones or those of a member's archive, and compares every result |
| `store` | The log with its snapshots |
| `member` | The consensus engine for Profile 1, also as a state machine |
| `keep` | What a member of Profile 1 has on its disk: its record, the blocks that aren't final, and the rules of a start |
| `inspect` | A program for the operator: whether this member's word counts that a block is lost |
| `host` | Turns the actions of `member` into work, and answers into events |
| `n42` | A member of a throwaway chain of Profile 1 |
| `wire` | Snappy, and the topics and names of messages on the network of Profile 1 |
| `stream` | Connections as libp2p has them: Noise, yamux and identify over TCP |
| `gossip` | GossipSub as the network of Profile 1 has it, as a state machine without input or output |
| `peers` | A node among many peers: connections, gossip, and requests for blocks |
| `rpc` | JSON-RPC over HTTP and WebSocket, for the own chain |
| `ask` | Asks other members for reports of their views and for ways out of a view, and answers them, as state machines |
| `eth_block` | Ethereum's blocks, the rules of its header, and running them, the beginning of another program ([docs/THREE_PARTS.md](docs/THREE_PARTS.md)); the crates of the own chain don't use it |
| `eth_wire` | RLPx for the network of Ethereum's execution clients, without input or output: the handshake, the frames, AES for them, the messages that begin and end a connection, and those of `eth` that `eth_el` uses. The time of AES depends on the key, so it isn't hardened for a public network |
| `eth_el` | An execution client for test chains with all of Ethereum's rules, around `eth_block`: the Engine API and a part of `eth_*`, all in memory. With a port for it, it exchanges blocks with other clients by `eth_wire`. Block access lists are in memory and go at the end, so it isn't one of the nodes that store them for the 14,299 epochs of EIP-7928 |
| `eth_cl_state` | The rules of Ethereum's beacon chain in Fulu and Gloas, in memory: types, states, blocks, the head, and which messages are passed on. The client around them is `eth_cl` ([docs/THREE_PARTS.md](docs/THREE_PARTS.md)) |
| `eth_cl` | A consensus client for test chains around `eth_cl_state`: it follows a chain of Fulu and Gloas in memory, starts again from the last final state, asks an execution client about the payloads, and passes messages and blocks on in a local network |
| `stranger` | A program without a member's key that attacks a test chain, for `flood.sh` |
| `trial`, `storm`, `bench` | The simulator of the engine, the crash test of the store, and the check of the optimized cryptography |

## How it is checked

| Script | What it does |
|---|---|
| `storm.sh` | Crashes the store again and again, and checks that it keeps its promises |
| `trial.sh` | Runs committees in simulated time with bad networks, crashes and traitors, and looks for forks |
| `trial-mutants.sh` | Takes one safety rule at a time out of the engine, and checks that the tests or the simulator notice |
| `fleet.sh` | Runs 4 real members, or `MEMBERS`, and a node that is none, under load, kills them at random, and compares their blocks |
| `flood.sh` | Runs 4 real members while strangers send false messages, and checks that blocks still come fast enough |
| `lost.sh` | Runs 4 members of Profile 1, takes the record of one away, and checks when it signs again |
| `ethereum-tally.sh` | Compares how many of Ethereum's tests ran, and which rule refused what, with what has to come |
| `take.sh` | Runs 4 members, and a node without a member's key that takes their state, follows them and starts again. Then a member comes back that way |
| `rpc-compare.sh` | Asks two nodes the same and compares each field; `rpc-compare-check.sh` shows that it notices a changed answer |
| `table.sh` | Checks the lines that HOTSTUFF2.md names |
| `bazel-rules.sh` | Writes the Bazel files that are missing, for the proofs |

Those that start our programs need `./build.sh release` first. `storm.sh` writes to `/data2/n42-build/ra` unless `STORM_FOLDER`
names another folder, and the others to `TMPDIR`. These, `build.sh` and `ci.sh` stop while the folder that `SLOT_LOCK` names exists,
since we share a machine with benchmarks.

## Documents

- [SECOND_MACHINE.md](docs/SECOND_MACHINE.md) (in Chinese): an invitation to join a test chain from a Windows computer
- [PLAN.md](docs/PLAN.md) (in Chinese): the goals, choices and milestones
- [PROFILE1.md](docs/PROFILE1.md): what joining the other clients takes
- [HOTSTUFF2.md](docs/HOTSTUFF2.md): where each rule of the paper is in the code
- [ENGINE_DESIGN.md](docs/ENGINE_DESIGN.md) and [NODE_DESIGN.md](docs/NODE_DESIGN.md): the consensus engine and the node
- [EVM_DESIGN.md](docs/EVM_DESIGN.md) and [PROOFS.md](docs/PROOFS.md): the EVM, and what is proved
- [THREE_PARTS.md](docs/THREE_PARTS.md) (in Chinese): the own chain, its speed, and Ethereum
- [KNOWN_LIMITS.md](docs/KNOWN_LIMITS.md) and [RATTLE_ISSUES.md](docs/RATTLE_ISSUES.md)

## License

Licensed under either of the [Apache License, Version 2.0](LICENSE-APACHE) or the [MIT license](LICENSE-MIT), at your
option. The test vectors in `testdata/` are the work of others, and [its README](testdata/README.md) has their terms.
