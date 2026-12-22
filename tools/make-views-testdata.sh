#!/bin/bash
# make-views-testdata.sh N42_RS COMMIT: flattens the vectors of N42's shared standard, Profile 1, for the order of views,
# the timers and the votes, from n42-rs at a commit. All numbers are decimal. Each line begins with its kind:
#   leader MEMBERS TENURE VIEW LEADER             epoch LENGTH VIEW EPOCH IS_FIRST          after TENURE EPOCH_LENGTH VIEW NEXT
#   sequence MEMBERS TENURE EPOCH_LENGTH          step EVENT VIEW LEADER NEXT NEXT_LEADER, of the sequence above
#   backoff MEMBERS BASE MOST COUNT TIMEOUT       wait MEMBERS TENURE EPOCH_LENGTH BASE MOST VIEW LEADER COUNT TIMEOUT EVENT NEXT
#   effective BASE MOST BASE MOST                 again BASE NOW DEADLINE
#   entry INTERVAL BASE MOST MEMBERS PARENT NOW COUNT ANCHOR TIMEOUT DEADLINE        restart INTERVAL BASE PARENT NOW DEADLINE
#   vote KIND VOTED COMMITTED TIMED_OUT CURRENT VIEW IS_ALLOWED                      justify VIEW JUSTIFY IS_ALLOWED
#   merge, with VOTED COMMITTED TIMED_OUT three times: two inputs and the result
#   start VIEW LOCK COMMITTED ENTERED VOTED COMMITTED TIMED_OUT LOCK_HOLDS COMMITTED_HOLDS NEW_VIEW|-
set -euo pipefail
cd "$(dirname "$(realpath "$0")")/../testdata"
from() { git -C "$1" show "$2:crates/n42/h2-consensus/testdata/profile1/$3"; }
line='def line: map(tostring) | join(" "); def marks: .last_voted_view, .last_commit_voted_view, .timeout_view;'
{
  from "$1" "$2" gov5/V7/leader_schedule.json | jq -r "$line"'
    (.leaderSchedule[] | .n as $n | .tenure as $t | .views[] | ["leader", $n, $t, .view, .leader] | line),
    (.epochs[] | ["epoch", .epochLength, .view, .epoch, .isBoundary] | line),
    (.viewAfterTC[] | select(.active) | ["after", .tenure, .epochLength, .tcView, .result] | line),
    (.sequences[] | (["sequence", .n, .tenure, .epochLength] | line),
      (.steps[] | ["step", .event, .view, .leaderOfView, .nextView, .nextLeader] | line))'
  from "$1" "$2" gov5/AM33/timeout_backoff.json | jq -r "$line"'
    (.timeouts[] | . as $t | .timeoutMsByC | to_entries[] | ["backoff", $t.n, $t.baseTimeoutMs, $t.maxTimeoutMs, .key, .value] | line),
    (.runs[] | . as $r | .steps[] | ["wait", $r.n, $r.tenure, $r.epochLength, $r.baseTimeoutMs, $r.maxTimeoutMs,
      .view, .leader, .c, .timeoutMs, .event, .nextView] | line)'
  from "$1" "$2" AM46/vectors.json | jq -r "$line"'
    .constants as $all |
    (.derivation[] | ["effective", .baseTimeoutMs, .maxTimeoutMs, .effectiveBaseMs, .effectiveMaxMs] | line),
    (.unanchoredArms[] | ["again", $all.baseTimeoutMs, .nowMs, .deadlineMs] | line),
    (.anchorRows[] | ["entry", .blockIntervalMs, $all.baseTimeoutMs, $all.maxTimeoutMs, $all.n, .parentTime, .entryMs, .c,
      .anchorMs, .timeoutMs, .am46aDeadlineMs] | line),
    (.am46a.rows[] | ["entry", .blockIntervalMs, .baseTimeoutMs, .maxTimeoutMs, .n, .parentTime, .entryMs, .c, .anchorMs,
      .timeoutMs, .deadlineMs] | line),
    (.am46a.restart[] | ["restart", .blockIntervalMs, .baseTimeoutMs, .parentTime, .restartMs, .deadlineMs] | line)'
  from "$1" "$2" AM48/vote_order.json | jq -r "$line"'
    (.sign_rows[] | ["vote", .incoming.kind, (.watermarks | marks), .node_view, .incoming.view, .signs] | line),
    (.restart_rows[] | ["start", .persisted_view, .lock_view, .committed_view, .entry_view, (.watermarks | marks),
      .lock_verifies != false, .committed_verifies != false, .restart_view // "-"] | line),
    (.merge_rows[] | select(.a.last_voted_view) | ["merge", (.a, .b, .result | marks)] | line)'
  from "$1" "$2" AM36/proposal_justify_view.json | jq -r "$line"'
    .rows[] | ["justify", .proposalView, .justifyView, .expected != "rejected"] | line'
} > profile-views.txt
