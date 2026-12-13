# dd-samba

Samba 4.21.9 packaged by DIPDAP as `dd-samba`: an Active Directory domain
controller on SmartOS/illumos pkgsrc zones, with native ZFS (NFSv4) ACLs.

The request this implements is in [`docs/REQUEST.md`](docs/REQUEST.md).

## Why the stock pkgsrc package cannot do it

`pkgin in samba-4.18.11` / `samba-4.21.9` installs a build that

1. ships `/opt/local/etc/samba/smb.conf` from `examples/smb.conf.default`,
   which contains `server role = standalone server`.  `samba-tool domain
   provision --server-role=dc` checks any existing smb.conf first and aborts:

   ```
   guess_names: 'server role=standalone server' in /opt/local/etc/samba/smb.conf
   must match chosen server role 'active directory domain controller'!
   ```

2. is built with `--without-acl-support` (the pkgsrc `acl` option is off by
   default on SunOS), so provisioning later aborts at the s3fs test:

   ```
   ProvisioningError: Samba was compiled without the posix ACL support that
   s3fs requires.
   ```

3. never builds `vfs_zfsacl`: upstream only adds it to the default shared
   module list when it finds FreeBSD's `libsunacl` header.  On illumos the
   module compiles against the native `acl(2)`/`facl(2)` ACE interface, but the
   build must request it with `--with-shared-modules=vfs_zfsacl`.

## What dd-samba changes

Package source: [`pkgsrc/dd-samba`](pkgsrc/dd-samba) (derived from pkgsrc
`net/samba4`, all its SunOS patches kept).

* `acl` and `winbind` enabled by default.  `--with-acl-support` is what the
  4.21 provisioning code checks; the AD DC's `samba(8)` also starts
  `winbindd`, so a build without it dies with "winbindd: Failed to exec
  child".
* `--with-shared-modules=vfs_zfsacl` on SunOS, installed as
  `/opt/local/lib/samba/vfs/zfsacl.so`.
* Default `/opt/local/etc/samba/smb.conf` is a DC profile:
  `server role = active directory domain controller`, `realm = EXAMPLE.COM`,
  `workgroup = EXAMPLE`, `vfs objects = dfs_samba4 acl_xattr`,
  `acl_xattr:ignore system acls = yes`, plus `[sysvol]` and `[netlogon]`
  (Samba refuses to provision a DC without them).  `acl_xattr` (NT ACL blob in
  an xattr) is used for the DC's own shares because ZFS has no POSIX-draft
  ACLs; the default config documents and ships a ZFS data-share example with
  `vfs objects = dfs_samba4 zfsacl`, `nfs4:*` and
  `zfsacl:map_dacl_protected`.  The upstream example is kept as
  `share/examples/dd-samba/smb.conf.upstream`.
* The package patches `python/samba/provision/__init__.py` to skip its POSIX
  ACL self-test when `acl(2)` `GETACLCNT` reports that the filesystem has no
  POSIX-draft ACL support.  On ZFS that test fails with EINVAL, which used to
  abort provisioning even though the ACLs are stored through the VFS.
* A Samba patch makes winbindd's child DCERPC channel tolerate a missing
  remote address: illumos cannot convert the unnamed AF_UNIX socketpair with
  tsocket, and the old code skipped the request, leaving winbindd with
  `NT_STATUS_BUFFER_TOO_SMALL` and breaking SMB session setup.
* `dd-samba-provision` pre-generates the TLS key/cert/CA with OpenSSL.  If
  they are missing, Samba's first start generates them with GnuTLS, whose
  RSA path aborts on illumos (see below).
* `dd-samba-provision`: rewrites smb.conf so realm/workgroup/netlogon path
  match, then runs `samba-tool domain provision --server-role=dc
  --use-rfc2307 --dns-backend=SAMBA_INTERNAL`.
* `dd-samba-zfs-setup`: creates/uses a ZFS dataset with
  `aclmode=passthrough`, `aclinherit=passthrough`, `casesensitivity=mixed`
  (case sensitivity can only be set at creation), adds a
  `vfs objects = dfs_samba4 zfsacl` share and refreshes the service.
* One SMF instance, `svc:/pkgsrc/dd-samba:ad-dc`, which runs
  `samba --foreground --no-process-group` (the DC is `samba(8)`, not
  smbd/nmbd/winbindd).

### Install location

dd-samba installs under the pkgsrc `LOCALBASE` (`/opt/local`), not
`/opt/ddpkg`.  Samba is a large C suite with a pkgsrc runtime (talloc, tevent,
tdb, gnutls, python, ...); pkgsrc refuses a per-package `PREFIX` override
(`You CANNOT set PREFIX manually or in mk.conf`), and the DDPKG
"illumos base libraries only" rule exists for static Go binaries.  The package
still follows the DDPKG publication path (dd- name, GPG-signed, flat
`/public/ddpkg/All` repository).

