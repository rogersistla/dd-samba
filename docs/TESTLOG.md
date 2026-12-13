# dd-samba test log

Host: `aitest-smartos-01` (root@10.255.4.83), SmartOS pkgsrc zone,
`SunOS 5.11 joyent_20261207T202507Z i86pc`.
Build host: `ai-pkgbuild-lts-01` (root@10.255.4.84), same release, pkgsrc at
`/opt/pkgsrc`.

## 2026-12-11: final build `dd-samba-4.21.9nb3`

Built with `packaging/build-package.sh` (pkgsrc package `dipdap/dd-samba`,
Samba 4.21.9, options `acl winbind`, `--with-shared-modules=vfs_zfsacl`),
signed with the DDREPO key and published to
`https://ddrepo.dipdap.org/public/ddpkg/All` as
`dd-samba-4.21.9nb3.tgz` (signed content; pkgin's explicitly versioned
install resolves to `<PKGNAME>.tgz`, so the `-signed` suffix must not be the
published name).  The patched `gnutls-3.8.11nb2.tgz` was published under the canonical name on
both repository hosts.  Note that the regular SmartOS/OmniOS packages are
served by `repo.dipdap.org` (10.255.4.93); `ddrepo.dipdap.org` (10.255.4.33)
holds the DDPKG repository and almost no `/pub` packages, so a client whose
SmartOS line points at ddrepo does not see gnutls nb2 (ADS hit this and then
`pkg_add` failed with `no pkg found for 'gnutls>=3.8.11nb2'`).

| Artifact | SHA-256 |
|---|---|
| `dd-samba-4.21.9nb3.tgz` (unsigned build output) | `2c0e429e9be65fc19bb0af1290dd2c733e815951aba8440f29b802a30b1735ae` |
| `dd-samba-4.21.9nb3-signed.tgz` (published as `dd-samba-4.21.9nb3.tgz`) | `bde2c4cf35fcda752995aedb2572543f30ffef11c2078706e8c6ab82ec135be0` |
| `gnutls-3.8.11nb2.tgz` (illumos fix) | `e9a52a246cfc9ac7300db2278189a576bcdee12b89f33a0a74ec19f6f3ba1798` |
| `gnutls-3.8.11nb2-signed.tgz` | `a5b902a68ab7dd011351de715df418313bfb3a367c7ba701c8e192ef04e1a203` |

Install on aitest: `pkg_add -U dd-samba-4.21.9nb3-signed.tgz`,
`pkg_add -U gnutls-3.8.11nb2-signed.tgz`.

`unbound` was stopped for the run because Samba's internal DNS needs TCP/UDP
53 on 127.0.0.1 and the zone IP.  It was restarted afterwards and the DC
service was stopped again, so aitest-smartos-01 keeps its resolver.  Both can
be up at once (Samba binds the wildcard `*.53`, unbound the specific
addresses), but then the DC's DNS is shadowed; a real DC zone must not run
unbound on port 53.

## Acceptance run

`tests/run-tests.sh` (fresh `/var/db/samba4`, realm EXAMPLE.COM, domain
EXAMPLE, Administrator password `Passw0rd!`):

```
PASS: dd-samba installed
PASS: zfsacl vfs module installed
PASS: samba(8) installed
PASS: samba-tool installed
PASS: dd-samba-provision installed
PASS: dd-samba-zfs-setup installed
PASS: zfsacl module resolves its libraries
PASS: server role = active directory domain controller
PASS: ZFS example has vfs objects = zfsacl
PASS: [sysvol] share
PASS: [netlogon] share
PASS: dd-samba-provision (EXAMPLE.COM/EXAMPLE)
PASS: smb.conf still points at the provisioned realm
PASS: manifest validates
PASS: service is online
PASS: smbclient -L as Administrator
PASS: samba-tool domain level show
PASS: created domain user testuser
PASS: domain user can authenticate
PASS: dd-samba-zfs-setup prepared zones/<uuid>/data/dd-samba-test
PASS: dataset aclmode=passthrough
PASS: dataset aclinherit=passthrough
PASS: share [dstest] in smb.conf
PASS: Administrator wrote a file to [dstest]
PASS: ZFS NFSv4 ACLs are present on the share (ls -V)
PASS: Administrator can list the ZFS share
ALL TESTS PASSED
```

