$NetBSD$

MPL-2.0 packaging note: MSG_CMSG_CLOEXEC is a recvmsg(2) "flags" argument
(illumos sys/socket.h defines it), not a struct msghdr member; illumos's
struct msghdr has no msg_flags field at all, so the upstream code does not
compile.  Pass the flag to recvmsg() as intended; msg_flags is an output
field on all platforms.

--- lib/messaging/messages_dgm.c.orig
+++ lib/messaging/messages_dgm.c
@@ -1270,10 +1270,11 @@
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
