# The consensus engine for Profile 1

Step 5 of [PROFILE1.md](PROFILE1.md). *`crates/member` has all of it, and `n42` runs it. `trial.sh` runs it in simulated time, and `trial-mutants.sh` breaks
its rules one by one.*

## How it differs from ra's first engine

ra's first chain had an engine that followed the paper with rules of its own. It was removed on 2026-12-23, and git still has it.
Profile 1 differs in most places. `member` has the same shape: a state machine without IO, whose `step` takes the time and
an event and gives actions.

| | The first engine | `member` |
|---|---|---|
| Signatures | Lists of Ed25519 signatures | Joined BLS signatures, on the messages of `profile::message` |
| Leader | Another one in each view | Stays for the tenure. A timeout ends its time (A15, A22) |
| Second-phase votes go to | The next leader | The same leader, which sends `Decide` (AM38, item 10) |
| A certificate of view v leads to | View v | View v + 1, or v if the member still has to vote there (AM48, 1.2) |
| A block's header | Names its view | The same, but the block may come again in a later view of its leader (AM38, item 6) |
| Leader after a timeout | Waits for the locks of others | Proposes on the highest certificate at once (AM38, items 1 to 4) |
| First vote needs | The parent's state | The results of the parent, run here, and transactions that can run (AM19) |
| Second vote needs | A stored block | A block that ran here and is durable, and then a durable lock (A13, AM35) |
| Timers | Double with each failure | Double with each group of failures, from the slot that the block belongs to (AM33, AM46a) |

## State

- **Durable**, written before anything that depends on it is sent: the view and how it was entered, `Marks`, the lock,
  the certificate of the last commit, and the count of timeouts. All go forward only.
- **In memory**: the proposal of the view, votes and timeouts by view, blocks that aren't final, messages for later
  views, and evidence of members that signed twice.

The lock is one certificate and serves as the highest one too. Its view is never above the member's own (AM48, 1.1).

## Actions

`Record` asks for a durable write and names what waits for it. Its answer, `Recorded`, releases the signature or the view.
If the write fails, there is no answer: the member stays where it was, and signs nothing (AM44, item 1). So a missing
answer is always safe, and a test can leave out any of them.

`Check` asks whether a block's header fits the parent's results and its transactions can run, `Run` executes and stores
it. Both take a while, so each vote is examined again when it is cast, against the lock of that time (AM44, item 3).

## Rules that safety rests on, each in one place

1. `Marks::may_vote` and `Marks::may_commit`: all votes and timeouts of a member go up from view to view (AM48, 1.5a).
2. `may_vote_for`: the vote rule of AM38, item 6, with `Schedule::is_in_order` for the views and the maker.
3. `adopt`: the only way to raise the lock. It verifies, and then follows the table of AM48, 1.2.
4. The lock is durable before the second vote, and the block before the lock (AM35).
5. `commit`: only a certificate of the second round, and only for what extends the last commit. Otherwise the member stops.

## Faults that other clients had

All of these were found on 2026-12-22 by tests and audits of the three clients. Each gets a test here.

1. A commit certificate for a block whose ancestors are unknown is *undecided*. The lock in memory may rise, since that
   only refuses more. The durable lock and the last commit wait until the block is shown to extend the last commit. A
   proven conflict stops the member, and the stop is durable: it is still stopped after a restart.
2. A leader gives its own block no second vote before `Run` accepted it, and none ever if `Run` refused it.
3. One block for each view leaves a member. Its view and hash are recorded after the last choice between candidates and
   before anything of the block is sent, and never changed.
4. Limits on memory never drop the locked block, the last commit, or a block that is still being proposed again.
5. Waiting blocks are kept by hash and not by height, so that a wrong sibling can't hide the right parent.
6. The results of the newest block, which the next header needs, are durable or computed again. While they are unknown,
   they are unknown, and never taken as empty. `Check` has three answers for that: good, bad, and not yet.
7. A block whose parent's results aren't known here is *not yet*, never bad. A block that failed to run for a reason of
   this machine is tried again, with a growing delay.
8. A start without a record of votes, without the certificate of its anchor, or with a lock on genesis although the chain
   is past it, is refused, or the member abstains until it has a floor (AM43). It never guesses a floor.

Of the lock, only what a second vote promised has to survive a crash, which is the record's `lock`. The record's `highest`
is for the others: without it nobody might be able to prove that a view is over. Both come back with a restart. A lock that
replaces a lost record has to be durable before the member votes again.

