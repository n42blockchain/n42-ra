# n42-ra

An N42 blockchain node, written from scratch in [Rattle](https://github.com/anthropics/rattle), a language like Rust
whose programs can be proved correct down to the machine code.

> [!WARNING]
> This is research. It isn't audited, nothing in it is proved yet, and the language is a research preview itself.
> It is not for real networks, and not for a member with a real key. Never use it with real value. See
> [the known limits](docs/KNOWN_LIMITS.md).

It uses no library but Rattle's own: cryptography, storage, consensus and networking are all in this repository.

## Where it stands

- **A chain of its own works.** 4 to 31 members agree on blocks with HotStuff-2, move money between accounts, survive
  kills and restarts, and catch up when they fall behind. Its formats are ra's own.
- **Joining the other N42 clients is under way.** gov5 (Go), n42-rs and n42-26 (Rust) share a standard, Profile 1. ra
  reads its genesis files and headers, signs with BLS12-381, and runs its blocks with an EVM of its own. `follow` has run
  recorded chains of the other clients, the longest with 973 blocks and 12,853 transactions, and got every result that
  they have. It can also follow a chain over the network, which no other client has tried with it yet.
- **ra doesn't vote there.** The consensus engine for Profile 1 is written and runs in a simulator, but no program
  connects it to a network. [PROFILE1.md](docs/PROFILE1.md) has the steps, and
  [NODE_DESIGN.md](docs/NODE_DESIGN.md) the plan for the node.

## Building

You need x86-64 Linux and a Rattle compiler built from source, in `../rattle/rattle` or where `RATTLE_SOURCE` says.
Bazel isn't needed.

```sh
./build.sh release  # the programs, optimized, in build/release
./build.sh test     # all tests, or those of the crates named after it
./ci.sh             # everything: builds, tests, and short runs of the checks below
```

## Trying it

This makes a network of 4 members with new test keys, and runs it on this machine:

```sh
node=build/release/node
$node init /tmp/net 4 27000
for member in 0 1 2 3; do
  $node run /tmp/net $member $((27040 + member)) > /tmp/net-$member.log 2>&1 &
done

curl -s localhost:27040/height        # the newest final block
curl -s localhost:27040/block/1
$node load /tmp/net 27040 5 20        # 20 transfers per second for 5 seconds

kill $(jobs -p)
$node replay /tmp/net 0               # execute all blocks of member 0 again, and check them
```

Each member answers on its own port, to this machine only: `GET /height`, `/block/N`, `/account/A` and `POST /transfer`.

## What is here

| Crate | Contents |
|---|---|
| `prim` | The canonical encoding |
| `crypto` | SHA-2, Keccak-256, BLAKE3 and Ed25519 |
| `bls` | BLS signatures on BLS12-381 |
| `secp` | ECDSA for the EVM: keys recovered on secp256k1, signatures verified on P-256 |
| `profile` | The genesis file, headers, consensus messages and state tree of Profile 1 |
| `evidence` | The hash of the simulated committee's evidence, which each header of Profile 1 has for its parent |
| `bn254` | Sums, multiples and pairings on BN254, for the EVM |
| `evm` | Ethereum's virtual machine with the rules of Amsterdam |
| `execute` | Transactions, receipts, requests, and whole blocks of Profile 1 |
| `verify` | Reads, checks and runs the blocks of a Profile 1 chain in a row, and keeps them on the disk |
| `pool` | Transactions of Profile 1 that wait for a block, without input or output |
| `follow` | A program that runs the blocks of a Profile 1 chain, recorded ones or those of the network, and compares every result |
| `store` | The log with its snapshots, and the journal of votes |
| `consensus` | HotStuff-2 as a state machine without input or output, and catching up |
| `member` | The consensus engine for Profile 1, also as a state machine |
| `keep` | What a member of Profile 1 has on its disk: its record, the blocks that aren't final, and the rules of a start |
| `inspect` | A program for the operator: whether this member's word counts that a block is lost |
| `host` | Turns the actions of `member` into work, and answers into events |
| `n42` | A member of a throwaway chain of Profile 1 |
| `state` | Accounts, transfers, their pool, and the state tree of ra's own chain |
| `net` | Links between members |
| `wire` | Snappy, and the topics and names of messages on the network of Profile 1 |
| `stream` | Connections as libp2p has them: Noise, yamux and identify over TCP |
| `gossip` | GossipSub as the network of Profile 1 has it, as a state machine without input or output |
| `peers` | A node among many peers: connections, gossip, and requests for blocks |
| `ask` | Asks other members for reports of their views and for ways out of a view, and answers them, as state machines |
| `node` | The program: genesis, member, HTTP interface, replay and load |
| `sim`, `trial`, `storm`, `bench` | The simulators of both engines, the crash test of the store, and the benchmark |

## How it is checked

| Script | What it does |
|---|---|
| `sim.sh` | Runs committees in simulated time with bad networks, crashes and traitors, and looks for forks |
| `mutants.sh` | Takes one safety rule at a time out of the code, and checks that the simulator notices |
| `storm.sh` | Crashes the store again and again, and checks that it keeps its promises |
| `cluster.sh` | Runs 7 real members under load, kills them at random, and compares their blocks and accounts |
| `lost.sh` | Runs 4 members of Profile 1, takes the record of one away, and checks when it signs again |

They need `./build.sh release` first. `storm.sh` and `cluster.sh` write to `/data2/n42-build/ra` unless `STORM_FOLDER`
and `CLUSTER_FOLDER` name other folders. All scripts stop while the folder that `SLOT_LOCK` names exists, since we share
a machine with benchmarks.

## Documents

- [PLAN.md](docs/PLAN.md) (in Chinese): the goals, choices and milestones
- [PROFILE1.md](docs/PROFILE1.md): what joining the other clients takes
- [HOTSTUFF2.md](docs/HOTSTUFF2.md): where each rule of the paper is in the code
- [M5_DESIGN.md](docs/M5_DESIGN.md): the design of ra's own chain
- [KNOWN_LIMITS.md](docs/KNOWN_LIMITS.md) and [RATTLE_ISSUES.md](docs/RATTLE_ISSUES.md)

## License

Licensed under either of the [Apache License, Version 2.0](LICENSE-APACHE) or the [MIT license](LICENSE-MIT), at your
option. The test vectors in `testdata/` are the work of others, and [its README](testdata/README.md) has their terms.
