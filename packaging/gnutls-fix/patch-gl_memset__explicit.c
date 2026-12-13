$NetBSD$

MPL-2.0 packaging note: illumos libc implements C11 memset_s() with the
constraint handler, which aborts when count > destsz.  GnuTLS' gnulib
memset_explicit() wrapper calls it for zeroization and some call triggers the
handler, killing Samba's kdc workers with SIGABRT ("abort_handler_s:
memset_s: n > smax").  Use gnulib's memset-based fallback instead.

--- gl/memset_explicit.c.orig
+++ gl/memset_explicit.c
@@ -26,7 +26,7 @@
 {
 #if HAVE_EXPLICIT_MEMSET
   return explicit_memset (s, c, len);
-#elif HAVE_MEMSET_S
+#elif 0 /* DIPDAP: illumos memset_s aborts via the C11 constraint handler */
 # if !HAVE_MEMSET_S_SUPPORTS_ZERO
   if (len > 0)
 # endif
