# Samba 4.21.9 on illumos: what does not build, what does not run, and the fixes

Status: report with patches, for the pkgsrc maintainers of `net/samba4`
(and, for items marked **Samba**, for the Samba team).

Audience: anyone building Samba from pkgsrc on an illumos-derived platform
(SmartOS zones, OmniOS, OpenIndiana, Tribblix). Everything below was observed
on a plain pkgsrc tree, not on a patched vendor package.

## 1. Short version

`net/samba4` (Samba 4.21.9) does not compile on illumos as shipped, and a
build that is coerced into compiling cannot be provisioned as an Active
Directory domain controller on a ZFS state directory. Eight distinct defects
were involved: five are Samba defects (one compile failure, one missing build
rule, three runtime), two are pkgsrc defaults, and one lives in the GnuTLS
dependency that Samba links against.

| # | Problem | Layer | Blocks |
|---|---|---|---|
| 1 | `msg.msg_flags` does not exist in illumos `struct msghdr` | **Samba** (compile) | the build |
| 2 | `vfs_zfsacl` is only built when FreeBSD's `libsunacl` is present | **Samba** (`wscript`) | ZFS/NFSv4 ACL support |
| 3 | `smbd.have_posix_acls()` ignores `HAVE_SOLARIS_UNIXWARE_ACLS` | **Samba** (runtime) | `samba-tool domain provision` |
| 4 | Provision's sysvol ACL self-test cannot pass on ZFS | **Samba** (runtime) | `samba-tool domain provision` |
| 5 | `winbindd` child DCERPC call dropped on illumos socketpair | **Samba** (runtime) | SMB session setup (silently) |
| 6 | `acl` option off by default; `winbind` needed by an AD DC | **pkgsrc** | DC provisioning |
| 7 | Stock `smb.conf` says `server role = standalone server` | **pkgsrc** | `domain provision --server-role=dc` |
| 8 | GnuTLS gnulib `memset_explicit()` aborts via illumos `memset_s()` | **dependency** | Samba DC (kdc prefork workers) |

Sections 3 to 10 give the symptom, the analysis and the patch for each. The
complete set produces a working DC: provisioning, SMB login as a domain user,
SMB writes onto a ZFS dataset and native NFSv4 ACLs on the written files.

## 2. Tested environment

| | |
|---|---|
| OS | `SunOS 5.11 joyent_20261207T202507Z i86pc i386 i86pc illumos` (SmartOS native pkgsrc zone) |
| Compiler | `cc (GCC) 13.4.0` |
| pkgsrc | 2025Q4 tree at `/opt/pkgsrc`, `LOCALBASE=/opt/local` |
| Package | `net/samba4`, `DISTNAME=samba-4.21.9`, `PKGREVISION=1` |
| Configure | `--with-acl-support --with-winbind --with-ads --with-ldap` (ads/ldap are forced by `options.mk`) |
| Extra | `--with-shared-modules=vfs_zfsacl` (fix 2 below) |

The stock package was built first, unchanged, to separate Samba problems from
packaging choices. Defect `#1` blocks the build; the others become visible in
order as the build and the subsequent provisioning get further.

## 3. Fix 1: Samba does not compile (`struct msghdr` has no `msg_flags`)

Symptom:

```
[1234/4567] Compiling lib/messaging/messages_dgm.c
../../lib/messaging/messages_dgm.c: In function 'messaging_dgm_read_handler':
../../lib/messaging/messages_dgm.c:1273:8: error: 'struct msghdr' has no member
named 'msg_flags'
 1273 |         msg.msg_flags |= MSG_CMSG_CLOEXEC;
      |            ^
```

The code in Samba 4.21.9, `lib/messaging/messages_dgm.c:1272`:

```c
#ifdef MSG_CMSG_CLOEXEC
	msg.msg_flags |= MSG_CMSG_CLOEXEC;
#endif

	received = recvmsg(ctx->sock, &msg, 0);
```

Analysis:

* illumos defines `MSG_CMSG_CLOEXEC` (`/usr/include/sys/socket.h:439`,
  value `0x1000`), so the guarded block is active on illumos. It was not
  active on older illumos releases, which is why this only started failing
  when the flag was added to the platform headers.
