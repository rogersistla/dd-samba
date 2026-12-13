# illumos GnuTLS fix for dd-samba

GnuTLS 3.8.11's gnulib zeroization helper (`gl/memset_explicit.c`) calls the
system `memset_s()`.  On current illumos, `memset_s()` is the C11 Annex K
function and invokes the constraint handler (`abort_handler_s`) when it thinks
`count > destsz`.  Samba's AD DC hits that path at startup and every kdc
pre-fork worker dies with SIGABRT:

```
abort_handler_s: memset_s: n > smax
prefork_child_pipe_handler: ... terminated with signal 6
```

Samba cannot work around this from its own code.  The fix here makes gnulib
use its portable `memset` fallback instead of the platform `memset_s()`.

## Patch

`patch-gl_memset__explicit.c`:

```
-#elif HAVE_MEMSET_S
+#elif 0 /* DIPDAP: illumos memset_s aborts via the C11 constraint handler */
```

## Build `gnutls-3.8.11nb2`

On the build host (root@10.255.4.84):

```sh
rm -rf /opt/pkgsrc/wip/gnutls
cp -R /opt/pkgsrc/security/gnutls /opt/pkgsrc/wip/gnutls
cd /opt/pkgsrc/wip/gnutls
sed -i 's/^PKGREVISION=\t1$/PKGREVISION=\t2/' Makefile
cp /path/to/patch-gl_memset__explicit.c patches/
bmake makepatchsum
bmake clean package
```

Output: `/opt/pkgsrc/packages/All/gnutls-3.8.11nb2.tgz`.

Sign and publish (regular package, SmartOS repository):

```sh
~/work/ddpkg/packaging/sign-package.sh gnutls-3.8.11nb2.tgz
~/work/ddpkg/bin/publish.sh SmartOS/2025Q4/x86_64 gnutls-3.8.11nb2-signed.tgz
```

`dd-samba` depends on `gnutls>=3.8.11nb2`; on a zone without the patched
package the DC kdc workers will crash-loop with the `memset_s` abort.

Verify after installing:

```sh
nm -D /opt/local/lib/libgnutls.so | grep "U memset_s"   # no output
```
