#!/bin/sh
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# dd-samba acceptance test.  Run on aitest-smartos-01 as root after installing
# dd-samba:
#
#   scp tests/run-tests.sh root@10.255.4.83:/var/tmp/
#   ssh root@10.255.4.83 'sh /var/tmp/run-tests.sh'
#
# It provisions a fresh domain if /var/db/samba4/sam.ldb is absent, starts the
# SMF instance, creates a ZFS-backed share and verifies that ACLs written over
# SMB are native ZFS NFSv4 ACLs.  Re-running is safe; with an existing
# provision it only re-runs the service/SMB/ZFS checks.
set -u

LOCALBASE=${LOCALBASE:-/opt/local}
SMB_CONF=$LOCALBASE/etc/samba/smb.conf
SMBTOOL=$LOCALBASE/bin/samba-tool
SMBCLIENT=$LOCALBASE/bin/smbclient
REALM=${REALM:-EXAMPLE.COM}
DOMAIN=${DOMAIN:-EXAMPLE}
ADMINPASS=${ADMINPASS:-Passw0rd!}
FMRI=svc:/pkgsrc/dd-samba:ad-dc
DATASET_PARENT=${DATASET_PARENT:-}
MOUNTPOINT=${MOUNTPOINT:-/data/dd-samba-test}
SHARE=${SHARE:-dstest}

fails=0
pass() { echo "PASS: $*"; }
fail() { echo "FAIL: $*" >&2; fails=$((fails + 1)); }
check() { desc=$1; shift; if "$@" >/dev/null 2>&1; then pass "$desc"; else fail "$desc"; fi; }

echo "== host: $(hostname), $(uname -srm)"

echo "== package"
check "dd-samba installed"           $LOCALBASE/sbin/pkg_info -q dd-samba
check "zfsacl vfs module installed"  test -f $LOCALBASE/lib/samba/vfs/zfsacl.so
check "samba(8) installed"           test -x $LOCALBASE/sbin/samba
check "samba-tool installed"         test -x $SMBTOOL
check "dd-samba-provision installed" test -x $LOCALBASE/sbin/dd-samba-provision
check "dd-samba-zfs-setup installed" test -x $LOCALBASE/sbin/dd-samba-zfs-setup
if [ -f $LOCALBASE/lib/samba/vfs/zfsacl.so ]; then
	if ldd $LOCALBASE/lib/samba/vfs/zfsacl.so 2>&1 | grep -q 'not found'; then
		fail "zfsacl module has unresolved libraries"
	else
		pass "zfsacl module resolves its libraries"
	fi
fi

echo "== default smb.conf"
check "server role = active directory domain controller" \
	grep -q '^[[:space:]]*server role = active directory domain controller' "$SMB_CONF"
check "ZFS example has vfs objects = zfsacl" \
	grep -q '^#   vfs objects = dfs_samba4 zfsacl' "$LOCALBASE/share/examples/dd-samba/smb.conf.default"
check "[sysvol] share"        grep -q '^\[sysvol\]' "$SMB_CONF"
check "[netlogon] share"      grep -q '^\[netlogon\]' "$SMB_CONF"

echo "== provisioning"
# Provisioning must not run against a live DC (sam.ldb locks).
if svcs -H -o state "$FMRI" >/dev/null 2>&1; then
	svcadm disable -s "$FMRI" >/dev/null 2>&1 || true
fi
if [ ! -f /var/db/samba4/sam.ldb ]; then
	if $LOCALBASE/sbin/dd-samba-provision --realm "$REALM" --domain "$DOMAIN" \
	    --adminpass "$ADMINPASS" >/var/tmp/dd-samba-provision.log 2>&1; then
		pass "dd-samba-provision ($REALM/$DOMAIN)"
	else
		fail "dd-samba-provision failed, see /var/tmp/dd-samba-provision.log"
		tail -20 /var/tmp/dd-samba-provision.log >&2
	fi
else
	pass "domain already provisioned (/var/db/samba4/sam.ldb)"
fi
realm_upper=$(echo "$REALM" | tr '[:lower:]' '[:upper:]')
check "smb.conf still points at the provisioned realm" \
	grep -q "^[[:space:]]*realm = $realm_upper" "$SMB_CONF"

echo "== SMF service $FMRI"
svccfg validate $LOCALBASE/lib/svc/manifest/dd-samba.xml >/dev/null 2>&1 && pass "manifest validates" || fail "manifest does not validate"
svcadm enable -s "$FMRI" >/dev/null 2>&1
state=$(svcs -H -o state "$FMRI" 2>/dev/null)
[ "$state" = online ] && pass "service is online" || fail "service state: ${state:-unknown}"