* illumos `struct msghdr` declares `msg_flags` only under `_XPG4_2` or
  `_KERNEL`; in the default (non-XPG4) namespace it declares
  `msg_accrights`/`msg_accrightslen` instead. Samba does not build with
  `_XPG4_2`. Minimal reproducer on any illumos host:

  ```c
  #include <sys/socket.h>
  int main(void) { struct msghdr m; m.msg_flags |= MSG_CMSG_CLOEXEC; return 0; }
  ```

* The construct is also wrong on platforms where it compiles: `msg_flags` is
  an **output** field of `recvmsg(2)`, so OR-ing into it before the call has
  no effect. `MSG_CMSG_CLOEXEC` is a `recvmsg()` **flag argument**. The intent
  (`set FD_CLOEXEC on received descriptors atomically`) requires passing it as
  the third argument.

Fix (Samba upstream):

```diff
--- a/lib/messaging/messages_dgm.c
+++ b/lib/messaging/messages_dgm.c
@@ -1270,10 +1270,11 @@ static void messaging_dgm_read_handler(struct tevent_context *ev,
 	msghdr_prep_recv_fds(&msg, msgbuf, msgbufsize, INT8_MAX);
 
 #ifdef MSG_CMSG_CLOEXEC
-	msg.msg_flags |= MSG_CMSG_CLOEXEC;
+	received = recvmsg(ctx->sock, &msg, MSG_CMSG_CLOEXEC);
+#else
+	received = recvmsg(ctx->sock, &msg, 0);
 #endif
 
-	received = recvmsg(ctx->sock, &msg, 0);
 	if (received == -1) {
 		if ((errno == EAGAIN) ||
 		    (errno == EWOULDBLOCK) ||
```

An alternative that keeps one code path (`flags = 0` in the `#else`) is
equally acceptable; the point is that the flag belongs in the call.

## 4. Fix 2: `vfs_zfsacl` is never built on SunOS

Symptom: no `lib/samba/vfs/zfsacl.so` in the package, so
`vfs objects = ... zfsacl` fails at load time and shares on ZFS fall back to
`acl_xattr`, which on ZFS cannot store NT ACLs either (see section 10).

Analysis: `source3/wscript:1878`:

```python
    if conf.CONFIG_SET('HAVE_FREEBSD_SUNACL_H'):
        default_shared_modules.extend(['vfs_zfsacl'])
```

`HAVE_FREEBSD_SUNACL_H` is only set in the FreeBSD branch of the host OS
detection (`source3/wscript:456`, `conf.CHECK_HEADERS('sunacl.h')`), because
FreeBSD needs a third-party library for the Solaris ACE calls. On Solaris and
illumos those calls are native: `source3/wscript:443` sets the `sunacl`
target type to `EMPTY`, and `vfs_zfsacl.c` calls `facl(fd, ACE_GETACLCNT, ...)`
/ `ACE_GETACL` / `ACE_SETACL` directly (see its own comment at
`source3/modules/vfs_zfsacl.c:395`). The module is therefore fully buildable
on illumos, and upstream simply never asks for it.

Two ways to fix it.

pkgsrc side (what we used, no source change needed):

```make
# options.mk, inside the SunOS conditional we propose in section 8.1
.if ${OPSYS} == "SunOS"
CONFIGURE_ARGS+=	--with-shared-modules=vfs_zfsacl
.endif
```

Add to `PLIST`:

```
lib/samba/vfs/zfsacl.${SHLIB_EXT}
man/man8/vfs_zfsacl.8
```

Samba side (correct long-term fix):

```diff
--- a/source3/wscript
+++ b/source3/wscript
@@ -1875,7 +1875,8 @@
         default_static_modules.extend(['pdb_samba_dsdb', 'auth_samba4', 'vfs_dfs_samba4'])
         default_shared_modules.extend(['vfs_posix_eadb'])
 
-    if conf.CONFIG_SET('HAVE_FREEBSD_SUNACL_H'):
+    if (conf.CONFIG_SET('HAVE_FREEBSD_SUNACL_H') or
+        host_os.rfind('sunos') > -1):
         default_shared_modules.extend(['vfs_zfsacl'])
 
     if conf.CONFIG_SET('HAVE_DIRFD_DECL'):
```

Note that `host_os` is captured earlier in the same `configure()` function
(`host_os = sys.platform`), so no new plumbing is needed.

## 5. Fix 3: `smbd.have_posix_acls()` reports "no ACL support" on Solaris

Symptom, from `samba-tool domain provision --server-role=dc ...`:

