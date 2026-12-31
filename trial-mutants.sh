#!/bin/bash
# trial-mutants.sh [NAME|lines]: takes one rule at a time out of `crates/member`, and checks that its tests or the simulator notice. It
# says which of them did, and in how many worlds. It needs `./build.sh release`. With the NAME of a rule it tries only that one. `trial-mutants.sh lines` only checks that each
# rule is still where this script looks for it, which takes a second and needs no build.
set -euo pipefail
cd "$(dirname "$(realpath "$0")")"
source ./watched.sh "$@"

worlds=${WORLDS:-6000} at_once=${AT_ONCE:-8}
scratch=$(mktemp -d "${TMPDIR:-/tmp}/n42-ra-mutants.XXXXXX"); trap 'rm -rf "$scratch"' EXIT
export RATTLE_SOURCE=${RATTLE_SOURCE:-$(realpath ../rattle/rattle)}

# mutant NAME SED [FILE]
mutant() {
  local there=$scratch/$1.d by= file=${3:-member.rt} members
  mkdir -p "$there/build"; cp -r build.sh watched.sh crates.list crates "$there/"; cp -r build/library-* "$there/build/"
  ln -s "$PWD/testdata" "$there/testdata"
  sed -i -E '/^(prim|crypto|bls|profile|member|trial) /!d' "$there/crates.list"
  sed -i "$2" "$there/crates/member/src/$file"
  [ "$1" = nothing ] || ! cmp -s "crates/member/src/$file" "$there/crates/member/src/$file" || { echo "$1: the rule is no longer where it was"; return 1; }
  "$there/build.sh" release trial > "$scratch/$1.build" 2>&1 || { echo "$1 doesn't compile"; cat "$scratch/$1.build"; return 1; }
  # Some sign for ever without their rule, and would take all memory. Then they fail, and that counts as caught.
  ulimit -v $((4 << 20))
  timeout 120 "$there/build.sh" test member > "$scratch/$1.test" 2>&1 || by+=" tests($(grep -c '^FAILED' "$scratch/$1.test" || true))"
  for members in 4 7; do
    # One that hangs, or takes too long, isn't noticed by that.
    timeout 60 "$there/build/release/trial" 1 "$worlds" $members > "$scratch/$1.$members" 2>&1 || true
    if grep -q '^BROKEN' "$scratch/$1.$members"; then
      by+=" trial-$members($(sed -nE 's/^BROKEN.*world ([0-9]+):.*/\1/p' "$scratch/$1.$members"))"
    elif ! grep -q '^no fork' "$scratch/$1.$members"; then
      by+=$(grep -q panicked "$scratch/$1.$members" && echo " trial-$members(panic)" || true)
    fi
  done
  if [ "$1" = nothing ]; then
    # Else all others would count as caught.
    [ -z "$by" ] || { echo "without any change something fails:$by"; cat "$scratch/$1.test"; return 1; }
    echo "nothing changed, and nothing found"; return
  fi
  [ -n "$by" ] || { echo "$1: MISSED"; return 1; }
  echo "$1: caught by$by"
}

