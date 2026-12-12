# Machine profiles

How a machine is classified before templates render, so every consumer reads the same classification instead of re-deriving it.

## Language

**Machine profile**:
The classification of one machine — operating system, role, and tool availability — computed once and read by every template.
_Avoid_: host type, machine type

**Ephemeral Linux**:
A Linux machine with no durable identity or personal secrets: a container, VM, or codespace that can be recreated at any time.
_Avoid_: dev container (too narrow; includes VMs), ephemeral host

**Debian family**:
A Linux machine whose OS ID is in the Debian lineage (Debian, Raspbian, Ubuntu), as opposed to other Linux distributions.
_Avoid_: Debian machine (excludes Ubuntu/Raspbian)