## illumos GnuTLS fix

GnuTLS 3.8.11's gnulib `memset_explicit()` zeroization helper calls the
system `memset_s()`, and on current illumos that C11 function aborts through
its constraint handler (`abort_handler_s: memset_s: n > smax`), killing Samba's
kdc workers with SIGABRT.  The project ships the one-line gnutls patch in
`packaging/gnutls-fix/`, builds `gnutls-3.8.11nb2`, and dd-samba depends on
it.  The patched package is published next to dd-samba
(`SmartOS/2025Q4/x86_64`); with stock gnutls the DC kdc workers crash-loop.

## Build

The package builds on `ai-pkgbuild-lts-01` (root@10.255.4.84), the pkgsrc build
zone with the compiler and `/opt/pkgsrc`:

```sh
packaging/build-package.sh
```

It copies `pkgsrc/dd-samba` to `/opt/pkgsrc/dipdap/dd-samba`, runs
`bmake clean package`, and copies `dd-samba-4.21.9nb3.tgz` back.  Output on the
build host: `/opt/pkgsrc/packages/All/dd-samba-4.21.9nb3.tgz`.

## Sign and publish

```sh
~/work/ddpkg/packaging/sign-package.sh dd-samba-4.21.9nb3.tgz
mv dd-samba-4.21.9nb3-signed.tgz dd-samba-4.21.9nb3.tgz   # see below
~/work/ddpkg/bin/publish.sh ddpkg/illumos dd-samba-4.21.9nb3.tgz
```

Publish the signed archive under the **canonical** file name
(`dd-<name>-<version>.tgz`): `pkgin in dd-samba-<version>` resolves the
download to `<PKGNAME>.tgz`, so a package published only as
`...-signed.tgz` gets "download error: ... Not Found".  The GPG signature and
`+PKG_HASH` are inside the archive, so the name does not matter to
`pkg_add`/pkg_install verification.

## Install and provision

If pkgin reports `gnutls-3.8.11nb2 is not available in the repository`, check
which host serves the **SmartOS** tree.  In this lab the regular SmartOS and
OmniOS packages live on `repo.dipdap.org` (10.255.4.93); `ddrepo.dipdap.org`
(10.255.4.33) serves the DDPKG repository, and its `/pub` tree currently holds
almost no regular packages.  The SmartOS line must be:

```
https://repo.dipdap.org/pub/SmartOS/2025Q4/x86_64/All
https://pkgsrc.smartos.org/packages/SmartOS/2025Q4/x86_64/All
https://ddrepo.dipdap.org/public/ddpkg/All
```

Then refresh the database (pkgin 25.10 drops packages added to a repository
after its first import) and install gnutls before dd-samba:

```sh
pkgin -fy update               # or /opt/local/sbin/pkgin-refresh
pkgin avail | grep gnutls      # must list gnutls-3.8.11nb2
pkgin -y install gnutls-3.8.11nb2
pkgin -y install dd-samba-4.21.9nb3
```

```sh
pkgin -y install dd-samba
/opt/local/sbin/dd-samba-provision --realm EXAMPLE.COM --domain EXAMPLE
svcadm enable svc:/pkgsrc/dd-samba:ad-dc
/opt/local/sbin/dd-samba-zfs-setup <pool>/<dataset> data
```

`dd-samba-provision` defaults to `EXAMPLE.COM`/`EXAMPLE` (the realm of the
shipped smb.conf).  For another realm, pass `--realm`/`--domain`: the helper
rewrites smb.conf first, so provisioning does not hit the "must match chosen
realm" error.

## Tests

`tests/run-tests.sh` runs on `aitest-smartos-01` as root (after the package is
installed) and checks: package contents, zfsacl module presence, provisioning,
the SMF service, SMB login, a ZFS-backed share, and that ACLs set over SMB are
native ZFS NFSv4 ACLs (`ls -V`).  See [`docs/TESTLOG.md`](docs/TESTLOG.md).

## Upstream report

[`docs/PKGSRC-ILLUMOS-REPORT.md`](docs/PKGSRC-ILLUMOS-REPORT.md) documents
every fix needed to build and run Samba 4.21.9 on illumos, written for the
pkgsrc maintainers of `net/samba4` (and the Samba team).  That is the document
to send if these changes should go upstream.

## Licence

Samba: GPL-3.0.  The packaging, helper scripts and tests: MPL-2.0.
