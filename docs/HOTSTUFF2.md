# HotStuff-2 in the paper and in the code

The paper is Malkhi and Nayak, "Extended Abstract: HotStuff-2", ePrint 2023/397. `table.sh` checks that each function
below is at the line given, and `table.sh fix` corrects the lines.

## Figure 1, the protocol of a view

| Paper | Code |
|---|---|
| (1) Enter, leader: propose at once with `C_{v-1}(C_{v-1}(B))`, else wait `P_pc + Δ` | consensus/engine.rt:307 `begin_view`, consensus/engine.rt:341 `knows_highest_lock` |
| (1) Enter, party: send the locked certificate to the leader | consensus/engine.rt:307 `begin_view` |
| (2) Propose `B_k` on the highest certified block, with the highest double certificate | consensus/engine.rt:729 `build`, consensus/engine.rt:750 `built`, consensus/engine.rt:768 `send_proposal` |
| (3) Take the first valid proposal of the leader | consensus/engine.rt:485 `receive_proposal`, consensus/engine.rt:543 `consider_proposal` |
| (3) Vote if its certificate ranks no lower than the lock | consensus/engine.rt:564 `may_vote_first`, consensus/engine.rt:568 `checked` |
| (3) Raise the lock to the proposal's certificate | consensus/engine.rt:432 `learn_lock` |
| (3) Commit the double-certified block and its ancestors | consensus/engine.rt:408 `learn`, consensus/engine.rt:798 `commit_to` |
| (4) Form `C_v(B_k)` from 2t+1 votes and send it to all | consensus/engine.rt:643 `count` |
| (5) Raise the lock to `C_v(B_k)`, then send vote2 to the leader of v+1 | consensus/engine.rt:584 `vote_second`, consensus/engine.rt:696 `signed` |

## Figure 2, the pacemaker

| Paper | Code |
|---|---|
| (1) Timers | consensus/engine.rt:347 `view_length` |
| (2) After the timer, stop voting in the view; send a wish to enter the next | consensus/engine.rt:394 `time_out` |
| (2) 2t+1 wishes form a TC | consensus/engine.rt:643 `count` |
| (3) Enter on a TC or a double certificate | consensus/engine.rt:293 `proven_view`, consensus/engine.rt:354 `advance` |

## Lemma 4.1 (safety)

| What the proof uses | Code |
|---|---|
| Two certificates of one view share an honest voter | consensus/certificate.rt:28 `quorum`, consensus/certificate.rt:59 `is_valid` |
| An honest member gives one first-phase vote in a view | store/journal.rt:179 `is_allowed` |
| A signature fits one chain, kind, view and block | store/signer.rt:11 `vote_message` |
| The 2t+1 members behind `C_v(C_v(B))` are locked on `B` when view v ends | consensus/engine.rt:584 `vote_second`; the lock is durable with the vote, store/journal.rt:272 `raise_and_record` |
| They stay locked on `B` or a descendant | consensus/engine.rt:432 `learn_lock` |
| They vote for no proposal with a lower certificate, in any later view | consensus/engine.rt:564 `may_vote_first`, store/journal.rt:179 `is_allowed` |

## Where the code departs from the paper, and why

- **A certificate is a list of signatures,** not a threshold signature, since Ed25519 has none. Messages are O(n) in size.
- **No epochs.** Every view that fails ends by its own timeout certificate, from votes sent to everyone. It costs O(n²)
  messages for each failed view, where the paper's pacemaker needs that for t+1 views. With at most 31 members this is
  cheap, and simpler. Views that succeed stay linear.
- **`P_pc` is Δ** and not 2Δ, since whoever enters by a timeout certificate sends it to everyone.
- **t+1 timeouts make a member give up too,** so that members which entered at different times come together.
- **A certificate leads into its own view,** as a quorum voted there.
- **Timers double** with each view in a row that fails, up to a limit, because the real Δ is unknown.
- **A block's hash covers its view,** so a certificate must be from the view in which its block was proposed.
- **A member doesn't vote below its last commit,** even if it never saw that block's certificate.
- **The note is durable with each vote,** as the paper doesn't treat members that start again. Between votes a member may
  forget a higher lock, which is safe: only a second-phase vote promises a lock, and it stores it.
- **Votes only go forward,** by view and then by kind, for the same reason: nothing in memory outlasts a crash.

If the leader of the next view is down, nobody forms the second certificate. Then the view ends by a timeout, and its
block is committed with a later one. That is as in the paper.

## Liveness

Once the network is good, an honest member commits a new block within 2n views. In any n views there are two honest
leaders in a row, which is what a commit takes; the other n are for members to come together, and for the timers to grow
to the real delay. The simulator enforces this, with real delays of up to 12 times the configured one.

A member may give a second vote for a block that it does not have. A quorum gave the first vote, so at least t+1 honest
members have the block and can hand it on.

What no test shows: that the leader's wait for the locks of others is needed. Without it the simulator still sees new
blocks within the bound.