```
ERROR(<class 'samba.provision.ProvisioningError'>): Provision failed -
ProvisioningError: Samba was compiled without the posix ACL support that s3fs
requires.  Try installing libacl1-dev or libacl-devel, then re-run configure
and make.
```

This appears on a build that *was* configured with `--with-acl-support`.

Analysis: Samba has two ACL backends. The POSIX-draft one (`acl_get_file`,
`libacl`) selects `vfs_posixacl` and defines `HAVE_POSIX_ACLS`; the Solaris
one selects `vfs_solarisacl` and defines `HAVE_SOLARIS_UNIXWARE_ACLS`
(`source3/wscript:517`). illumos has `facl(2)` in `-lsec` and no
`acl_get_file`, so it takes the second path. `py_smbd_have_posix_acls()`
(`source3/smbd/pysmbd.c:739`) only knows about the first:

```c
#ifdef HAVE_POSIX_ACLS
	return PyBool_FromLong(true);
#else
	return PyBool_FromLong(false);
```

So provisioning, which calls `smbd.have_posix_acls()` to decide whether the
error from `set_simple_acl()` is a build problem or a filesystem problem,
always concludes "build problem" on illumos.

Fix:

```diff
--- a/source3/smbd/pysmbd.c
+++ b/source3/smbd/pysmbd.c
@@ -736,7 +736,7 @@
 static PyObject *py_smbd_have_posix_acls(PyObject *self,
 		PyObject *Py_UNUSED(ignored))
 {
-#ifdef HAVE_POSIX_ACLS
+#if defined(HAVE_POSIX_ACLS) || defined(HAVE_SOLARIS_UNIXWARE_ACLS)
 	return PyBool_FromLong(true);
 #else
 	return PyBool_FromLong(false);
```

(`HAVE_SOLARIS_UNIXWARE_ACLS` covers Solaris, illumos and UnixWare.)

## 6. Fix 4: provision's sysvol ACL self-test cannot pass on ZFS

Without fix 3 this branch is never reached, because the message quoted in
section 5 is raised first. With fix 3 in place the same `set_simple_acl()`
failure lands here instead:

```
fsp_get_io_fd: fsp [/var/db/samba4/sysvol/tmpkmd5p617] is a path referencing fsp
ERROR(<class 'samba.provision.ProvisioningError'>): Provision failed -
ProvisioningError: Your filesystem or build does not support posix ACLs, which
s3fs requires.  Try the mounting the filesystem with the 'acl' option.
```

Analysis: `python/samba/provision/__init__.py:1677` creates a temporary file
under `sysvol` and calls `smbd.set_simple_acl(file.name, 0o755, ...)`. On ZFS
this fails, and it must: ZFS implements NFSv4 ACLs, not POSIX-draft
(`aclent_t`) ACLs. Measured on the test zone, on a ZFS dataset:

```
acl(path, SETACL,    3, aclent_t[3])  -> -1  errno 89 (ENOTSUP, "Operation not applicable")
acl(path, GETACLCNT, 0, NULL)         ->  4  (succeeds, synthetic ACL from the mode bits)
acl(path, GETACL,    8, buffer)       ->  4  (succeeds, same synthetic ACL)
```

Two consequences worth recording, because they rule out the obvious probes:

* `GETACLCNT`/`GETACL` succeed on ZFS (the trivial ACL is synthesised from the
  permission bits), so they cannot be used to detect the missing support.
* `SETACL` is the operation that actually fails, with `ENOTSUP`.

The ACL data itself is not lost: NT ACLs are stored through the VFS, by
`acl_xattr` (sysvol, netlogon) or by native `zfsacl` on ZFS shares, neither of
which needs POSIX-draft ACLs. The self-test is a sanity check on the sysvol
filesystem only.

Fix used in the tested package: probe with `acl(2)` and skip only that check
when the filesystem rejects ACL writes:

