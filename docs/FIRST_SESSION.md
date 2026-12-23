# The first session with another client

A plan. Nothing of it runs before the coordinator says so.

## Terms

- A throwaway chain made for this, with its own chain id, genesis and keys, on this machine only. Never a node of a run
  in progress, and never chain 94.
- ra has no consensus key. It signs nothing, sends no consensus message, block or transaction, and forwards nothing in
  steps 1 to 5: `follow` has `forwards` of `peers` off. The only key that it has is a new one for its libp2p identity.
- gov5 first, since the custom chain is defined by it, then n42-rs, then n42-26, before ra sees a mixed fleet. Steps 1 to 3
  need one node without a key on a copy of a finished chain. From step 4 on it is a small fleet that makes blocks, and ra
  dials exactly one of it.
- The chain has transactions, contract calls, and at least one request of each of the contracts at 7002 and 7251.
  Otherwise equal roots say little.
- ra's own ports are 27100 to 27139 on 127.0.0.1, checked with `ss` before use.
- ra dials. It doesn't listen in steps 1 to 4, and it knows no other address than the one that it is given.

## Steps

Each starts only when the one before passed. ra writes a log of all that it sends and receives.

| | What | Passes if |
| --- | --- | --- |
| 1 | Noise, yamux, identify, and `/rpc/status/1/ssz_snappy` both ways, for five minutes. gov5 says goodbye to a dialler that hasn't asked for its status within 10 s, and asks for ra's status if it has had none for two minutes, so `visit` asks every four minutes only. Its own `/rpc/ping/1` belongs to the discovery of peers, and ra doesn't have it. | Both know the right peer id, the status has 72 bytes, the same genesis hash, and the committed height of the other's own RPC. All questions are answered, and nobody disconnects. |
| 2 | The same with a wrong genesis hash on ra's side. ra has a new name for this step alone, as gov5 may shut the name out until it starts again. ra tells the wrong genesis and waits. The first byte has to be the wrong one, as gov5 compares only the first four. | The other side ends the connection, and its log gives the genesis as the reason (`Inbound peer status mismatch`) and shows that it doesn't call at once. |
| 3 | One block by hash, a hash that nobody has, then a range of ten blocks from height 1. | The bytes hash to the block's hash, the miss has its code, and ra executes the ten blocks to the recorded roots. |
| 4 | Subscribe to blocks and decisions, as every node without a key does, and here to `consensus` too, from a member and only to decode it. Only receive, for ten minutes. | Every message decodes, every certificate verifies, and the peer doesn't penalise ra for its silence. |
| 5 | Follow: ra gets the whole chain by ranges, then new blocks by gossip, for an hour. Then it is stopped, and started again ten minutes later. | From here on ra subscribes to blocks and decisions only. Each block becomes final only with its certificate, all roots are the same as the peer's at each height, and ra reaches the head again after the break. |
| 6 | The same in a mixed throwaway fleet of the three clients with tenure 8. In a gossip mesh a member has to forward, so ra now forwards blocks and decisions that it has verified (`follow` can't yet), and still makes nothing itself. It isn't in the mesh of `consensus`, so no vote depends on it. | As in 5, and the fleet's views, rounds and timeouts are as they are without ra. |

## It stops at once if

- a root, a hash or a certificate differs. The block, both results and the log are kept, and nobody guesses who is right.
- the other node logs an error that names ra, restarts, or its views slow down.
- ra would send anything that isn't in the step.
- ra's memory passes 2 GiB, or the peer's memory or open streams grow because of ra.

The chain is new, so every gov5 validator needs `--consensus.vote-floor 0` at its very first start, and never again after
that (gov5 2b4a1183b). If the chain has to begin again with new folders, it takes a new genesis file, even if it never
made a block: its keys have signed Timeouts.

A gov5 node above its limit of peers, 5 if nobody sets it, sends those away every two minutes that aren't on its list. ra's
peer id goes on that list for the first session. All the same, from step 4 on a disconnect is no failure: ra dials again
after a growing pause, and counts it.

## What is needed from the other side

A fleet of the throwaway chain with a few hundred blocks, its genesis file, the listening address and peer id of one node,
that node's log, and an RPC to compare with.

## Before step 1

State of 2026-12-23. "Open" means that nobody has shown it yet.

| | What has to be true | State |
| --- | --- | --- |
| 1 | The coordinator gives the word, and no run or rehearsal of the other clients is on this machine. | Open |
| 2 | The other side has a finished throwaway chain with the contents named above, and gives ra its files and addresses. | Open |
| 3 | ra uses `follow` from `main`, at a commit that passed the full CI and a review. | `main` has one. If the session is to use a later one, that has to get there first. |
| 4 | The findings of the reviews of the network layers are mended, each with a test. | Done on `main`, but for what is in [KNOWN_LIMITS.md](KNOWN_LIMITS.md). |
| 5 | ra's gossip has worked with go-libp2p-pubsub and rust-libp2p, as throwaway peers. | Done |
| 6 | `follow` has taken a recorded chain from a peer over the same code. | Done, with a peer that is ra too. |
| 7 | ra says goodbye and stops by itself at each point of the list above. | `follow --memory 2048 --strict FILE` ends by itself, also at the first wrong block, seal, certificate or decision, whose bytes go to FILE, at an answer that can't be read, and at gossip against its rules. It says nothing of a wrong decision for a view that is final already. Tests: a wrong body, and the memory. The rest has no test, and none of it was used in a session yet. The operator watches the other node's log. Nothing checks by itself that ra sends only what the step allows: its log shows it. |
| 8 | ra writes a log of all that it sends and receives. | `follow --log FILE` does, but for what the head of `diary.rt` names, most of identify among it, and it ends if it can't write. A test compares the logs of both sides. None writes to a full disk. |
| 9 | The names of both nodes are exchanged, and ra's is on the list of the gov5 node. | `follow --name FILE` keeps ra's name in a file, and prints it if nothing else is asked. It has a test. The names have to be exchanged. |
| 10 | ra has a program for steps 1 to 4 that does only what the step says. | `visit greet`, `stranger`, `fetch` and `listen` do one step each. What it says of recorded blocks is tested. It has talked to members of ra only. It fails if a message found no room here. It opens a stream for GossipSub in each step, and subscribes only in `listen`. By eye remain: the height against the other's RPC, the ids of messages against G3, and whether a message is from the leader of its view. |

## Before a member of ra joins a mixed fleet

That is after step 6, with throwaway keys, and needs a word of its own.

| | What has to be true | State |
| --- | --- | --- |
| 1 | `host` is on `main`, after a review of all of it. | The CI passed at d5dc774. The review isn't done. |
| 2 | The evidence and vote checks run in the road that a real member takes, and not only in tests. | The shared vectors go through `Worker`: 168 as expected, 3 left out. Not reviewed. |
| 3 | Kills at random moments lead to no fork and to no member that stays behind. | Fleets of ra alone, of one to ten minutes. None with other clients. |
| 4 | It is known what made fleets stand still on 2026-12-23. | Reproduced in virtual time (`host/src/tests/world.rt`): a member that starts gives up its view before it has peers, and its gossip took that Timeout as sent for 385 s. Real fleets of the same version didn't show it again on an idle machine, where connecting takes no time. |
| 5 | A Timeout that is sent again reaches a client that doesn't take it directly. | By V9 gossip refuses the same bytes for 30 s, and so does ra. In a simulator with a model of gossip members go on without direct delivery. The slowest of 24 worlds took 78 s. Open with other clients. |
| 6 | Each other client takes ra's blocks and votes, and ra takes theirs. | Open. Only recorded blocks and vectors were compared. |
| 7 | Tenure 1 and 8, a long absence, a lost record, and a loss of power at all members. | A lost record and tenure 8 are tried with real processes. The rest is open there. |
| 8 | What ra can't run stops the member. It never counts as failed. | By reading: `Worker` stops then, and gives no verdict. ra has the precompiles 1 to 17 and 0x100, and the address of deposits has no code in this profile, so no transaction is known that gets there. Hence no test does either. |
