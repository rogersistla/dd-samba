# $NetBSD: Makefile,v 1.208 2025/10/23 20:38:54 wiz Exp $
# This Source Code Form is subject to the terms of the Mozilla Public License, v. 2.0.
# If a copy of the MPL was not distributed with this file, You can obtain one at https://mozilla.org/MPL/2.0/.
#
# DIPDAP build of Samba (dd-samba), from pkgsrc net/samba4:
#
#  - Active Directory domain controller support (--with-ads/--with-ldap are
#    already forced by options.mk) and a DC-capable default smb.conf, so
#    "samba-tool domain provision --server-role=dc" no longer fails on the
#    stock "server role = standalone server" line;
#  - POSIX ACL support (the "acl" option) enabled by default.  Without it
#    provisioning dies with "Samba was compiled without the posix ACL support
#    that s3fs requires";
#  - native ZFS/NFSv4 ACL support: vfs_zfsacl is not in upstream's default
#    shared-module list on SunOS, so it is requested explicitly and installed
#    under lib/samba/vfs/zfsacl.so.  The default smb.conf uses it globally;
#  - dd-samba-provision and dd-samba-zfs-setup helpers (sbin) that generate a
#    matching smb.conf before provisioning and prepare a ZFS dataset/share.
#
# Samba is a large C program with a pkgsrc runtime (talloc, tevent, tdb,
# gnutls, python, ...), so unlike the Go dd-* packages it installs under the
# pkgsrc LOCALBASE (/opt/local), not /opt/ddpkg: pkgsrc refuses a PREFIX
# override, and the DDPKG "illumos base libraries only" rule is for static Go
# binaries.  It is still a DIPDAP package: dd-samba, published to the DDPKG
# repository.

DISTNAME=	samba-4.21.9
PKGNAME=	dd-samba-4.21.9nb3
CATEGORIES=	net
MASTER_SITES=	https://download.samba.org/pub/samba/stable/

MAINTAINER=	pkgsrc-users@NetBSD.org
HOMEPAGE=	https://www.samba.org/
COMMENT=	SMB/CIFS protocol server suite
LICENSE=	gnu-gpl-v3

CONFLICTS+=	ja-samba-[0-9]* winbind-[0-9]* ldb-[0-9]* samba-[0-9]*
SUPERSEDES+=	ldb-[0-9]*

GCC_REQD+=	4.4
TOOL_DEPENDS+=	libxslt-[0-9]*:../../textproc/libxslt
TOOL_DEPENDS+=	docbook-xml-[0-9]*:../../textproc/docbook-xml
TOOL_DEPENDS+=	docbook-xsl>=1.79.2:../../textproc/docbook-xsl
DEPENDS+=	p5-JSON>=4.05:../../converters/p5-JSON
DEPENDS+=	p5-Parse-Yapp>=1.05:../../devel/p5-Parse-Yapp
DEPENDS+=	${PYPKGPREFIX}-dns-[0-9]*:../../net/py-dns
DEPENDS+=	${PYPKGPREFIX}-iso8601-[0-9]*:../../time/py-iso8601
DEPENDS+=	${PYPKGPREFIX}-markdown-[0-9]*:../../textproc/py-markdown
# samba-tool domain provision imports samba.gkdi (cryptography).
DEPENDS+=	${PYPKGPREFIX}-cryptography-[0-9]*:../../security/py-cryptography
# Patched build: gnutls memset_s aborts on illumos (see packaging/gnutls-fix).
DEPENDS+=	gnutls>=3.8.11nb2:../../security/gnutls

BUILD_DEFS+=		VARBASE

.include "../../mk/bsd.prefs.mk"

SMB_LIB?=		${PREFIX}/lib