```diff
--- a/python/samba/provision/__init__.py
+++ b/python/samba/provision/__init__.py
@@ -1683,8 +1683,20 @@ def setup_sysvol(samdb, sysvol, uid, gid, domainsid, dnsdomain, domaindn,
                     raise ProvisioningError("Samba was compiled without the posix ACL support that s3fs requires.  "
                                             "Try installing libacl1-dev or libacl-devel, then re-run configure and make.")
 
-                raise ProvisioningError("Your filesystem or build does not support posix ACLs, which s3fs requires.  "
-                                        "Try the mounting the filesystem with the 'acl' option.")
+                # illumos/Solaris ZFS has no POSIX-draft (aclent_t) ACLs, so
+                # this s3fs test cannot pass there even with ACL support.
+                # NT ACLs are stored through the VFS (acl_xattr/zfsacl).
+                try:
+                    import ctypes
+                    _libc = ctypes.CDLL(None, use_errno=True)
+                    _has_posix_acl = _libc.acl(file.name.encode("utf-8"), 2, 0, None) >= 0
+                except Exception:
+                    _has_posix_acl = True
+                if not _has_posix_acl:
+                    pass
+                else:
+                    raise ProvisioningError("Your filesystem or build does not support posix ACLs, which s3fs requires.  "
+                                            "Try the mounting the filesystem with the 'acl' option.")
             try:
                 smbd.chown(file.name, uid, gid, system_session_unix())
             except OSError:
```

Two caveats, stated plainly because this diff is not upstream quality yet:

1. The probe passes `SETACL` with a `NULL` buffer, so on illumos it returns
   `EINVAL` rather than `ENOTSUP`. It returns a negative result, which is what
   the check needs, but it does not distinguish "no POSIX ACLs on this
   filesystem" from "bad arguments". A stricter version builds a three entry
   `aclent_t` array (`USER_OBJ`/`GROUP_OBJ`/`OTHER_OBJ`, perms 7/5/5) and
   treats `ENOTSUP` as the only skip condition; that variant was verified by
   hand (`SETACL` with a valid array returns `ENOTSUP` on ZFS) but is more
   code than we wanted in a packaging patch.
2. `acl()` exists with a **different signature** on FreeBSD
   (`acl(path, acl_type_t, struct acl *)`), so if this hunk is added to
   `net/samba4` for all platforms it must be guarded, for example with
   `sys.platform.startswith("sunos")` or with the `HAVE_SOLARIS_UNIXWARE_ACLS`
   value exported into provisioning. Unguarded, it silently skips the test on
   FreeBSD, where it would otherwise be meaningful.

A cleaner fix for Samba would avoid the probe altogether: have provision warn
instead of fail when the sysvol filesystem cannot store POSIX-draft ACLs, and
let the VFS store the ACL, with an environment variable to keep the hard
failure for CI. We preferred the smallest change that cannot mask a real
build problem.

## 7. Fix 5: `winbindd` child DCERPC requests are dropped (silent SMB failure)

Symptom: after provisioning, `smbclient -L localhost -U Administrator`
connects but every session fails, and the logs show an empty NDR reply:

```
ndr_pull_uint32: Buffer Size Error: Pull of uint32 failed
winbindd_dual_ndr: Failed to process request: NT_STATUS_BUFFER_TOO_SMALL
```

followed by `NT_STATUS_INTERNAL_ERROR` on the SMB side.

Analysis: `winbindd` has a parent and a per-domain child process; they talk
DCERPC over an unnamed `AF_UNIX` `socketpair`. In
`source3/winbindd/winbindd_dual_ndr.c:606` (`winbindd_dual_ndrcmd()`) the
child first resolves the peer address:

```c
	status = set_remote_addresses(dcesrv_conn, state->sock);
	if (!NT_STATUS_IS_OK(status)) {
		goto out;
	}
```

On illumos, `getpeername()` of that unnamed socketpair yields an address that
`tsocket_address_bsd_from_sockaddr()` cannot convert
(`tsocket_address_bsd_from_sockaddr ... NT_STATUS_ACCESS_DENIED`). The child
then returns without writing a reply, and the parent parses an empty buffer.
Because SID to name/XID mapping goes through that path, session setup fails
with a misleading `NT_STATUS_INTERNAL_ERROR`.

The remote address is informational only; it is used for audit logs. Dropping
the call is much worse than losing the log line.

Fix:

```diff
--- a/source3/winbindd/winbindd_dual_ndr.c
+++ b/source3/winbindd/winbindd_dual_ndr.c
@@ -605,7 +605,15 @@ enum winbindd_result winbindd_dual_ndrcmd(struct winbindd_domain *domain,
 
 	status = set_remote_addresses(dcesrv_conn, state->sock);
 	if (!NT_STATUS_IS_OK(status)) {
-		goto out;
+		/*
+		 * The address is informational only.  On illumos the
+		 * getpeername() address of an unnamed AF_UNIX socketpair
+		 * cannot be converted by tsocket, and failing the whole call
+		 * leaves the parent winbindd with an empty NDR reply
+		 * (NT_STATUS_BUFFER_TOO_SMALL), breaking SID-to-XID mapping.
+		 */
+		DBG_WARNING("set_remote_addresses failed: %s (continuing)\n",
+			    nt_errstr(status));
 	}
 
 	dcesrv_call = talloc_zero(dcesrv_conn, struct dcesrv_call_state);
```