jobs=() bad=0 tried=0 only=${1:-}
start() {
  if [ "$only" = lines ]; then
    local file=crates/member/src/${3:-member.rt}
    { sed "$2" "$file" > "$scratch/line" && ! cmp -s "$scratch/line" "$file"; } || { echo "$1: the rule is no longer where it was"; bad=1; }
    return
  fi
  [ -z "$only" ] || [ "$only" = "$1" ] || return 0
  tried=$((tried + 1))
  while [ "$(jobs -rp | wc -l)" -ge "$at_once" ]; do sleep 0.2; done
  mutant "$@" & jobs+=($!)
}
[ "$only" = lines ] || (mutant nothing '') || exit 1
start no-vote-rule 's/^        is_safe$/        true/'
start any-parent 's/^            if self\.block_of(justify) == block\.link\.parent \&\& /            if /'
start any-header-view 's/^            && self\.config\.schedule\.is_in_order(justify\.view(), block\.link\.view, \*view)$//'
start vote-without-the-parent 's/^            && self\.has_run(&parent)$//'
start vote-before-the-check 's/^        if block\.checked == Progress::Good {$/        if true {/'
start no-second-look 's/if self\.is_in(view) \&\& is_same \&\& self\.may_vote_for() {/if self.is_in(view) {/'
start commit-before-it-ran 's/^        if !self\.has_run(&block) || !matches/        if !matches/'
start no-marks-for-votes 's/self\.record\.marks\.vote(self\.view)/self.record.marks.may_vote(self.view, self.view)/'
start no-marks-for-commits 's/self\.record\.marks\.commit(view)/self.record.marks.may_commit(view, view)/'
start no-marks-for-timeouts 's/^        self\.record\.marks\.give_up(self\.view);$//'
start sign-before-the-record 's/^        self\.after\.push((self\.tickets + 1, then));$/        self.after.push((0, then));/'
start lock-not-in-the-record 's/^                self\.record\.lock = self\.lock\.clone();$//'
start lock-of-a-block-not-here 's/self\.lock\.view() > self\.record\.lock\.view() \&\& self\.has_run.*{$/self.lock.view() > self.record.lock.view() {/'
start two-blocks-in-a-view 's/ || is_taken || / || /'
start commit-anything 's/^            Ancestry::Conflict => {$/            Ancestry::Conflict => { return true;/'
start unchecked-prepared 's/^                } else if self\.proves_itself(&certificate, Phase::Vote) {$/                } else {/'
start unchecked-decide 's/^                } else if self\.proves_itself(&certificate, Phase::Commit) {$/                } else {/'
start first-round-commits 's/self\.proves_itself(&certificate, Phase::Commit) {$/(self.proves_itself(\&certificate, Phase::Commit) || self.proves_itself(\&certificate, Phase::Vote)) {/'
start unchecked-timeout-certificate 's/^        if self\.is_timeout(timeout) {$/        if true {/'
start unchecked-new-view 's/^                    \&\& self\.is_timeout(&timeout)$//'
start unchecked-votes 's/^        let is_signed = is_signed || self\.is_from(voter, .*$/        let is_signed = true;/'
start propose-again-after-a-start 's/ \&\& self\.saved\.may_propose(view) {/ {/'
start no-join 's/^        } else if view == self\.view {$/        } else if false {/'
start no-hold 's/^        let owes = .*$/        let owes = false;/'
start hold-forever 's/^        if (has_given_up \&\& !is_waiting) || /        if /'
start no-lock-from-timeouts 's/^                if highest\.view() > self\.lock\.view() {$/                if false {/'
start no-retry-of-records 's/^                self\.record_again = now\.saturating_add(RETRY);$//'
start no-second-timeout 's/^        if !self\.after\.iter()\.any(|(_, then)| matches!(then, Then::GiveUp { \.\. })) {$/        if false {/'
start no-fetch 's/^        self\.fetch(now, out);$//'
start no-announcement 's/^        if is_start \&\& (self\.saved\.view > 0 .*$/        if false {/'
start timeout-certificate-not-in-the-record 's/^            (None, timeout) => timeout\.clone(),$/            (None, _) => None,/'
start forget-refusals 's/^                        self\.record\.refused\.push(hash);$//'
start vote-for-a-refused-block 's/^            && block\.ran != Progress::Bad$//'
start no-stop-after-a-refusal 's/^            self\.halt(Halt::Refused, .*, out);$//'
start undecided-is-forgotten 's/^            Ancestry::Missing => return false,$/            Ancestry::Missing => return true,/'
start check-before-the-results 's/block\.ran = if has_results { Progress::Good } else { Progress::New };/block.ran = Progress::Good; let _ = has_results;/'
start drop-the-locked-block 's/ \&\& !needed\.contains(hash) {$/ {/'
start no-limit-of-blocks 's/^            if kept\.len() < MOST_SPARE .*$/            if true {/'
start no-ranges 's/^                out\.push(Action::FetchRange .*$//'
start unchecked-range 's/^        if !self\.keys\.is_valid(certificate, Phase::Commit) {$/        if false {/'
start range-moves-nobody 's/^            self\.adopt(certificate, Phase::Commit, certificate\.view(), out);$//'
start forget-stored-blocks 's/^            if block\.is_stored {$/            if false {/'
start any-highest-after-a-start 's/^            let phase = phase_of(&record\.highest);$/            let phase = Some(Phase::Vote);/'
# Three places keep a vote above the floor, and any one of them is enough.
start ignore-the-floor 's/ \&\& marks\.floor < view$//;s/let may_vote = self\.record\.marks\.may_vote/let may_vote = (Marks { floor: 0, ..self.record.marks }).may_vote/;s/{Entry, Schedule, Timers}/{Entry, Marks, Schedule, Timers}/;s/if !self\.record\.marks\.vote(self\.view) {/self.record.marks.voted = self.view; if false {/'
start highest-not-in-the-record 's/^            Some(Entering { lock: Some((lock, _)), \.\. }) if .*$//'
start only-the-first-certificate 's/^            if known\.block != block || is_there || !is_useful {$/            if true {/'
start commits-not-recorded 's/ || self\.record\.committed\.view() > self\.recorded || / || /'
start signs-before-it-noted '/^    fn has_noted/{n;s/.*/        true/}'
start stop-written-once 's/^            } else if now >= self\.record_again {$/            } else if false {/'
start deadlines-in-the-past 's/next\.min(if at > self\.now { at } else { Time::MAX })/next.min(at)/'
start forged-certificate-kept '/Some(phase) => self\.note_commit(\&certificate\.highest, phase, out),/{n;s/.*/                None => {}/}'
start lock-only-by-rank 's/ || self\.extends_lock(block\.link\.hash);$/;/'
start any-number 's/^            let is_right = child\.link\.parent != link\.hash.*$/            let is_right = true;/'
start no-late-evidence 's/^pub const KEPT_VIEWS: u64 = 12;$/const KEPT_VIEWS: u64 = 0;/'
start margin-for-the-leader 's/self\.config\.timers\.proposal_time(parent, now)/self.config.timers.anchor(parent, now)/'
start votes-without-a-floor 's/self\.view) \&\& !self\.record\.abstains;$/self.view);/;s/may_commit(view, view) \&\& !self\.record\.abstains;$/may_commit(view, view);/'
start proposes-without-a-floor 's/ \&\& !self\.record\.abstains \&\& self\.saved/ \&\& self.saved/'
start reports-by-view 's/^            if after > leads_to || .*{$/            if timeout.view > self.lock.view() {/'
start reports-too-little 's/ || self\.record\.abstains || leads_to < signed / || self.record.abstains /'
start reports-below-the-floor 's/\.max(floor)\.max(self\.sealed/.max(self.sealed/' record.rt
start reports-below-its-own-block 's/\.max(self\.sealed\.map_or(0, |(view, _)| view))$//' record.rt
start starts-with-a-damaged-lock 's/^        if !is_halted \&\& !(is_sound(.*$/        if false {/'
start reports-a-damaged-certificate 's/ \&\& self\.phase_of(known)\.is_some() {$/ {/'
start reports-without-a-floor 's/ || self\.record\.abstains || leads_to < signed / || leads_to < signed /'
start reports-a-later-certificate 's/^            if known\.view() < timeout\.view \&\& /            if /'
start reports-no-lock 's/^        for known in \[\&timeout\.highest, \&self\.lock\] {$/        for known in [\&timeout.highest] {/'
start end-below-what-is-known 's/committed > floor\.max(known);$/{ let _ = known; committed > floor };/'
start unnamed-parent 's/^        proposal\.justifies\.iter()\.any(|justify| Some(self\.block_of(justify)) == parent)$/        true/'
start report-ends-the-view 's/saturating_add(is_over as u64)/saturating_add(1)/'
start lock-below-the-last-vote 's/^        if !is_halted \&\& !record\.abstains \&\& record\.lock\.view() < .*$/        if false {/'
start old-commit-is-ignored 's/ || self\.is_foreign(view, \&block);$/;/'
start replaced-commit-is-forgotten '/if self\.is_foreign(view, \&block) {$/s/if .*/if false {/'
start second-votes-beside-a-missing-commit 's/ || !may_commit || self\.undecided()\.is_some() {$/ || !may_commit {/;s/is_placed = self\.undecided()\.is_none() \&\& /is_placed = /'
start two-blocks-of-one-view 's/find(|lock| is_rival(certificate, lock))/find(|_| false)/'
start rival-of-the-next-lock 's/^        \[Some(\&\*self\.lock), next\]\.into_iter/        let _ = next;\n        [Some(\&*self.lock)].into_iter/'
start rivals-in-the-record 's/^        if !is_halted \&\& is_rival(\&record\.highest.*$/        if false {/'
start old-commit-is-not-checked 's/^                } else if self\.proves_itself(&certificate, Phase::Commit) {$/                } else if is_old || self.proves_itself(\&certificate, Phase::Commit) {/'
start votes-of-a-turn-are-lost 's/^pub const KEPT_VIEWS: u64 = 12;$/pub const KEPT_VIEWS: u64 = 4;/'
start votes-beside-a-missing-commit 's/^            \&\& self\.undecided()\.is_none()$//'
start lower-floor 's/^        let mut floor = given\.max(self\.record\.marks\.floor);$/        let mut floor = given;/'
start reports-move-nobody 's/^                self\.adopt(\&certificate, Phase::Vote, certificate\.view()\.saturating_add(is_over.*$/                let _ = is_over;/'
start owes-without-a-floor 's/^\(        let owes = .*\) \&\& !self\.record\.abstains;$/\1;/'
start stored-is-ignored 's/^            block\.is_stored |= is_stored;$/            let _ = block;/'
start ran-is-not-stored '/block\.ran = block\.progress/{n;s/.*//}'
start range-from-anywhere 's/^        if !starts_right || /        if /'
start lock-of-another-chain 's/^            if let (true, Ancestry::Conflict) = (is_last, .*$/            if false {/'
start old-commit-in-a-timeout 's/^        if self\.is_foreign(certificate\.view(), .*$/        if false {/'
# Two rules stop this: that one, and that nothing is signed there before the record of the halt is on the disk.
start help-in-the-step-of-a-halt '/^                \/\/ A member that has just halted signs nothing more/,/^                }/d; s/ || !self\.has_noted() || view\.saturating_add(MOST_BEHIND)/ || view.saturating_add(MOST_BEHIND)/'
start own-key-in-a-certificate 's/joined\.has(me)) \&\& view > /joined.has(me) \&\& view == 0) \&\& view > /'
start own-key-in-a-message 's/^        self\.hear_message(\&message, out);$//'
start own-key-heard-twice 's/^        if !self\.record\.abstains \&\& (self\.record\.is_counted ||/        if !self.record.abstains \&\& (false ||/'
start own-key-heard-without-a-floor 's/ || self\.record\.marks\.floor == 0) {$/) {/'
start reports-end-a-wait-for-the-own-key 's/|floor| !self\.record\.has_heard || is_later(floor)/|_| true/'
start forks-shown-by-headers 's/^        if let Some(proofs) = self\.fork() {$/        if let Some(proofs) = None {/'
start commit-of-a-range-told-late 's/^        self\.tell(certificate);$//'
start two-commits-of-one-view 's/^            if let Some(told) = self\.told\.values().*$/            if let Some(told) = None {/'
start start-on-any-chain 's/^        if !is_halted \&\& (.*$/        if false {/'
for job in "${jobs[@]}"; do wait "$job" || bad=1; done
[ $bad = 0 ] || { echo "MUTANTS FAILED: something was missed" >&2; exit 1; }
[ "$only" = lines ] || [ $tried -gt 0 ] || { echo "there is no mutant $only" >&2; exit 1; }
[ "$only" = lines ] && echo "each rule is where its mutant looks" || echo "all mutants caught"
