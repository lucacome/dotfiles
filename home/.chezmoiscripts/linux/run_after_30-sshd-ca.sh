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

if ! grep -q '^AuthorizedPrincipalsFile /etc/ssh/auth_principals/%u' /etc/ssh/sshd_config; then
	printf '\nAuthorizedPrincipalsFile /etc/ssh/auth_principals/%%u\n' |
		$SUDO tee -a /etc/ssh/sshd_config >/dev/null
	changed=1
fi

# Any human account may be entered by a cert carrying this principal. Without
# this, sshd only accepts certificates whose principal equals the login name.
principal=luca
auth_dir=/etc/ssh/auth_principals

[ -d "$auth_dir" ] || $SUDO install -d -m 0755 "$auth_dir"
while read -r u; do
	[ -n "$u" ] || continue
	if [ "$(cat "$auth_dir/$u" 2>/dev/null)" != "$principal" ]; then
		printf '%s\n' "$principal" | $SUDO tee "$auth_dir/$u" >/dev/null
		$SUDO chmod 0644 "$auth_dir/$u"
		changed=1
	fi
done <<EOF
$(awk -F: '$3 >= 1000 && $7 !~ /(nologin|false)$/ { print $1 }' /etc/passwd)
EOF

if [ "$changed" -eq 1 ]; then
	$SUDO sshd -t
	if systemctl is-active --quiet ssh 2>/dev/null; then
		$SUDO systemctl reload ssh || $SUDO systemctl restart ssh
	elif systemctl is-active --quiet sshd 2>/dev/null; then
		$SUDO systemctl reload sshd || $SUDO systemctl restart sshd
	elif systemctl is-active --quiet ssh.socket 2>/dev/null; then
		echo "sshd is socket-activated; the new config applies on the next connection" >&2
	else
		echo "sshd is not running; the config applies when it starts" >&2
	fi
fi