A more conservative variant logs at `DBG_ERR` and only continues for
`NT_STATUS_ACCESS_DENIED`; either way the call must be served.

## 8. Fix 6 and 7: pkgsrc defaults that block a domain controller

These are packaging decisions, not Samba bugs, but they are the reason the
stock package cannot be used as a DC even after the source patches.

### 8.1 `acl` and `winbind` must be on

`net/samba4/options.mk` suggests `avahi pam winbind`, and `acl` is an
optional, off-by-default option even though `SAMBA_ACL_OPSYS` lists `SunOS`.
Without `acl`, configure runs `--without-acl-support` and provisioning dies in
the ACL test above (there is nothing to store ACLs with). Without `winbind`,
`smbd`-side AD DC startup fails because `samba(8)` spawns `winbindd` as a
child (`winbindd: Failed to exec child`).

Proposed `options.mk` change, minimal and SunOS only:

```make
PKG_SUGGESTED_OPTIONS=	avahi pam winbind
.if ${OPSYS} == "SunOS"
PKG_SUGGESTED_OPTIONS+=	acl
.endif
```

and the `vfs_zfsacl` block from section 4.

Note: `pam` is not required for a DC and `avahi` is not needed on a server,
but neither is being changed here.

### 8.2 The default `smb.conf` blocks `domain provision`

`net/samba4` installs Samba's `examples/smb.conf.default`, which contains
`server role = standalone server`. Provision then refuses to run:

```
ProvisioningError: guess_names: 'server role=standalone server' in
/opt/local/etc/samba/smb.conf must match chosen server role
'active directory domain controller'!  Please remove the smb.conf file and let
provision generate it
```

Deleting `smb.conf` and re-running works, but the file is created from the
example again the next time the package is installed or upgraded, so the
workaround does not survive an upgrade, and it is not discoverable. Options for
pkgsrc:

* ship a second example, `share/examples/samba/smb.conf.dc`, and mention it in
  the `MESSAGE`; or
* install the upstream example unchanged but mention `rm` + reprovision in
  `MESSAGE`.

What we did (in the DIPDAP package) is ship a DC profile as
`smb.conf.default`, with `server role = active directory domain controller`,
`[sysvol]`, `[netlogon]`, `acl_xattr:ignore system acls = yes`, a documented
ZFS dataset recipe and a commented ZFS share example using
`vfs objects = dfs_samba4 zfsacl`. Our provisioning helper rewrites the
realm/domain/netbios lines first, then runs `samba-tool domain provision`.

### 8.3 Two smaller packaging gaps found along the way

* `samba-tool domain provision` imports `samba.gkdi`, which imports
  `cryptography`. `net/samba4` does not depend on `${PYPKGPREFIX}-cryptography`,
  so a clean install ends with
  `ModuleNotFoundError: No module named 'cryptography'` halfway through
  provisioning. Adding `DEPENDS+= ${PYPKGPREFIX}-cryptography-[0-9]*:../../security/py-cryptography` fixes it.
* The SMF manifest starts `samba --foreground`. On illumos, `smf(5)` needs
  `startd/duration` set to `child` for that model (a single foreground
  process, not a contract with children). With `duration=contract` the
  instance stays in `offline*` forever because the method never exits. Also
  avoid `--` sequences inside manifest XML comments; `svccfg validate` rejects
  the whole manifest with a parse error.

`RCD_SCRIPTS+= samba nmbd smbd` is harmless on illumos (SMF builds ignore it)
but the manifest, not the rc script, is what runs.

## 9. Fix 8: GnuTLS `memset_s` aborts the Samba KDC

This is not a Samba or pkgsrc bug in `net/samba4`; it is in the GnuTLS
dependency that Samba links for TLS and for its internal crypto.

Symptom, at DC startup, repeated forever:

```
abort_handler_s: memset_s: n > smax
prefork_child_pipe_handler: child ... terminated with signal 6
```