PKG_SYSCONFSUBDIR=	samba
SMB_SHAREDSTATE?=	${PREFIX}/com
SMB_LOCALSTATE?=	${VARBASE}
SMB_INFO?=		${PREFIX}/info
SMB_MAN?=		${PREFIX}/${PKGMANDIR}
SMB_STATE?=		${VARBASE}/db/samba4
SMB_PRIVATE?=		${SMB_STATE}/private
SMB_PID?=		${VARBASE}/run
SMB_CACHE?=		${VARBASE}/run
SMB_LOCK?=		${VARBASE}/run
SMB_LOGFILEBASE?=	${VARBASE}/log
SMB_SOCKETS?=		${VARBASE}/run
SMB_MODULES?=		${SMB_LIB}/samba
SMB_PRIVATELIB?=	${SMB_LIB}/samba/private
SMB_PRIVSOCKETS?=	${VARBASE}/run
SMB_CONFIG?=		${PKG_SYSCONFDIR}
SMB_DATAROOT?=		${PREFIX}/share/samba
SMB_LOCALE?=		${PREFIX}/share/locale
SMB_DOC?=		${PREFIX}/share/doc/samba
SMB_PAMMODULES?=	${SMB_LIB}/samba/security

FILES_SUBST+=		SMB_CONFIG=${SMB_CONFIG}
FILES_SUBST+=		SMB_PID=${SMB_PID}

# mktemp is useful for the replacement adduser script, but don't require
# a full dependency since it's not actually needed by samba.
USE_TOOLS+=		gmake mktemp perl:run pkg-config flex bison

.if ${OPSYS} == "NetBSD"
USE_GNU_ICONV=		yes	# FIXME: something doesn't work on NetBSD
BROKEN_GETTEXT_DETECTION= yes
.endif

# Debugging
#CONFIGURE_ARGS+=	-vvv
#CONFIGURE_ARGS+=	--enable-developer
#CONFIGURE_ARGS+=	--fatal-errors

HAS_CONFIGURE=		yes
CONFIGURE_SCRIPT=	${WRKSRC}/configure
CONFIGURE_ARGS+=	--prefix=${PREFIX}
CONFIGURE_ARGS+=	--infodir=${SMB_INFO}
CONFIGURE_ARGS+=	--mandir=${SMB_MAN}
CONFIGURE_ARGS+=	--datarootdir=${SMB_DATAROOT}
CONFIGURE_ARGS+=	--libdir=${SAMBA_LIB}
CONFIGURE_ARGS+=	--localedir=${SMB_LOCALE}
CONFIGURE_ARGS+=	--docdir=${SMB_DOC}
CONFIGURE_ARGS+=	--with-statedir=${SMB_STATE}
CONFIGURE_ARGS+=	--with-privatedir=${SMB_PRIVATE}
CONFIGURE_ARGS+=	--with-piddir=${SMB_PID}
CONFIGURE_ARGS+=	--with-cachedir=${SMB_CACHE}
CONFIGURE_ARGS+=	--with-lockdir=${SMB_LOCK}
CONFIGURE_ARGS+=	--with-logfilebase=${SMB_LOGFILEBASE}
CONFIGURE_ARGS+=	--with-sockets-dir=${SMB_SOCKETS}
CONFIGURE_ARGS+=	--with-modulesdir=${SMB_MODULES}
CONFIGURE_ARGS+=	--with-privatelibdir=${SMB_PRIVATELIB}
CONFIGURE_ARGS+=	--with-privileged-socket-dir=${SMB_PRIVSOCKETS}
CONFIGURE_ARGS+=	--with-configdir=${SMB_CONFIG}
CONFIGURE_ARGS+=	--with-libiconv=${BUILDLINK_PREFIX.iconv}
CONFIGURE_ARGS+=	--abi-check-disable
CONFIGURE_ARGS+=	--disable-symbol-versions
.if defined(MAKE_JOBS) && !empty(MAKE_JOBS) && !(defined(MAKE_JOBS_SAFE) && ${MAKE_JOBS_SAFE:U:tl} == no)
CONFIGURE_ARGS+=	--jobs=${MAKE_JOBS}
.else
CONFIGURE_ARGS+=	--jobs=1
.endif
CONFIGURE_ARGS+=	--without-gpgme

# Depends on ncurses, explicitly disable for now.
CONFIGURE_ARGS+=	--without-regedit

PY_PATCHPLIST=		yes
MAKE_FLAGS+=		WAF_BINARY=${PYTHONBIN}\ ${WRKSRC}/buildtools/bin/waf

