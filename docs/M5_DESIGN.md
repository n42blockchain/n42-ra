# M5: the custom chain v0.1

The code is written. The long runs under "Acceptance" say which of them have passed. Limits are choices, and not
measurements, unless it says so.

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

A block has at most 16,384 transfers, and a member puts at most 4096 in its own. A transfer's signature covers a domain
of its own and the chain's number. One transfer that can't be made makes the block invalid. Blocks have no time, as
nothing in v0.1 needs one.

## State root

The root of a binary Merkle tree over the accounts. The bits of the SHA-256 of an address lead to its leaf, and a branch
stands only where two of these paths part. So the root follows from the set of accounts alone, and n accounts take 2n -
1 nodes. Anyone can send to any address, so with the address itself as the path, similar ones would make long paths.

| Node | What its SHA-256 covers |
|---|---|
| Leaf | 0, address 32, balance 8, nonce 8 |
| Branch | 1, number of bits shared below it 1, these bits and zeros 32, left 32, right 32 |
| No account at all | not a hash but 32 zero bytes |

The worst that chosen addresses can do: each new account adds two nodes, whatever its address is. An update hashes one
leaf and the branches above it, which are about log2(n) for n accounts. To make one path d branches longer takes some
2^d hashes of trying, so 40 more cost an attacker 2^40.

`Build` makes transfers from the pool on the parent's accounts. `Check` executes the block on the parent's accounts, and
answers only if the root is right, so at least t+1 honest members have executed each certified block. The node keeps the
accounts after each block that isn't final. They share their nodes, so that is cheap.

A certified block that gives another root here means that this member's state or program is wrong. It stops, and writes
both roots, the block and the accounts before it to `DIVERGED` in its folder, ends with status 4, and refuses to start
while that file is there.

## Pool

At most 65,536 transfers, 64 for each sender, a nonce less than 64 ahead, and an amount that the sender has now. The
first transfer with a nonce stays. A transfer of zero or to oneself is refused. Transfers behind a gap in the nonces get
at most half of the pool, as they may never become possible, and a pool that is more than half full drops them at each commit. A block takes one from each sender in turn. A member passes
a transfer from a client on once. Another thread checks the signatures of those that members pass on, and drops them if
it is behind. They share the links' queues with votes, which are limited for each member.

## Catching up from any distance

For gaps of up to 64 blocks a member fetches from the top down and keeps the whole gap in memory. A
certificate has no height, so the member learns the gap from the first block that it fetches. For a wider one:

1. It asks one member for the blocks after its last commit, by height: `WantRange { from }`.
2. The answer is `Range { blocks, headers, proof }`: up to 1024 blocks or 4 MiB from that height on, a double
   certificate of the last of them or of a later block, and the headers that lead from that block down to the last one
   sent. The headers are needed since not every block has a double certificate of its own: after a view that failed, one
   covers several. Blocks and headers together are at most 8192. So a member that has only the proofs that it got this way
   can serve every height too, if it ends a range at an earlier proof where the next one is too far.
3. The member trusts nothing in it. The first block's parent must be its last commit, and each block the parent of the
   next. The headers must continue to the block of the proof. The proof must have a quorum of valid signatures of
   members in genesis. Only then it executes the blocks, compares each root, stores them and commits. Then it asks for
   more.
4. An answer that is wrong or later than 10Δ makes it ask the next member, and so does a short one after its commit. The
   time doubles after each miss, up to 320Δ. An answer that comes late is still taken, as it proves itself. A valid
   range that starts from another block than the last commit stops the member. As at least t+1 honest members have every
   committed block, one of n does.

A member answers one such question of another member in each Δ, and two of all together. Those that wait have turns, each
with one question, so that malicious ones can't keep the others out.

So memory holds one range at a time, and progress is durable after each. The engine does this, as a pure state machine,
so that the simulator covers it: gaps of over 10,000 blocks, traitors that send ranges with a missing block, a false
header, a proof of another block, too few votes, or nothing. Each check gets a mutant.

A new member with an empty log is the same case, with block 0 as its last commit.

## Disk and restart

v0.1 keeps every block, so any member can serve any height, and nobody needs a snapshot from others. A member writes a
snapshot of its own accounts every 10,000 blocks or 1,000,000 transfers, unless they take more than 256 MiB. After a
restart it loads the newest one, compares its root with that in the block, and executes the blocks after it.

`node replay FOLDER MEMBER` executes all blocks from genesis one by one, without snapshots, and prints the root at each
height. It has to be the same for every member.

Measured: a block takes 675 bytes with its certificate of 5 votes, and a transfer 144. So a million blocks take 0.68 GB,
or 21 GB in a year with one each second, and a million transfers 0.14 GB. Each block also takes some 200 bytes of
memory. A member ends with status 5 while there is still 1 GiB free.

Evidence of a double vote goes to the file `evidence` in the member's folder.

## RPC

HTTP on 127.0.0.1, with JSON answers. A request may have 4 KiB and take 5 s, and 64 may run at once. The threads check
signatures themselves, and put short questions to the thread that runs consensus, which answers at most 64, and one
block, between two events.

| Request | Answer |
|---|---|
| `GET /height` | height, hash and root of the last commit |
| `GET /block/HEIGHT` | header and transfers |
| `GET /account/ADDRESS` | balance and nonce at the last commit |
| `POST /transfer`, a transfer in hex | its hash, or why it was refused |

## Not in v0.1

Decided by the owner on 2026-12-22, as the coordinator of the N42 clients passed it on:

- no fees, so only the limits of the pool and of a block hold back useless transfers,
- no new coins, so the sum of all balances stays that of genesis,
- a fixed set of 7 members, though the code takes up to 31,
- no time in blocks.

Also left out: removal of old blocks, and snapshots from others.

## Acceptance

- Load for an hour with random restarts: equal block hashes and roots at each height on all members.
- `replay` gives the same root on every member, and the sum of all balances is that of genesis at each height.
- A member with an empty log, and one that is over 10,000 blocks behind, catch up while the others go on.