`ls -V /data/dd-samba-test/smbtest` after the SMB write:

```
-rw-r--r--   1 root     other        395 Dec 11 03:36 release
                 owner@:rw-p--aARWcCos:-------:allow
                 group@:r-----a-R-c--s:-------:allow
              everyone@:r-----a-R-c--s:-------:allow
```

The dataset is `zones/<uuid>/data/dd-samba-test`, created by
`dd-samba-zfs-setup` with `aclmode=passthrough`, `aclinherit=passthrough`,
`casesensitivity=mixed`, mountpoint `/data/dd-samba-test`, and the share uses
`vfs objects = dfs_samba4 zfsacl`.

## Problems found and fixed during the work

1. Stock `net/samba4` default smb.conf blocks DC provisioning
   (`server role = standalone server`).  dd-samba ships a DC profile.
2. Stock build has `acl` off: provision died with "Samba was compiled without
   the posix ACL support that s3fs requires".  dd-samba defaults `acl` on.
3. Upstream never builds `vfs_zfsacl` on SunOS.  dd-samba requests it with
   `--with-shared-modules=vfs_zfsacl`; `/opt/local/lib/samba/vfs/zfsacl.so`
   is installed and loads.
4. Samba 4.21.9 did not compile on this illumos: `MSG_CMSG_CLOEXEC` is a
   recvmsg flag, not a `struct msghdr` member
   (`patch-lib_messaging_messages__dgm.c`).
5. `smbd.have_posix_acls()` was hard-coded to `HAVE_POSIX_ACLS`; the Solaris
   build uses `HAVE_SOLARIS_UNIXWARE_ACLS`
   (`patch-source3_smbd_pysmbd.c`).
6. illumos ZFS has no POSIX-draft (`aclent_t`) ACLs; `acl(2)` GETACL/SETACL
   return EINVAL.  Provision's s3fs self-test therefore always failed
   (`patch-python_samba_provision_init.py` skips it when `GETACLCNT` reports
   no support).
7. acl_xattr's default (set system POSIX ACLs as well as the xattr) cannot
   work on ZFS; `acl_xattr:ignore system acls = yes` keeps the NT ACL in the
   xattr for sysvol/netlogon, while ZFS data shares use native zfsacl.
8. The AD DC's `samba` starts `winbindd`; without `winbind` the service died
   with "winbindd: Failed to exec child".  `winbind` is now on by default.
9. Samba TLS autogeneration uses GnuTLS, whose gnulib `memset_explicit()`
   calls the system `memset_s()`; illumos's C11 constraint handler aborts
   ("abort_handler_s: memset_s: n > smax") and the kdc workers crash-loop.
   `gnutls-3.8.11nb2` (patch in `packaging/gnutls-fix/`) uses the memset
   fallback; dd-samba depends on it.  dd-samba-provision also pre-generates
   key.pem/cert.pem/ca.pem with OpenSSL so Samba's GnuTLS path is not used.
10. illumos cannot convert the unnamed AF_UNIX socketpair address of
    winbindd's child DCERPC channel; winbindd then skipped the request and the
    parent saw an empty NDR reply (`NT_STATUS_BUFFER_TOO_SMALL`), which broke
    SMB session setup.  The Samba patch logs the failure and serves the call.
11. SMF model: the start method is `samba --foreground` and must use
    `startd/duration=child` (like the caddy service), otherwise the instance
    stays `offline*` forever.

## Earlier (discarded) artifacts

`dd-samba-4.21.9-signed.tgz`, `dd-samba-4.21.9nb1-signed.tgz` and
`dd-samba-4.21.9nb2-signed.tgz` were published during development and removed
from the DDPKG repository after nb3 passed; nb3 is the only dd-samba in the
index.