# for winbind option build.
.if "${OPSYS}" != "Darwin" && "${OPSYS}" != "SunOS"
LDFLAGS+=		-Wl,--allow-shlib-undefined
.endif
LDFLAGS+=		${BUILDLINK_LDADD.gettext}
LDFLAGS+=		${COMPILER_RPATH_FLAG}${SMB_PRIVATELIB}

CFLAGS.SunOS+=		-DHAVE_SOLARIS_GETGRENT_R
# workaround https://bugzilla.samba.org/show_bug.cgi?id=12502 for now
CFLAGS.SunOS+=		-DMSG_NOSIGNAL=0
LDFLAGS.SunOS+=		-lsocket -lsendfile

CFLAGS.FreeBSD+=	-DENODATA=ENOATTR

.include "options.mk"

# mdb is built only on LP64 hosts (PR pkg/58947)
PLIST_VARS+=	mdb
.for platform in ${LP64PLATFORMS}
.  if ${MACHINE_PLATFORM:M${platform}}
PLIST.mdb=	yes
.  endif
.endfor

.if !defined(PWD_MKDB)
PWD_MKDB!=	${TYPE} pwd_mkdb 2>&1 | \
		${AWK} '/not found/ { print "pwd_mkdb"; exit } { print $$3 }'
MAKEFLAGS+=	PWD_MKDB=${PWD_MKDB:Q}
.endif
FILES_SUBST+=	MKTEMP=${MKTEMP:Q}
FILES_SUBST+=	PWD_MKDB=${PWD_MKDB:Q}

INSTALLATION_DIRS+=	${DOCDIR} ${EGDIR} sbin

DOCDIR=		share/doc/${PKGBASE}
EGDIR=		share/examples/${PKGBASE}
CONF_FILES=	${PREFIX}/${EGDIR}/smb.conf.default ${SMB_CONFIG}/smb.conf
OWN_DIRS_PERMS=	${SMB_PRIVATE} ${REAL_ROOT_USER} ${REAL_ROOT_GROUP} 0700
OWN_DIRS_PERMS+=	${SMB_PRIVATE}/tls ${REAL_ROOT_USER} ${REAL_ROOT_GROUP} 0700
OWN_DIRS_PERMS+=	${VARBASE}/log/samba ${REAL_ROOT_USER} ${REAL_ROOT_GROUP} 0755
RCD_SCRIPTS+=	samba nmbd smbd ${WINBINDD_RCD_SCRIPT}

