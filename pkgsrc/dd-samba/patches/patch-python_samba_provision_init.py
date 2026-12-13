$NetBSD$

MPL-2.0 packaging note: illumos/Solaris ZFS does not implement POSIX-draft
(aclent_t) ACLs (acl(2) GETACL/SETACL return EINVAL/ENOTSUP), so the s3fs
self-test in provision can never pass on a ZFS state directory.  The NT ACLs
are stored through the VFS (acl_xattr for sysvol, native zfsacl for ZFS
shares), so detect the missing POSIX-draft support with acl(2) GETACLCNT and
skip only that test.

--- python/samba/provision/__init__.py.orig
+++ python/samba/provision/__init__.py
@@ -1683,8 +1683,21 @@
                     raise ProvisioningError("Samba was compiled without the posix ACL support that s3fs requires.  "
                                             "Try installing libacl1-dev or libacl-devel, then re-run configure and make.")
 
-                raise ProvisioningError("Your filesystem or build does not support posix ACLs, which s3fs requires.  "
-                                        "Try the mounting the filesystem with the 'acl' option.")
+                # illumos/Solaris ZFS has no POSIX-draft (aclent_t) ACLs, so
+                # this s3fs test cannot pass there even with ACL support.
+                # Detect that with acl(2) GETACLCNT and continue; the NT ACLs
+                # are stored through the VFS (acl_xattr/zfsacl) below.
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
