# M5: the custom chain v0.1

A draft. `crates/state` is written; the rest waits until M4 runs. Numbers here are choices, and not measurements.

## Blocks

- A payload is `Body`: the root of the accounts after the block, and then its transfers.
- Genesis has the first accounts, and its hash covers their root. Their sum must fit in 64 bits, so no balance can
  overflow later.
- `Build` takes transfers from the pool on the parent's accounts. `Check` runs the body on the parent's accounts, and
  answers only if the root is right. So a quorum has executed each block before it has a certificate.
- The node keeps the accounts after each block that isn't final. They share their nodes, so that is cheap. A commit
  makes one of them final, and drops those of other branches.

## After a restart

The log has blocks and commits. The node loads the newest snapshot, whose root must be that of its block, and executes
the blocks after it. A snapshot is due every 10,000 blocks; the log is pruned below the older of the two that are kept.
An account that can't be derived again is a failure that stops the node.

## A member that is behind

Today a member fetches blocks from the top down and keeps them all until they meet its last commit. That is safe with
little code, and it ends at 8192 blocks. For more:

1. The member asks for a range of heights above its last commit, from the bottom up.
2. An answer has the blocks, and a double certificate for the last of them. The certificate proves that block, and the
   hashes prove those before it. So each range is checked, executed and committed by itself, and nothing piles up.
3. If the others have pruned that range, the member needs a snapshot. It checks its root against a block that has a
   double certificate.

Range answers go under the same limit for each peer as `Want`. Commit records hold the certificates already.

## RPC

One HTTP port on 127.0.0.1, with JSON answers, and only these requests:

| Request | Answer |
|---|---|
| `GET /height` | height, hash and root of the last commit |
| `GET /block/HEIGHT` | the block's header and transfers |
| `GET /account/ADDRESS` | balance and nonce at the last commit |
| `POST /transfer`, a transfer in hex | its hash, or why it was refused |

The RPC threads read a shared copy of the last final accounts, and pass transfers to the consensus thread through a queue
with a limit. A request may have 4 KiB and take 5 s, and 64 may run at once. So RPC can't hold up consensus.

A member passes a new transfer on to the others once, as a message of its own kind with its own queue, so that a flood
of transfers can't push out votes.

## Open questions for the owner

- Fees: v0.1 has none, so only balances and nonces limit spam.
- New coins: none, so the total stays as genesis made it.
- A fixed set of members, as changes to it need rules of their own.

## Acceptance

Load for an hour with random restarts; the same root at each height on all members; a serial replay from genesis gives
the same roots; the sum of all balances never changes.
