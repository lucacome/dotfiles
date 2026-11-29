#!/bin/bash
# Trust the step-ca SSH CA on this host so user certificates from the CA are
# accepted. No-op once /etc/ssh/ca.pub and sshd_config already match.
#
# The CA public key comes from the repo: home/private_dot_ssh/ca.pub, which is
# ~/.ssh/ca.pub after apply. Get it with:
#   ssh root@<ca-lxc> cat /etc/step-ca/certs/ssh_user_ca_key.pub
set -eufo pipefail

src="$HOME/.ssh/ca.pub"
dst=/etc/ssh/ca.pub

[ -f "$src" ] || exit 0

if [ "$(id -u)" -eq 0 ]; then
	SUDO=
else
	SUDO=sudo
fi

changed=0

if ! cmp -s "$src" "$dst" 2>/dev/null; then
	$SUDO install -m 0644 "$src" "$dst"
	changed=1
fi

if ! grep -q '^TrustedUserCAKeys /etc/ssh/ca.pub' /etc/ssh/sshd_config; then
	printf '\n# ssh CA (step-ca)\nTrustedUserCAKeys /etc/ssh/ca.pub\n' |
		$SUDO tee -a /etc/ssh/sshd_config >/dev/null
	changed=1
fi

if [ "$changed" -eq 1 ]; then
	$SUDO sshd -t
	$SUDO systemctl reload ssh 2>/dev/null || $SUDO systemctl reload sshd
fi