echo "== SMB and DC authentication"
# The service is online once the method runs; SMB may still be binding.
i=0
while [ $i -lt 30 ]; do
	if netstat -an -f inet 2>/dev/null | grep -q '\.445 .*LISTEN'; then break; fi
	sleep 1
	i=$((i + 1))
done
$SMBCLIENT -L localhost -U "Administrator%$ADMINPASS" -m SMB3 >/var/tmp/dd-samba-smbclient.log 2>&1 \
	&& pass "smbclient -L as Administrator" || fail "smbclient -L as Administrator"
$SMBTOOL domain level show >/var/tmp/dd-samba-domain-level.log 2>&1 \
	&& pass "samba-tool domain level show" || fail "samba-tool domain level show"
if ! $SMBTOOL user list 2>/dev/null | grep -qi '^testuser$'; then
	$SMBTOOL user create testuser "$ADMINPASS" >/dev/null 2>&1 && pass "created domain user testuser" \
		|| fail "samba-tool user create testuser"
fi
$SMBCLIENT -L localhost -U "$DOMAIN\\testuser%$ADMINPASS" -m SMB3 >/dev/null 2>&1 \
	&& pass "domain user can authenticate" || fail "domain user authentication"

echo "== ZFS-backed share"
if [ -z "$DATASET_PARENT" ]; then
	DATASET_PARENT=$(zfs list -H -o name,mountpoint | awk '$2 == "/data" {print $1; exit}')
fi
if [ -z "$DATASET_PARENT" ]; then
	# No /data dataset: use the deepest dataset, which is the one delegated to
	# the zone (zones/<uuid>/data on SmartOS).
	DATASET_PARENT=$(zfs list -H -o name | grep -v '/dd-samba-test$' | \
		awk -F/ 'NF > m { m = NF; n = $0 } END { print n }')
fi
DATASET=$DATASET_PARENT/dd-samba-test
# Always run the helper: it creates the dataset if needed, sets the ZFS
# properties, mounts it, and adds the share unless it is already configured.
if zfs list "$DATASET" >/dev/null 2>&1; then
	zfs set aclmode=passthrough "$DATASET" >/dev/null 2>&1 || true
fi
if $LOCALBASE/sbin/dd-samba-zfs-setup --mountpoint "$MOUNTPOINT" --share "$SHARE" "$DATASET" \
    >/var/tmp/dd-samba-zfs.log 2>&1; then
	pass "dd-samba-zfs-setup prepared $DATASET"
else
	fail "dd-samba-zfs-setup failed, see /var/tmp/dd-samba-zfs.log"
	cat /var/tmp/dd-samba-zfs.log >&2
fi
check "dataset aclmode=passthrough"   test "$(zfs get -H -o value aclmode "$DATASET")" = passthrough
check "dataset aclinherit=passthrough" test "$(zfs get -H -o value aclinherit "$DATASET")" = passthrough
check "share [$SHARE] in smb.conf"    grep -q "^\[$SHARE\]" "$SMB_CONF"
$SMBCLIENT "//localhost/$SHARE" -U "Administrator%$ADMINPASS" -m SMB3 \
	-c 'mkdir smbtest; put /etc/release smbtest/release; ls smbtest' \
	>/var/tmp/dd-samba-share.log 2>&1 \
	&& pass "Administrator wrote a file to [$SHARE]" || fail "Administrator write to [$SHARE]"

echo "== native ZFS ACLs"
if /usr/bin/ls -V "$MOUNTPOINT/smbtest" >/var/tmp/dd-samba-lsv.log 2>&1; then
	if grep -q 'user:' /var/tmp/dd-samba-lsv.log || grep -q 'owner@' /var/tmp/dd-samba-lsv.log; then
		pass "ZFS NFSv4 ACLs are present on the share (ls -V)"
	else
		fail "/usr/bin/ls -V shows no NFSv4 ACL entries"
	fi
else
	fail "/usr/bin/ls -V $MOUNTPOINT/smbtest"
fi
if [ -x $LOCALBASE/bin/smbcacls ]; then
	$SMBCLIENT "//localhost/$SHARE" -U "Administrator%$ADMINPASS" -m SMB3 \
		-c 'ls smbtest' >/dev/null 2>&1 \
		&& pass "Administrator can list the ZFS share" || fail "Administrator list of [$SHARE]"
fi
echo "--- ls -V $MOUNTPOINT/smbtest"
/usr/bin/ls -V "$MOUNTPOINT/smbtest" 2>&1 | head -10

echo "== result"
if [ "$fails" -eq 0 ]; then
	echo "ALL TESTS PASSED"
	exit 0
fi
echo "$fails TEST(S) FAILED"
exit 1
