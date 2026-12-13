$NetBSD$

MPL-2.0 packaging note: illumos/Solaris builds take the
HAVE_SOLARIS_UNIXWARE_ACLS path (configure finds facl(2) in -lsec; there is no
libacl with acl_get_file), which is the ACL support s3fs uses through
source3/lib/sysacls.c.  samba.provision's sysvol check only asks
smbd.have_posix_acls(), which was hard-coded to HAVE_POSIX_ACLS, so
"samba-tool domain provision" aborted with "Samba was compiled without the
posix ACL support that s3fs requires" on a fully ACL-enabled build.

--- source3/smbd/pysmbd.c.orig
+++ source3/smbd/pysmbd.c
@@ -736,7 +736,7 @@
 static PyObject *py_smbd_have_posix_acls(PyObject *self,
 		PyObject *Py_UNUSED(ignored))
 {
-#ifdef HAVE_POSIX_ACLS
+#if defined(HAVE_POSIX_ACLS) || defined(HAVE_SOLARIS_UNIXWARE_ACLS)
 	return PyBool_FromLong(true);
 #else
 	return PyBool_FromLong(false);
