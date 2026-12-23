# HotStuff-2 in the paper and in the code

The paper is Malkhi and Nayak, "Extended Abstract: HotStuff-2", ePrint 2023/397. ra follows Profile 1, which departs from
it in places. `table.sh` checks that each function below is at the line given, and `table.sh fix` corrects the lines.

## Figure 1, the protocol of a view

| Paper | Code |
|---|---|
| (1) Enter a view, once that is on the disk | member/member.rt:869 `enter`, member/member.rt:906 `begin_view` |
| (2) Propose on the highest certified block, with the certificate of the last commit | member/member.rt:1945 `build`, member/member.rt:1960 `built` |
| (3) Take the valid proposal of the leader | member/member.rt:1427 `take_proposal` |
| (3) Vote if its certificate ranks no lower than the lock, or its block extends the lock's | member/member.rt:1872 `may_vote_for`, member/member.rt:1905 `vote_first` |
| (3) Raise the lock to the proposal's certificate | member/member.rt:1106 `adopt`, member/member.rt:1088 `raise` |
| (3) Commit the block with a certificate of the second round, and its ancestors | member/member.rt:1986 `settle`, member/member.rt:1998 `finalize` |
| (4) Form `C_v(B_k)` from 2t+1 votes and send it to all | member/member.rt:1516 `count_vote` |
| (5) Raise the lock to `C_v(B_k)`, then send the second vote | member/member.rt:1927 `vote_second`, member/member.rt:795 `release`, member/member.rt:854 `send_vote` |

## Figure 2, the pacemaker

| Paper | Code |
|---|---|
| (1) Timers | profile/views.rt:141 `deadline`, member/member.rt:957 `pass_time` |
| (2) After the timer, stop voting in the view; send a wish to enter the next | member/member.rt:973 `give_up`, member/member.rt:989 `send_timeout` |
| (2) 2t+1 wishes form a TC | member/member.rt:1030 `count_timeout` |
| (3) Enter on a TC or a certificate | member/member.rt:1154 `take_timeout`, member/member.rt:1123 `enter_after` |

## Lemma 4.1 (safety)

| What the proof uses | Code |
|---|---|
| Two certificates of one view share an honest voter | profile/certificate.rt:60 `quorum`, profile/certificate.rt:120 `quorum_has_signed` |
| An honest member gives one first vote in a view | profile/views.rt:181 `may_vote`, profile/views.rt:198 `vote` |
| The 2t+1 members behind the second certificate of `B` are locked on `B` | member/member.rt:1927 `vote_second`; the lock is durable with the vote, member/member.rt:795 `release` |
| They stay locked on `B` or a descendant | member/member.rt:1088 `raise` |
| They vote for no proposal with a lower certificate that doesn't extend the lock | member/member.rt:1872 `may_vote_for`, member/member.rt:1895 `extends_lock` |

## Where the code departs from the paper

[ENGINE_DESIGN.md](ENGINE_DESIGN.md) compares it with an engine closer to the paper. In short:

- **The leader stays** for its tenure, and a timeout ends its time. It collects the second votes too, and sends `Decide`.
- **A leader after a timeout** proposes on the highest certificate at once, and doesn't wait for the locks of others.
- **No epochs.** Every view that fails ends by its own timeout certificate, from votes sent to everyone.
- **t+1 timeouts make a member give up too,** so that members which entered at different times come together.
- **Timers double** with each group of views that fail, up to a limit.
- **The record is durable before each signature,** as the paper doesn't treat members that start again.