SUBST_CLASSES+=		docbook
SUBST_MESSAGE.docbook=	Fixing docbook URLs.
SUBST_FILES.docbook+=	buildtools/wafsamba/wafsamba.py
SUBST_FILES.docbook+=	ctdb/doc/*.xml
SUBST_FILES.docbook+=	docs-xml/build/DTD/samba-doc
SUBST_FILES.docbook+=	docs-xml/xslt/*.xsl
SUBST_FILES.docbook+=	lib/ldb/docs/builddocs.sh
SUBST_FILES.docbook+=	librpc/tools/*.xml
SUBST_FILES.docbook+=	*/*/man/*.xml
SUBST_FILES.docbook+=	*/*/*/man/*.xml
SUBST_STAGE.docbook=	pre-configure
SUBST_SED.docbook=	-e 's,http://www.oasis-open.org/docbook/xml,${PREFIX}/share/xml/docbook,g'
SUBST_SED.docbook+=	-e 's,http://docbook.sourceforge.net/release/xsl/current,${PREFIX}/share/xsl/docbook,g'

SUBST_CLASSES+=		paths
SUBST_MESSAGE.paths=	Fixing paths.
SUBST_FILES.paths=	${WRKDIR}/adduser.sh ${WRKDIR}/deluser.sh
SUBST_FILES.paths+=	third_party/heimdal_build/roken.h
SUBST_STAGE.paths=	pre-configure
SUBST_SED.paths+=	-e 's,@PERL@,${PERL5},g'
SUBST_VARS.paths=	AWK CAT MKTEMP RM PWD_MKDB SH PERL PKG_SYSCONFBASE

SUBST_CLASSES+=		logpath
SUBST_MESSAGE.logpath=	Fixing log path.
SUBST_FILES.logpath=	examples/smb.conf.default
SUBST_STAGE.logpath=	pre-configure
SUBST_SED.logpath+=	-e 's,/usr/local/samba/var/log.%m,${SMB_LOGFILEBASE}/log.%m,g'

SMF_INSTANCES=	ad-dc

CTF_FILES_SKIP+=	lib/libdcerpc-samr.so.*	# empty

post-extract:
	${CP} ${FILESDIR}/adduser.sh ${FILESDIR}/deluser.sh ${WRKDIR}

post-install:
	${RUN} cd ${WRKSRC}/docs-xml/registry; for f in *.reg; do \
		${INSTALL_DATA} $${f} ${DESTDIR}${PREFIX}/${DOCDIR}/$${f}; \
	done
	${INSTALL_SCRIPT} ${WRKDIR}/adduser.sh \
		${DESTDIR}${PREFIX}/${EGDIR}/adduser.sh
	${INSTALL_SCRIPT} ${WRKDIR}/deluser.sh \
		${DESTDIR}${PREFIX}/${EGDIR}/deluser.sh
	${INSTALL_DATA} ${WRKSRC}/examples/LDAP/samba.schema \
		${DESTDIR}${PREFIX}/${EGDIR}
	${INSTALL_DATA} ${FILESDIR}/smb.conf.dd-dc \
		${DESTDIR}${PREFIX}/${EGDIR}/smb.conf.default
	${INSTALL_DATA} ${WRKSRC}/examples/smb.conf.default \
		${DESTDIR}${PREFIX}/${EGDIR}/smb.conf.upstream
	${INSTALL_DATA} ${FILESDIR}/README.DIPDAP \
		${DESTDIR}${PREFIX}/${DOCDIR}/README.DIPDAP
	${INSTALL_SCRIPT} ${FILESDIR}/dd-samba-provision \
		${DESTDIR}${PREFIX}/sbin/dd-samba-provision
	${INSTALL_SCRIPT} ${FILESDIR}/dd-samba-zfs-setup \
		${DESTDIR}${PREFIX}/sbin/dd-samba-zfs-setup

REPLACE_PERL+=		librpc/tables.pl
REPLACE_PERL+=		pidl/pidl
REPLACE_PERL+=		pidl/tests/*.pl
REPLACE_PERL+=		script/*.pl
REPLACE_PERL+=		source3/script/*.pl
REPLACE_PERL+=		source4/script/*.pl
REPLACE_PERL+=		source4/scripting/bin/nsupdate-gss
REPLACE_PERL+=		third_party/nss_wrapper/nss_wrapper.pl
REPLACE_PYTHON+=	buildtools/bin/waf
REPLACE_PYTHON+=	source3/script/samba-log-parser
REPLACE_PYTHON+=	source4/setup/wscript_build
REPLACE_PYTHON+=	source4/scripting/bin/*

.if "${OPSYS}" == "Linux"
.include "../../devel/libuuid/buildlink3.mk"
.endif
.include "../../archivers/libarchive/buildlink3.mk"
.include "../../converters/libiconv/buildlink3.mk"
.include "../../databases/lmdb/buildlink3.mk"
.include "../../databases/tdb/buildlink3.mk"
.include "../../devel/cmocka/buildlink3.mk"
.include "../../devel/gettext-lib/buildlink3.mk"
.include "../../devel/popt/buildlink3.mk"
.include "../../devel/readline/buildlink3.mk"
BUILDLINK_API_DEPENDS.talloc+=	talloc>=2.4.0
.include "../../devel/talloc/buildlink3.mk"
.include "../../devel/tevent/buildlink3.mk"
.include "../../devel/zlib/buildlink3.mk"
.include "../../lang/python/application.mk"
.include "../../lang/python/batteries-included.mk"
.include "../../lang/python/extension.mk"
.include "../../security/gnutls/buildlink3.mk"
.include "../../security/libgcrypt/buildlink3.mk"
.include "../../textproc/jansson/buildlink3.mk"
.include "../../mk/bsd.pkg.mk"
