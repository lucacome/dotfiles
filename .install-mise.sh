#!/bin/sh
# Compatibility wrapper: existing machine configs still point their
# read-source-state.pre hook here. Delegate to the renamed bootstrap.
exec "$(dirname "$0")/.pre-source-bootstrap.sh" "$@"
