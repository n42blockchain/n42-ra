# HotStuff-2 in the paper and in the code

The paper is Malkhi and Nayak, "Extended Abstract: HotStuff-2", ePrint 2023/397. ra follows Profile 1, which departs from
it in places. `table.sh` checks that each function below is at the line given, and `table.sh fix` corrects the lines.

## Figure 1, the protocol of a view

| Paper | Code |
|---|---|
| (1) Enter a view, once that is on the disk | member/member.rt:951 `enter`, member/member.rt:988 `begin_view` |
| (2) Propose on the highest certified block, with the certificate of the last commit | member/member.rt:2185 `build`, member/member.rt:2201 `built` |
| (3) Take the valid proposal of the leader | member/member.rt:1683 `take_proposal` |
| (3) Vote if its certificate ranks no lower than the lock, or its block extends the lock's | member/member.rt:2110 `may_vote_for`, member/member.rt:2145 `vote_first` |
| (3) Raise the lock to the proposal's certificate | member/member.rt:1314 `adopt`, member/member.rt:1171 `raise` |
| (3) Commit the block with a certificate of the second round, and its ancestors | member/member.rt:2228 `settle`, member/member.rt:2272 `finalize` |
| (4) Form `C_v(B_k)` from 2t+1 votes and send it to all | member/member.rt:1778 `count_vote` |
| (5) Raise the lock to `C_v(B_k)`, then send the second vote | member/member.rt:2167 `vote_second`, member/member.rt:870 `release`, member/member.rt:935 `send_vote` |

## Figure 2, the pacemaker

| Paper | Code |
|---|---|
| (1) Timers | profile/views.rt:141 `deadline`, member/member.rt:1040 `pass_time` |
| (2) After the timer, stop voting in the view; send a wish to enter the next | member/member.rt:1056 `give_up`, member/member.rt:1072 `send_timeout` |
| (2) 2t+1 wishes form a TC | member/member.rt:1113 `count_timeout` |
| (3) Enter on a TC or a certificate | member/member.rt:1365 `take_timeout`, member/member.rt:1334 `enter_after` |

## Lemma 4.1 (safety)

| What the proof uses | Code |
|---|---|
| Two certificates of one view share an honest voter | profile/certificate.rt:105 `quorum`, profile/certificate.rt:174 `quorum_has_signed` |
| An honest member gives one first vote in a view | profile/views.rt:181 `may_vote`, profile/views.rt:198 `vote` |
| The 2t+1 members behind the second certificate of `B` are locked on `B` | member/member.rt:2167 `vote_second`; the lock is durable with the vote, member/member.rt:870 `release` |
| They stay locked on `B` or a descendant | member/member.rt:1171 `raise` |
| They vote for no proposal with a lower certificate that doesn't extend the lock | member/member.rt:2110 `may_vote_for`, member/member.rt:2135 `extends_lock` |

## Where the code departs from the paper

[ENGINE_DESIGN.md](ENGINE_DESIGN.md) compares it with an engine closer to the paper. In short:

- **The leader stays** for its tenure, and a timeout ends its time. It collects the second votes too, and sends `Decide`.
- **A leader after a timeout** proposes on the highest certificate at once, and doesn't wait for the locks of others.
- **No epochs.** Every view that fails ends by its own timeout certificate, from votes sent to everyone.
- **t+1 timeouts make a member give up too,** so that members which entered at different times come together.
- **Timers double** with each group of views that fail, up to a limit.
- **Late second votes** count for the last twelve views, and not for the last four that this leader led (ruling 60, 3). So those of the last four
  stay when a timeout leaps over the rest of its turn. The
  committee of a chain of `n42` never changes, so nothing checks votes across two of them. Whoever adds that has to test it.
- **A commit of another chain** stops the member, however old it is. The engine compares it with the last 256 final blocks, and the
  archive with those before. Not looked at is a commit that comes only as the highest certificate of a Timeout, of a late proposal or of
  a timeout certificate that leads nowhere, below this member's lock. Commits that wait for their blocks are kept until then, and nothing is voted for meanwhile.
- **The record is durable before each signature,** as the paper doesn't treat members that start again.
