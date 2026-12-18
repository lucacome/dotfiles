# Machine profiles

How a machine is classified before templates render, so every consumer reads the same classification instead of re-deriving it.

## Language

**Machine profile**:
The classification of one machine — operating system and role — fixed at init and read by every template. Which tools are installed is not part of the profile; templates probe that at render time.
_Avoid_: host type, machine type

**Ephemeral Linux**:
A Linux machine with no durable identity or personal secrets: a container, VM, or codespace that can be recreated at any time.
_Avoid_: dev container (too narrow; includes VMs), ephemeral host

**Debian family**:
A Linux machine whose OS ID is `linux-debian`, `linux-raspbian`, or `linux-ubuntu` — the Debian-lineage IDs this repo recognizes, not every Debian-derived distribution.
_Avoid_: Debian machine (excludes Ubuntu/Raspbian)
