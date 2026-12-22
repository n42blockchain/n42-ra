# The first session with another client

A plan. Nothing of it runs before the coordinator says so.

## Terms

- A throwaway chain made for this, with its own chain id, genesis and keys, on this machine only. Never a node of a run
  in progress, and never chain 94.
- ra has no consensus key. It signs nothing, sends no consensus message, block or transaction, and forwards nothing in
  steps 1 to 4. The only key that it has is a new one for its libp2p identity.
- One gov5 node first, since the custom chain is defined by it, then n42-rs, then n42-26. Each alone with ra, before ra
  sees a mixed fleet.
- ra dials. It doesn't listen in steps 1 to 4, and it knows no other address than the one that it is given.

## Steps

Each starts only when the one before passed. ra writes a log of all that it sends and receives.

| | What | Passes if |
| --- | --- | --- |
| 1 | Noise, yamux, identify. ra stays connected for two minutes and answers pings. | Both know the right peer id, the other side offers the protocols of the standard, and nobody disconnects. |
| 2 | `/rpc/status/1/ssz_snappy`, both ways. | 72 bytes. Genesis hash and fork are the same, and head and finalized block are those of the other's own RPC. |
| 3 | One block by hash, a hash that nobody has, then a range of ten blocks from height 1. | The bytes hash to the block's hash, the miss has its code, and ra executes the ten blocks to the recorded roots. |
| 4 | Subscribe to `block` and `consensus`, and only receive, for ten minutes. | Every message decodes and has the id of G3, every certificate verifies, and the peer doesn't penalise ra for its silence. |
| 5 | Follow: ra gets the whole chain by ranges, then new blocks by gossip, for an hour. Then it is stopped, and started again ten minutes later. | Each block becomes final only with its certificate, all roots are the same as the peer's at each height, and ra reaches the head again after the break. |
| 6 | The same in a mixed throwaway fleet of the three clients with tenure 8. In a gossip mesh a member has to forward, so ra now forwards what it has verified, and still makes nothing itself. | As in 5, and the fleet's views, rounds and timeouts are as they are without ra. |

## It stops at once if

- a root, a hash or a certificate differs. The block, both results and the log are kept, and nobody guesses who is right.
- the other node logs an error that names ra, restarts, or its views slow down.
- ra would send anything that isn't in the step.

## What is needed from the other side

A node of the throwaway chain with a few hundred blocks, its genesis file, its listening address with peer id, its log, and
an RPC to compare with. Ports as the coordinator assigns them.

## Before step 1

The findings of the review of the network layers are fixed, ra's gossip has worked with go-libp2p-pubsub and rust-libp2p
as throwaway peers, and `follow` has taken a recorded chain from a peer of its own over the same code.
