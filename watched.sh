#!/bin/bash
# To be sourced by a script, with its arguments: runs that script again below a watcher, which ends it within seconds
# when another client starts to measure.

SLOT=${SLOT_LOCK:-/data/n42-build/perf/SLOT.lock}

# Any lock stops us, whatever it says. An earlier version looked for the word BUILD in it to go on in a build turn, and
# took a path with `n42-build` in the lock of a measurement for that.
measuring() { [ -e "$SLOT" ]; }

# The work runs in a session of its own, which ends within seconds of a lock.
# Its process group would not do: `timeout` puts each test in another group.
if [ -z "${N42_RA_WATCHED:-}" ]; then
  if measuring; then echo "stopped: $SLOT is held" >&2; exit 75; fi
  N42_RA_WATCHED=1 setsid "$0" "$@" &
  work=$!
  stop() { pkill -TERM -s "$work" || true; sleep 2; pkill -KILL -s "$work" || true; }
  trap 'stop; exit 130' INT TERM
  while kill -0 "$work" 2> /dev/null; do
    if measuring; then stop; echo "stopped: $SLOT was taken; this run is not a result" >&2; exit 75; fi
    sleep 0.2
  done
  status=0; wait "$work" || status=$?
  exit "$status"
fi
