# A node for Profile 1

Step 7 of [ENGINE_DESIGN.md](ENGINE_DESIGN.md): the engine with the network, the execution and the disk. The program is
`n42`. *It has run among members of ra, and in test chains of seven members with gov5, n42-rs and n42-26.*

It runs only on throwaway chains with throwaway keys. Whether it ever joins a real network is the owner's decision.

## Parts

| Part | Does | Exists |
|---|---|---|
| `member` | Decides. Has no IO | Yes |
| `peers` | Connections, gossip, requests | Yes. Forwarding is a setting |
| `execute`, `evm` | Run a block on a state | Yes |
| `verify` | Reads and checks blocks, runs them in a row | Yes, for `follow` and the node |
| Branches | Hold the results of blocks that aren't final | Yes, in `execute`, used by the host |
| Archive | Final blocks, their results and the state on the disk | Yes, in `verify` |
| `keep` | The record, the blocks that aren't final, and the rules of a start | Yes |
| Pool | Transactions that wait | Yes, as `pool`, used by the host. Not for strangers yet, see KNOWN_LIMITS.md |
| `ask` | Asks others for reports of their views and for ways out of a view, and answers them | Yes, used by `n42` |
| `host` | Turns actions into work, and answers into events | Yes, used by `n42` |
| `n42` | The threads, and what goes between them | Yes, for throwaway chains |

## Threads

- **One for the engine.** It alone has the `Member`. It takes events in their order, and never waits for a disk, a block or
  a peer.
- **One for blocks.** It checks, runs, stores and builds, one after the other. The engine's own block comes first, then
  the block of the current view, then all others.
- **One for the record.** It writes only the newest one, as each has everything, and then answers all tickets up to it.
- **Those of `peers`.** BLS signatures of gossip are checked in the engine, where most repeats end before that. If that
  takes too long with many members, the first votes of a view can be checked together.

## The disk

1. **The record** is written whole into two places, one after the other, and each is synced before the answer. A start
   takes the newer one that is right. If one is damaged it says so, and if both are, the record is lost. An earlier plan
   had the two places take turns. That isn't safe: if the newer one is damaged later, nobody can tell it from a write that
   a crash cut off, and the member would go on from the older one, and might vote twice. This is `RecordFile` in
   `crates/keep`. It also refuses a record that takes back anything.
2. **Blocks** go into a log when `Check` or `Run` finds them good, before the answer. A final one stays. Others go once
   the engine says `Forget`.
   Each is written under its own name at once, so a crash can leave a part of one, which counts as damaged. A start writes the whole ones
   again, as a sync may have failed before it.
   This is also a rule of safety, as a member that lost its record takes the views of these headers for views where it may
   have voted (rule 5e). The maker of a block chooses the view in its header, so nothing may get into this log by another
   road, such as a block that just arrived. The engine asks for `Check` and `Run` only if a certificate, or the views that
   others give up, led to the block's view. Its random search has a faulty maker with far views.
3. **Results** of a block are its changes to the state, and what the next header needs. They can be made again.
4. **The state** is written as a snapshot now and then, only from final blocks. A start takes the last one, and runs the
   blocks after it again.
5. **The key's name.** The record names the chain and the member's public key. Another key or another chain is refused.

Two orders follow from the parts as they are:

- **The archive never gets ahead of the record.** The engine starts from the last commit in the record, and the state of a
  snapshot can't go back. So a block that became final moves from the log of blocks to the archive only once a record that
  names it, or a later one, is durable. It leaves the log only once it is durable in the archive. Between those two it is
  in both, and a start takes the way from the archive's last block to the record's last commit out of the log.
- **The archive keeps the certificate of each commit**, after its blocks. A start goes back to the last block that has one, and
  the rest comes again out of the log of blocks. A member that lost its record starts from the last one. Without a
  certificate it would have to begin at genesis, and its own state would be of no use.
