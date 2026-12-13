$NetBSD$

MPL-2.0 packaging note: on illumos, getpeername() of the unnamed AF_UNIX
socketpair used by winbindd's child DCERPC channel cannot be converted by
tsocket_address_bsd_from_sockaddr() (EACCES).  The old code then skipped
processing the request entirely, so the parent parsed an empty NDR reply and
all SID-to-XID/lookupname requests failed with NT_STATUS_BUFFER_TOO_SMALL,
which in turn broke SMB session setup.  The remote address is informational
only; log it and serve the call.

--- source3/winbindd/winbindd_dual_ndr.c.orig
+++ source3/winbindd/winbindd_dual_ndr.c
@@ -605,7 +605,15 @@
 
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
