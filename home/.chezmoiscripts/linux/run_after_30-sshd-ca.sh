#!/bin/bash
# Trust the step-ca SSH CA on this host so user certificates are accepted, and
# map local accounts to the certificate principal.
#
# Never fails the chezmoi apply: every step reports a problem and continues.
# Re-run by applying again once the problem is fixed.
#
# The CA public key comes from the repo: home/private_dot_ssh/ca.pub, which is
# ~/.ssh/ca.pub after apply. Get it with:
#   ssh root@<ca-lxc> cat /etc/step-ca/certs/ssh_user_ca_key.pub
set -uo pipefail

src="$HOME/.ssh/ca.pub"
dst=/etc/ssh/ca.pub
auth_dir=/etc/ssh/auth_principals
principal=luca

warn() { echo "sshd-ca: $*" >&2; }

[ -f "$src" ] || exit 0

if [ "$(id -u)" -eq 0 ]; then
	SUDO=
else
	SUDO=sudo
fi

changed=0

if ! cmp -s "$src" "$dst" 2>/dev/null; then
	if $SUDO install -m 0644 "$src" "$dst"; then
		changed=1
	else
		warn "could not install $dst (no sudo?)"
	fi
fi

add_line() {
	if grep -q "^$1" /etc/ssh/sshd_config; then
		return 0
	fi
	if printf '\n%s\n' "$1" | $SUDO tee -a /etc/ssh/sshd_config >/dev/null; then
		changed=1
	else
		warn "could not update /etc/ssh/sshd_config"
		return 1
	fi
}

add_line 'TrustedUserCAKeys /etc/ssh/ca.pub'
add_line 'AuthorizedPrincipalsFile /etc/ssh/auth_principals/%u'

if [ -d "$auth_dir" ] || $SUDO install -d -m 0755 "$auth_dir"; then
	while read -r u; do
		[ -n "$u" ] || continue
		[ "$(cat "$auth_dir/$u" 2>/dev/null)" = "$principal" ] && continue
		if printf '%s\n' "$principal" | $SUDO tee "$auth_dir/$u" >/dev/null; then
			$SUDO chmod 0644 "$auth_dir/$u" || true
			changed=1
		else
			warn "could not write $auth_dir/$u"
		fi
	done <<EOF
$(awk -F: '($3 == 0 || $3 >= 1000) && $7 !~ /(nologin|false)$/ { print $1 }' /etc/passwd)
EOF
else
	warn "could not create $auth_dir"
fi

if [ "$changed" -eq 0 ]; then
	exit 0
fi

if ! $SUDO sshd -t; then
	warn "sshd -t failed; config left in place but not reloaded"
	exit 0
fi

if systemctl is-active --quiet ssh.socket 2>/dev/null; then
	warn "sshd is socket-activated; the new config applies on the next connection"
elif systemctl is-active --quiet ssh 2>/dev/null; then
	$SUDO systemctl reload ssh || warn "could not reload ssh; check: systemctl status ssh"
elif systemctl is-active --quiet sshd 2>/dev/null; then
	$SUDO systemctl reload sshd || warn "could not reload sshd; check: systemctl status sshd"
else
	warn "sshd is not running; the config applies when it starts"
fi

exit 0