- **An archive may begin with the state of others** (`--import`, or `--take-state` from peers and only without a member's key). The state after block P has its root in the header of P + 1, and that header
  counts once a certificate of a commit leads to it. What the files say has to give that root, and each code by its hash. The snapshot is written last, with the
  number 0 in the log, so before it there is no archive. Block P + 1 is the first one here, and the known hashes begin at P - 255. It takes no record and no lock from anybody.

What refers to something is written after it: the block before the record that locks it, the block and its results before
the second vote, the final certificate last. A test with the faulty disk stops between any two writes.

## Branches

A member runs blocks before they are final, and there may be several for one height. There is one state only, which is
that after one of the blocks. Each block that isn't final keeps what it changed, with the values before and after. To run
a block on another branch, the node takes blocks back until both have the same past, and puts the others on that without
running them. When a block becomes final, all beside it are dropped. This is `Branches` in `crates/execute`.

An earlier plan was to leave the final state alone, and to look for each value from the block down. That makes every read
slower, also when there is only one branch, which is nearly always.

`BLOCKHASH` needs the hashes of the last 256 blocks, and some of them are on the branch and not final. Each branch finds
them by its parents. A hash of the window that can't be found is a fault of this node: the block gets no verdict, and no
vote. It never counts as zero (ruling 44 of the clients).

The tree of the state depends on the order of all writes. To forget a block it needs the old places of the keys that
the block wrote, and a copy of the twig that wasn't full, which has 131 KB.

Measured with the 973 blocks of a test chain, with 11,200 writes: a block took 3.3 ms to run on average, 0.002 ms to take
back and 0.02 ms to put again. The largest one, with 164 writes, took 0.02 ms and 0.28 ms. By that, one with 100,000 writes
would take about 0.2 s to put again, but none was measured. While nothing becomes final, each block stays in memory.

## A start

1. Read the settings and the genesis file. Refuse if the chain or the key isn't that of the folder.
2. Read the record. Without one:
   - the operator gave a floor: find the highest view of all headers and certificates on the disk, and refuse a floor that
     isn't above it. 0 says that the chain is new;
   - else start with `Record::lost`, write that at once, and ask the others.
3. Find the way from the archive's last block to the last commit of the record in the log of blocks. If it isn't there, refuse
   to start.
4. Load the snapshot, and run the final blocks after it. They must give the recorded results.
5. `Start`, and then `Stored` for each block above it.

A record that says that the member has halted starts nothing but the answers to requests for blocks.

## An end

`n42` never ends by itself unless something is wrong. Its exit code says whether a service may start it again. `n42.service` is one for systemd.

| End | Why | Again |
|---|---|---|
| 1 | The record of votes can't be written, or was refused | No |
| 1 | Less than 5 GiB, or what `--room` says, is free on the disk | No |
| 1 | The disk of the blocks, the archive, the state or the receipts fails, or what it has is wrong | No |
| 1 | A block needs what this program can't do, or its result isn't what it was | No |
| 1 | Another process has the folder, or the arguments, the keys or the genesis are wrong | No |
| 75 | A port is taken, the network can't start, or the system gives no thread | Yes |
| 75 | The clock went back by more than a second | Yes, as soon as it runs forward again |
| A signal | A kill, too little memory, or a panic, which is a fault of this program | Yes, five times an hour |

Everything that isn't named gets 1. An end at any moment leaves the record whole, as it has two copies, and a start judges it by itself: a member that finds it lost
or older than its blocks signs nothing. So a start after the computer went down needs nobody either.

That happened once, on 2026-12-24: a real power loss of one computer, with all seven members of a test chain on it. In each the first copy of the record said that it had voted
in view 18874 and the second one 18873, both whole. All seven started by themselves after block 18871, gave up view 18874, signed next in view 18880, and went on without a fork.

A member that has stopped for good, or that abstains, doesn't end. It says so in its log. Every 10 s it says that it stands still, once no block has become final
for 60 s, and `n42_seconds_without_final_block` has the same for programs that watch.

## Actions and their work

- `Send`, `Broadcast`: gossip goes to all, also for `Send`, as in the other clients.
- `Publish`: the topic of blocks. The node publishes nothing else that it didn't get from the engine.
- `Fetch`, `FetchRange`: a request to one peer, and to another one after a failure.
- `Undecided`, `Halt`: a line for the operator.
- `Accuse`: a line for the operator, and one in `equivocations.jsonl`, at most 16 of each member. `n42_equivocations` answers them. The proof goes into no
  block yet. Two sealed headers of one view aren't kept, as nothing that a member signs is in them.

## Limits

Each peer has a budget of signatures to check, and a peer whose certificates are forged is sent away. The queue to the
engine is bounded for each peer, and its own answers never wait behind messages of others. More than one block of a view
by the same maker is evidence and not work: only the first one is checked before a proposal names another.

## Order

Each step ends with tests, broken rules that the tests must notice, and a review by somebody else.

1. **A follower that keeps what it has**: archive, snapshots and a start. It needs no key.
   *Done, as `follow --keep`, and reviewed.*
2. **Branches**, with random trees of blocks against the same blocks run in a row, and the measurement above.
   *Written, measured and reviewed. `forget`, which drops a single block, is newer than the review.*
3. **The record on the disk**, with the faulty disk under it.
   *Written. The review's findings are mended, and that isn't reviewed yet.*
   **Steps 2 and 3 go to main before the host begins,** with the rule for restored certificates (ruling 52), so that no
   review gets too large.
4. **The host**, in parts that each go to main alone:
   - a. The host's own rules, with the engine, `keep` and `Branches`, but with a simulated clock, network and disk. So
     thousands of kills at any moment can be tried in a minute, and each can be repeated.
     *Written, as `crates/host`: `Core` is the engine with what is final and not in the archive yet, `Worker` does all
     work with blocks, and `start` reads the three folders. Not reviewed. It does its work in the order in
     which it came.*
   - b. **Reports of views** over the network. *Written, as the crate `ask`, and not reviewed yet.* This was
     step 6, but without it a member that lost its record gets no floor, and the test of that in part c could never pass.
     `lost.sh` shows with real processes that such a member comes back.
   - c. The program, as a fleet of ra alone on this machine: tenure 1 and 8, kills, a member that is away for thousands of
     blocks, one that loses its record, and a loss of power at all members.
   The crate `keep` has the log of blocks, the record and the rules of a start. The log says of each block whether it is
   there since a `Check`. A `Check` comes only once the record of that view or a later one is durable, so a record with a
   lower view than such a header is an older one, and the member starts as one that lost its record. The number beside the
   record shows the same if a new record was made since then. An older state of the same record is often not noticed, for
   example if the member voted again for a block with an old header. If the whole folder is put back, nobody can notice
   it. So **the operator must never put back a copy, of a file or of the folder.** A member with blocks
   and nothing of a record doesn't start. One whose folder is empty, or whose record alone is gone, starts without one:
   it abstains until its operator, or with `--collect` the others' reports, give it a floor.
   The engine gets its first events only from `Started::first_events`, which has each `Stored` before the floor.
   A floor goes in as `Collected`, from reports or from the operator (ruling 52 h). After that the member
   signs nothing until it holds a commit of a view above the floor, with its block and all before it, as the reports may not
   show each lock that it had, and the operator's word says nothing of a lock. So if a quorum lost its records, this member
   can't help to start the chain again. The engine's `Floor`, which needs no commit, is for its tests alone.
   The host has to give it all good blocks above the last commit of the record, also those that are in the archive
   already. Else the engine withholds certificates for blocks that are here.
   A test must show that no other block gets into the log than those that `Check` or `Run` found good, also when a faulty
   maker sends blocks of far views, and that each is durable before the vote.
   `Branches` has no limit of its own, and a member that may run nothing more is stuck for good. So the host calls
   `forget` for each block that the engine has forgotten, and can't just refuse new ones.
5. **Building blocks**, with a small pool, so that the fleet makes its own blocks with real transactions. Until then the
   fleet makes empty ones. The pool depends on nothing in step 4, and is written beside it.
   Two things are missing in `execute` for it, found by reading. A transaction that ends with `NotSupported` may have changed
   the state already, and there is no way to undo a single one. And the pool has to hear which accounts a final block
   changed, but `Outcome` has only the hashes of their keys.
6. **A mixed fleet** with throwaway keys, only once all of the above has been reviewed and on the word of those who run the
   other clients.

Left for after that: blobs, the service for phones, and the proofs (M6 of [PLAN.md](PLAN.md)).
