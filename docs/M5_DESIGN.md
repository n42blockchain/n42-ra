# M5: the custom chain v0.1

`crates/state` is written and tested; the rest is a plan. Limits here are choices, and not measurements.

## Genesis

The genesis file has the chain's number, the times, the members' keys and addresses, and the first accounts, whose sum
must fit in 64 bits. The payload of block 0 is the hash of that file. So whoever agrees on block 0 agrees on the members
and on all first balances, and no certificate of another network fits.

## Blocks and transfers

| What | Format, little-endian and with no padding |
|---|---|
| Block | view 8, height 8, parent 32, payload with a length of 4 |
| Block hash | SHA-256 of a domain of 16, view, height, parent and SHA-256 of the payload: the header |
| Payload | root of the accounts after the block 32, number of transfers 4, transfers |
| Transfer, 144 bytes | sender's key 32, receiver's address 32, amount 8, nonce 8, signature 64 |
| Address | SHA-256 of the public key |

A block has at most 16,384 transfers. A transfer's signature covers a domain of its own and the chain's number. One
transfer that can't be made makes the block invalid. Blocks have no time, as nothing in v0.1 needs one.

## State root

The root of a binary Merkle tree over the accounts. The bits of the address lead to the leaf, which stands as high as no
other shares its prefix. So the root follows from the set of accounts alone.

`Build` makes transfers from the pool on the parent's accounts. `Check` executes the block on the parent's accounts, and
answers only if the root is right, so at least t+1 honest members have executed each certified block. The node keeps the
accounts after each block that isn't final. They share their nodes, so that is cheap.

A certified block that gives another root here means that this member's state or program is wrong. It stops, and writes
the height and both roots.

## Pool

At most 65,536 transfers, 64 for each sender, a nonce less than 64 ahead, and an amount that the sender has now. The
first transfer with a nonce stays. A block takes one from each sender in turn. A member passes a new transfer on once, in
a queue apart from consensus, so that a flood of transfers can't push out votes.

## Catching up from any distance

Today a member fetches from the top down and keeps the whole gap in memory. That stays for gaps of up to 64 blocks. A
certificate has no height, so the member learns the gap from the first block that it fetches. For a wider one:

1. It asks one member for the blocks after its last commit, by height: `WantRange { from }`.
2. The answer is `Range { blocks, headers, proof }`: up to 1024 blocks or 4 MiB from that height on, a double certificate
   of the last of them or of a later block, and the headers that lead from that block down to the last one sent. The
   headers are needed since not every block has a double certificate of its own: after a view that failed, one covers
   several.
3. The member trusts nothing in it. The first block's parent must be its last commit, and each block the parent of the
   next. The headers must continue to the block of the proof. The proof must have a quorum of valid signatures of members
   in genesis. Only then it executes the blocks, compares each root, stores them and commits. Then it asks for more.
4. An answer that is wrong, empty or later than 2Δ and the time for 4 MiB makes it ask the next member. As at least t+1
   honest members have every committed block, one of n does.

So memory holds one range at a time, and progress is durable after each. The engine does this, as a pure state machine,
so that the simulator covers it: gaps of over 10,000 blocks, traitors that send ranges with a missing block, a false
header, a proof of another block, too few votes, or nothing. Each check gets a mutant.

A new member with an empty log is the same case, with block 0 as its last commit.

## Disk and restart

v0.1 keeps every block, so any member can serve any height, and nobody needs a snapshot from others. A member writes a
snapshot of its own accounts every 10,000 blocks. After a restart it loads the newest one, compares its root with that
in the block, and executes the blocks after it.

`node replay FOLDER MEMBER` executes all blocks from genesis one by one, without snapshots, and prints the root at each
height. It has to be the same for every member.

Evidence of a double vote goes to a file of its own, once for each member and kind.

## RPC

HTTP on 127.0.0.1, with JSON answers. A request may have 4 KiB and take 5 s, and 64 may run at once. The threads read a
shared copy of the last final accounts, and pass transfers on through a queue with a limit, so RPC can't hold up
consensus.

| Request | Answer |
|---|---|
| `GET /height` | height, hash and root of the last commit |
| `GET /block/HEIGHT` | header and transfers |
| `GET /account/ADDRESS` | balance and nonce at the last commit |
| `POST /transfer`, a transfer in hex | its hash, or why it was refused |

## Not in v0.1

Fees, new coins, changes of the members, removal of old blocks, and snapshots from others.

## Acceptance

- Load for an hour with random restarts: equal block hashes and roots at each height on all members.
- `replay` gives the same root on every member, and the sum of all balances is that of genesis at each height.
- A member with an empty log, and one that is over 10,000 blocks behind, catch up while the others go on.