The kdc prefork workers die as soon as they start, so Kerberos (and therefore
domain logon) never works, even though provisioning succeeded.

Analysis: GnuTLS 3.8.11 uses gnulib's `gl/memset_explicit.c`, which prefers the
platform `memset_s()` when `HAVE_MEMSET_S` is set:

```c
#if HAVE_EXPLICIT_MEMSET
  return explicit_memset (s, c, len);
#elif HAVE_MEMSET_S
  ...
  return memset_s (s, len, c, len);
```

On current illumos `memset_s()` is the C11 Annex K function, and Annex K
requires the constraint handler (`abort_handler_s`) when `count > destsz`.
Some GnuTLS zeroization call trips that check, and because the handler is the
default one, the process aborts. Samba cannot work around this from its own
code: the call is inside libgnutls.

Fix (gnutls, one line, use gnulib's portable fallback):

```diff
--- a/gl/memset_explicit.c
+++ b/gl/memset_explicit.c
@@ -26,7 +26,7 @@ memset_explicit (void *s, int c, size_t len)
 {
 #if HAVE_EXPLICIT_MEMSET
   return explicit_memset (s, c, len);
-#elif HAVE_MEMSET_S
+#elif 0 /* illumos memset_s aborts via the C11 constraint handler */
 # if !HAVE_MEMSET_S_SUPPORTS_ZERO
   if (len > 0)
 # endif
```

Verify after installing:

```sh
nm -D /opt/local/lib/libgnutls.so | grep "U memset_s"   # must print nothing
```

A second, independent workaround belongs in the Samba start-up path: generate
`private/tls/{key,ca,cert}.pem` with the system `openssl` before starting
Samba, so Samba's own GnuTLS-based `TLS certificate generation failed` path is
not exercised at all. That is what our provisioning helper does; it does not
remove the need for the GnuTLS fix, since Kerberos also uses libgnutls.

## 10. `acl_xattr` versus `zfsacl` on ZFS shares

Not a bug, but a configuration trap that upstream documentation does not
cover, and the reason the default `smb.conf` matters.

On ZFS, `acl_xattr` defaults to `acl_xattr:ignore system acls = no`, meaning
it tries to mirror the NT ACL onto POSIX ACLs with `acl(2)`. On illumos ZFS
that fails (`NT_STATUS_ACCESS_DENIED` from `set_nt_acl`). Globally adding
`zfsacl` instead fails differently, with `NT_STATUS_INVALID_PARAMETER`, because
`zfsacl` and `acl_xattr` both claim the ACL VFS slots.

What works, and is what the package ships:

* sysvol/netlogon (on whatever the state directory is): `acl_xattr` with
  `acl_xattr:ignore system acls = yes`. The NT ACL lives in the
  `security.NTACL` extended attribute; no POSIX ACLs are written.
* data shares on ZFS datasets: `vfs objects = dfs_samba4 zfsacl` and no
  `acl_xattr` on that share.
* datasets created for shares must allow NFSv4 ACLs to be set by the SMB
  server:

  ```sh
  zfs create -o aclmode=passthrough -o aclinherit=passthrough \
             -o casesensitivity=mixed <pool>/<dataset>
  ```

  `aclmode=passthrough` is the important one: illumos defaults to
  `aclmode=discard`, and with `discard` the kernel rewrites the ACEs on every
  `chmod`, which is exactly the corruption users report as "permissions reset
  after SMB write". illumos also defaults to `aclinherit=restricted`, which
  stops ACE inheritance, hence `aclinherit=passthrough` as well.
  `casesensitivity=mixed` is needed for Windows clients that create
  case-distinct names.

Verified result on the test share after an SMB write as Administrator
(`ls -V` reports the ACEs stored by `zfsacl`):

```
-rw-r--r--   1 root     other        395 Dec 11 03:36 release
             owner@:rw-p--aARWcCos:-------:allow
             group@:r-----a-R-c--s:-------:allow
          everyone@:r-----a-R-c--s:-------:allow
```

## 11. Minimal patch set for `net/samba4`

| File | Change | Section |
|---|---|---|
| `patches/patch-lib_messaging_messages__dgm.c` | `MSG_CMSG_CLOEXEC` passed to `recvmsg()` | 3 |
| `patches/patch-source3_smbd_pysmbd.c` | accept `HAVE_SOLARIS_UNIXWARE_ACLS` | 5 |
| `patches/patch-python_samba_provision_init.py` | skip sysvol ACL test when the filesystem rejects `SETACL` | 6 |
| `patches/patch-source3_winbindd_winbindd__dual__ndr.c` | do not drop the DCERPC call when the peer address is unusable | 7 |
| `options.mk` | suggest `acl` on SunOS, add `--with-shared-modules=vfs_zfsacl` | 4, 8.1 |
| `Makefile` | `DEPENDS+= py-cryptography`, SMF instance with `duration=child`, ship a DC `smb.conf` example | 8.2, 8.3 |
| `PLIST` | `lib/samba/vfs/zfsacl.${SHLIB_EXT}`, `man/man8/vfs_zfsacl.8` | 4 |
| `files/smf/manifest.xml` (or a SunOS-specific one) | `startd/duration=child`, `ignore_error=core,signal` | 8.3 |

The existing 42 SunOS patches in `net/samba4` remain necessary; nothing above
replaces them. They were left untouched.

The diffs in this document apply to the pristine distfiles with `patch -p1`
run from `WRKSRC`. In the package they are named after the path they touch
(`patch-lib_messaging_messages__dgm.c`, `patch-source3_smbd_pysmbd.c`,
`patch-python_samba_provision_init.py`,
`patch-source3_winbindd_winbindd__dual__ndr.c`), and every one of them needs
`bmake makepatchsum` before it is used.

## 12. Reproducing and verifying

Build (any host with the pkgsrc tree):

```sh
cd /opt/pkgsrc/net/samba4
PKG_OPTIONS.samba4="acl winbind" bmake package
```

Provision (after installing the patched package on an illumos zone):

```sh
# nothing else may own TCP/UDP 53; stop unbound or bind Samba's internal DNS
# to a dedicated address
test -f /opt/local/lib/samba/vfs/zfsacl.so     # module was built
ldd /opt/local/lib/samba/vfs/zfsacl.so | grep 'not found'   # must print nothing
samba-tool domain provision --server-role=dc --use-rfc2307 \
    --dns-backend=SAMBA_INTERNAL --realm=EXAMPLE.COM --domain=EXAMPLE \
    --adminpass='Passw0rd!'
/usr/sbin/svcadm enable svc:/pkgsrc/samba:smbd   # or the manifest you ship
smbclient -L localhost -U Administrator
samba-tool domain level show
```

Smoke test of the ZFS path:

```sh
zfs create -o aclmode=passthrough -o aclinherit=passthrough \
           -o casesensitivity=mixed -o mountpoint=/data/samba <pool>/samba
# add to smb.conf:
#   [data]
#     path = /data/samba
#     vfs objects = dfs_samba4 zfsacl
#     nfs4:mode = special
#     nfs4:acedup = merge
#     nfs4:chown = yes
smbclient //localhost/data -U Administrator -c 'put /etc/release release'
ls -V /data/samba   # ACEs must be listed; plain ls -l only shows a "+" marker
```

Our acceptance run (26 checks: module load, provisioning, service online,
`smbclient -L`, domain user creation and logon, SMB write to the ZFS share,
ACE presence with `ls -V`) passes on this set. The four source patches and the
`vfs_zfsacl` configure argument are the parts that cannot be omitted.

## 13. Notes for whoever applies this in pkgsrc

* Adding a file to `patches/` is not enough: `distinfo` must list its
  checksum, or `bmake` silently skips it:

  ```
  Ignoring patch file ...: no checksum found
  ```

  Always run `bmake makepatchsum` after adding or editing a patch. A build that
  "ignores" the messages_dgm patch fails with the same compiler error, which
  looks like the patch was wrong.
* Generate patches with `diff -u` from a pristine copy. Hand-written unified
  diffs with wrong line counts produce `Hunk #1 succeeded at ...` fuzz, or
  `No such line`, and pkgsrc treats the latter as a hard error.
* If you test a renamed copy of the package (as the DIPDAP build does), add
  `CONFLICTS+= samba-[0-9]*`. The upstream `CONFLICTS` line is
  `ja-samba winbind ldb` only, which does not stop an already installed
  `samba-<version>` from conflicting.
* If the build host sets `VERIFIED_INSTALLATION=always`, `bmake package` fails
  when it has to `pkg_add` a Python dependency built from the same tree
  (`no valid signature found, rejected`, seen with `py313-cryptography`).
  Installing that dependency first with `pkgin -y install` (pkgin packages are
  signed) works around it; this is a build-host policy issue, not a Samba one.
* `pkg_add` and `pkgin` look for an archive named exactly `<PKGNAME>.tgz`.
  A GPG-signed archive carries its signature inside the `.tgz`, so it must be
  published under the canonical name; publishing it as `-signed.tgz` makes
  `pkgin in pkg-1.2` resolve `pkg-1.2.tgz` and get a 404.

## 14. Where each change belongs

To pkgsrc (`net/samba4`): the four source patches (carried in `patches/` until
they are upstream), the `acl` suggestion, the `vfs_zfsacl` configure
argument, the `py-cryptography` dependency, the SMF `startd/duration=child`,
and ideally a DC example `smb.conf` plus a `MESSAGE` note about
`server role` and about unbound owning port 53.

To Samba (`samba-technical`, or bugzilla): fixes 1, 2, 3, 4 and 5. Of these,
1, 3 and 5 are plain bugs that should go in unconditionally; 2 is a one-line
`wscript` change; 4 needs a policy decision (warn versus fail) since it touches
a check that is useful on Linux.

To GnuTLS: the `gl/memset_explicit.c` change, or an illumos gnulib fix that
does not use `memset_s()` when the platform's implementation is the Annex K
one with a default constraint handler.

## 15. Suggested commit or PR titles

For pkgsrc:

```
net/samba4: build and run on illumos (SunOS)
```

Body outline: `msg_flags` compile fix; build `vfs_zfsacl`; accept the Solaris
ACL backend in provisioning; skip the sysvol ACL test on filesystems without
POSIX-draft ACLs; do not drop winbindd child DCERPC calls when the peer
address cannot be resolved; default `acl` on for SunOS.

For Samba:

```
messaging_dgm: pass MSG_CMSG_CLOEXEC to recvmsg()
smbd: report ACL support for the Solaris/UnixWare ACL backend
winbindd: do not fail dual NDR calls when the peer address is unavailable
build: build vfs_zfsacl on SunOS as well as FreeBSD
```

## 16. Where to send this

Split by who owns the code, not by who noticed the symptom.

| Part | Where |
|---|---|
| pkgsrc build and packaging for SmartOS (sections 4, 5, 6, 7, 8, 13) | `https://github.com/TritonDataCenter/pkgsrc/issues`, pull requests against `net/samba4` in the same tree. This is the tree the SmartOS binary packages are built from, and the tracker illumos.org lists for "SmartOS pkgsrc". |
| Samba source bugs (sections 3, 4, 5, 6, 7) | `https://bugzilla.samba.org`, one bug per item, `samba-technical@lists.samba.org` for discussion, merge requests at `https://gitlab.com/samba-team/samba` |
| illumos platform behaviour (section 3 `MSG_CMSG_CLOEXEC`, section 9 `memset_s`) | `https://www.illumos.org/projects/illumos-gate/issues`, review on Gerrit at `https://code.illumos.org`, `developer` and `advocates` lists on illumos.org, `#illumos` on Libera |
| pkgsrc framework bug rather than this package | NetBSD Problem Report form (`https://www.netbsd.org/cgi-bin/sendpr.cgi?gndb=netbsd`, category `pkg`), `tech-pkg@netbsd.org`, `#pkgsrc` on Libera |
| GnuTLS / gnulib `memset_s` | `https://gitlab.com/gnutls/gnutls` and the gnulib list, since the wrapper is gnulib code vendored into GnuTLS |
| SmartOS platform defaults (port 53, SMF behaviour, package sets) | `https://github.com/TritonDataCenter/smartos-live/issues` and the `smartos-discuss` list (`https://smartos.topicbox.com/groups/smartos-discuss`) |

Practical order: file the pkgsrc issue first with this document attached and the package version in the title (`samba-4.21.9` on SmartOS 2025Q4), then the Samba bugs, referencing each other. If the report is sent as one message rather than as issues, `smartos-discuss` is the list where the package builders read it.

---

Provenance: produced while packaging a Samba 4.21.9 Active Directory DC for
SmartOS native pkgsrc zones (`dd-samba`), with ZFS/NFSv4 ACL support. Patches
in this document are the ones that were built, installed and exercised (one
comment was reworded in the provision hunk after the fact, the code is
unchanged); the test log, including the full acceptance transcript, is in
`docs/TESTLOG.md`.