## What is easy to get wrong

- A certificate for the member's own view, carried by a message for a later one, doesn't move a member that still owes
  its second vote, or a leader that collects them. A `Decide` does, and then no second vote is given.
- A timeout certificate that is old moves nobody, but the certificate in it can.
- The certificate in a timeout whose own signature is wrong still counts, and so does that of a refused proposal.
- A proposal that is sent again with another certificate keeps both, one for each view, as no signature covers them. The
  block's parent decides.
- A certificate that wins against its timeout certificate resets the count of timeouts. On a tie it doesn't.
- f + 1 timeouts for the current view make a member give up at once, however it came into the view.
- The leader checks the views of a block that it proposes again when it sends it, and not when it chooses it.

## Tests

1. The tables of AM36 and AM48, and V6 with its verdicts that depend on earlier messages.
2. The simulator with the new engine: loss, partitions, crashes between any two writes, failed writes, members that lie,
   tenure 1 and 8, epochs, committees of 4 and 7. After each step it checks that no two members commit different blocks,
   that no member's votes go back, that no lock is above its member's view, and that a second vote has a durable block.
   On a good network a new block has to come within a bound.
   One run is meant to fail: members 2 to 6 start from an old anchor while 0 and 1, which committed more, are away long
   enough. Without the rule for the order of starts there must be a fork, or else the simulator can't see one.
3. Mutants of every rule above. The simulator or a table must catch each.
4. The hidden lock of AM38: one member holds a lock that nobody else saw. Two views after the network heals, there must
   be a new block.
5. A throwaway fleet of the other clients, which ra first follows without a key.

## Order

1. `member` with proposals, both votes, certificates and commits in good order. *Done.*
2. Timeouts, new views, and `adopt` with its whole table. *Done.*
3. Restarts and failed writes. *Done, but for a member without a record, which needs the reports of others.*
4. Missing blocks: by hash, and ranges. *Done.*
5. Liars, mutants, and an independent review. *Done.* What the review found is below.
6. Reports of other members' views, for one that lost its record (AM43, V14-1). *Done. `ask` asks and answers over the
   network.*
7. The engine in a node, by [NODE_DESIGN.md](NODE_DESIGN.md). The node owes the member this:
   - the hash, the form and the maker's seal of a block are checked before `Arrived`;
   - without a record it starts with `Record::lost`, or with `Record::with_floor` if its operator gives a floor, which is 0
     if its key never signed anything on this genesis block. For that it looks up
     the highest view of all headers and certificates that are on the disk. This finds many mistakes of the operator, and
     not all: a block that was proposed again has the older view in its header, and a Timeout alone leaves no trace outside
     of the record. The operator is still the one who has to know;
   - after a start it gives all blocks that are on the disk, above the last final one, as `Stored`;
   - it limits how many messages each peer may send, and drops a peer whose certificates are forged. The member checks two
     pairings for each copy of a proposal or timeout with another forged certificate, and doesn't know who sent it.

## A member that lost its record

`Record::lost` votes and proposes nothing, and says so to nobody. It gives up views only for itself, and sends no Timeout. It waits for a floor of its
operator, who finds it as `n42` says at `--floor`. Only on a test chain, with `--collect`, the node asks
all other members with a new nonce every two seconds (`profile::report`). Once 2f + 1 of them have answered the same nonce,
`Collection` gives the floor, and the member votes in later views only. The certificates in the reports count at once.
This is the crate `ask`:

- It asks every peer, as no peer has to say which member it is. The key that signed a report decides that. A peer may
  send on what another member said to the same nonce, which is as good.
- It asks no more once it has a floor. Each new round would give a higher one while the chain goes on, and the engine
  waits for a commit above the highest that it got, so it would never come back. A restart begins anew.
- A member tells only what its durable record shows too: nothing while that abstains or has halted, or if the proof
  leads further than the view in it.
- Each peer gets one answer in 0.9 s, over all its connections, and all strangers together get 32. The standard forbids a
  limit that could keep an answer from a member. So the known names of the members' nodes have none in common, and a
  member whose node isn't known by its name counts as a stranger.

- A member reports the certificate that leads furthest, which with tenure 8 isn't always that of the latest view.
- One that has signed in a view to which none of its certificates leads gives no report. That happens after it joined
  others that gave up. The standard has a certificate for that too, of f + 1 timeouts. ra checks it in the reports of
  others, but makes none itself, so that it is silent more often than it has to be.
- One that lost its own record gives no report either, until it has a floor and a certificate that leads there. Else two
  that lost their records one after the other, and a liar, could lead to two votes of the second one in a view: the first says
  that it knows of nothing, although it had given up a view. The standard lets it answer, which is a gap there. The price
  is that two who lost their records at once need their operators when there are four members, and that a new chain has to
  start with `Record::new`, as nobody would answer anybody after `Record::lost`.
- Floor 0 says that the key never signed anything on this genesis block, Timeouts included. A chain whose members only
  waited isn't new any more: with new folders and floor 0 the old timeout certificate still verifies, while its signers
  have forgotten it. If more than f members lost their records, stop: neither new folders nor one floor for all is safe, as the folders
  had the locks, and a floor doesn't replace a lock.
- With four members all three others have to answer. That is the standard's rule, and an operator can give the floor.
- A report has no place for the lock of the member that sends it, which may be higher than what the certificate shows. So
  one who comes back this way may have too low a lock, and counts as faulty until it has a new one. With more than f such
  members and liars together there is a fork, and `trial.sh` checks that it finds one. The next standard will add a field.

## A member that is stuck in a view

Members that got a certificate and went on say nothing more about the old view, and gossip drops a Timeout that it has
seen already. So a member that came back or timed out late asks the others for what led them on (VIEW_CERT_V1, draft 7).
This is `Ways` in the crate `ask`:

- It asks everyone once in the view in which it starts, as soon as the connection is up, and after each own Timeout at 1,
  3 and 7 seconds and then every 8, until it leaves the view. Nobody is asked twice within 1.05 s.
- It answers everyone once a second with `Member::way_out`: the certificate that leads furthest, if that is past the view
  that was asked about. A certificate proves itself, so one that lost its record answers too. What a member keeps back
  because its block is missing doesn't go out here either (ruling 52), but the best of the others does.
- All strangers together get 14 answers a second when there are four members. A member whose node is known by its name
  has its own, so strangers can't take that away. The program gets the names with the addresses.
- An answer counts like the same certificate from gossip, and a false one is a fault of the peer that sent it.

`Deliveries` in the same crate gives a member's own Timeouts to each connected member directly, by AM42's
`/rpc/consensus_msg/1/ssz_snappy`, if gossip would drop them or may do so: those that it sends again, the first since a
start, and those for lower views. A member that connects gets the one for the view of now, as gossip had nobody to give
it to if it was signed before that. One that comes this way goes to the engine like one from gossip. A peer may give one
message of a kind for a view in half a base timeout, 16 in all, and strangers 64 together.

## What the review and the simulator found

None of it was a fork or a second vote. Most of it could stop a chain for good, and each point has a test.

- A restart forgot the certificate that had led to its view. If no other member had that certificate, nobody could leave
  the view before. The record now has the highest timeout certificate and the highest certificate of a block.
- No signature covers the certificate in a proposal, so anyone on the way could put an older one in, and the leader got no
  votes. All that come are kept now, one for each view, and the block's parent decides. The standard only says that a
  repeat never replaces the first one, which isn't enough if the wrong one comes first.
- Members voted for a block that only their memory had. If they all crashed then, a liar could be the only one to have a
  certified block. `Check` now means that the block is stored too. The standard asks for that only before the second vote
  (AM35), so this is a gap there as well.
- A commit reached the record only with the next vote, and a stop whose write failed never did.
- The room for spare blocks was too small for a long range, whose first blocks fell out, so that a member far behind asked
  for the same range forever. A range is now looked at as a whole.
- After a restart a member no longer knew for which blocks it had voted. Their maker could push them out with many others,
  and then be the only one to have a certified block. A stored block now stays until it can't become final any more.
- A crash could lose a commit in the view of the lock, and a range didn't move the view.
- Blocks with false numbers stayed forever, a forged certificate could get into a new view that this member signed, and a
  member could ask to be woken in the past.

The simulator missed them, since its liars kept talking when the network was good again, gave everyone the blocks that were
missing, and never changed what an honest member had sent. They also never sent more blocks than there is room for, and
nobody was away for hundreds of blocks. All of that happens now.

A follower without a key needs none of this but `Decide`, blocks and ranges from the network. It comes with step 4 of
PROFILE1.md, and can be ready before the engine.
