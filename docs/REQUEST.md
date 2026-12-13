I want to run Samba on SmartOS native PKGSRC zone but the pkg was built to be a Standalone server it seems not a domain controller. It is missing support for ZFS. Please build/compile a ddpkg version of Samnba called dd-samba, that will run as a Domain Controller (dc) and support native ZFS. When buidling the ddpkg version ensure that the default smb.conf created will support ZFS. I created a directory in ~/work/dd-samba for the build. Use ai-pkgbuild-lts-01 server to build it and aitest-smartos-01 to test it under. 

See the below for the error that I get when I tried to install the stock PKGSRC pkg for the error details:



[root@ADS ~]# pkgin se samba
openldap-smbk5pwd-2.6.10  Samba and Kerberos password sync for OpenLDAP
samba-4.21.9nb1      SMB/CIFS protocol server suite
samba-4.18.11        SMB/CIFS protocol server suite (4.18.x)
samba-3.6.25nb49     SMB/CIFS protocol server suite
smbchartool-2.3anb13  File name conversion tool for Samba
smbldap-tools-0.9.6nb11  Set of ldap administration scripts for samba

=: package is installed and up-to-date
<: package is installed but newer version is available
>: installed package has a greater version than available package
[root@ADS ~]# pkgin in samba-4.18.11 
calculating dependencies...done.

39 packages to install:
  avahi-0.8nb8 cmocka-1.1.8 dbus-1.16.2nb2 expat-2.7.3 gdbm-1.26 glib2-2.84.4nb1 gnutls-3.8.11nb1 jansson-2.14.1 libICE-1.1.2 libSM-1.2.6 libX11-1.8.12
  libXau-1.0.12 libXdmcp-1.1.5 libXt-1.3.1 libarchive-3.8.3 libdaemon-0.14nb2 libffi-3.5.2 libgcrypt-1.11.2 libgpg-error-1.56 libtasn1-4.20.0 libxcb-1.17.0
  lmdb-0.9.33 mozilla-rootcerts-1.1.20260908nb2 mpdecimal-4.0.1 nettle-3.10.2 p11-kit-0.25.10 p5-JSON-4.10nb3 p5-Parse-Yapp-1.21nb8 popt-1.19 py313-dns-2.8.0
  py313-idna-3.11 py313-iso8601-2.1.0nb2 py313-markdown-3.10 python313-3.13.11 samba-4.18.11 sqlite3-3.51.1 talloc-2.4.3 tdb-1.4.14 tevent-0.16.2

0 to remove, 0 to refresh, 0 to upgrade, 39 to install
31M to download, 514M of additional disk space will be used

proceed ? [Y/n] y
[1/1] samba-4.18.11.tgz                                                                                                      100%   31MB   6.2MB/s   00:05    
[1/39] installing libXau-1.0.12...
[2/39] installing libICE-1.1.2...
[3/39] installing libXdmcp-1.1.5...
[4/39] installing libSM-1.2.6...
[5/39] installing libxcb-1.17.0...
[6/39] installing libX11-1.8.12...
[7/39] installing libXt-1.3.1...
[8/39] installing libffi-3.5.2...
[9/39] installing python313-3.13.11...
[10/39] installing glib2-2.84.4nb1...
No schema files found: doing nothing.
[11/39] installing libtasn1-4.20.0...
[12/39] installing mozilla-rootcerts-1.1.20260908nb2...
[13/39] installing expat-2.7.3...
[14/39] installing sqlite3-3.51.1...
[15/39] installing libgpg-error-1.56...
[16/39] installing cmocka-1.1.8...
[17/39] installing py313-idna-3.11...
[18/39] installing p11-kit-0.25.10...
p11-kit-0.25.10: copying /opt/local/share/examples/p11-kit/pkcs11.conf.example to /opt/local/etc/pkcs11.conf
[19/39] installing nettle-3.10.2...
[20/39] installing talloc-2.4.3...
[21/39] installing libdaemon-0.14nb2...
[22/39] installing mpdecimal-4.0.1...
[23/39] installing dbus-1.16.2nb2...
dbus-1.16.2nb2: setting permissions on /opt/local/libexec/dbus-daemon-launch-helper (o=root, g=dbus, m=4511)
===========================================================================
This package has SMF support.  You may use svcadm(1M) to 'enable', 'disable'
or 'restart' services.  To enable the instance(s) for this package, run:

        /usr/sbin/svcadm enable -r svc:/pkgsrc/dbus:default

Use svcs(1) to check on service status.  See smf(5) for more information.
===========================================================================
[24/39] installing gdbm-1.26...
[25/39] installing popt-1.19...
[26/39] installing py313-markdown-3.10...
[27/39] installing p5-Parse-Yapp-1.21nb8...
[28/39] installing libarchive-3.8.3...
[29/39] installing gnutls-3.8.11nb1...
[30/39] installing py313-iso8601-2.1.0nb2...
[31/39] installing avahi-0.8nb8...
avahi-0.8nb8: copying /opt/local/share/examples/avahi/avahi-daemon.conf to /opt/local/etc/avahi/avahi-daemon.conf
avahi-0.8nb8: copying /opt/local/share/examples/avahi/avahi-dnsconfd.action to /opt/local/etc/avahi/avahi-dnsconfd.action
avahi-0.8nb8: copying /opt/local/share/examples/avahi/hosts to /opt/local/etc/avahi/hosts
avahi-0.8nb8: copying /opt/local/share/examples/avahi/services/sftp-ssh.service to /opt/local/etc/avahi/services/sftp-ssh.service
avahi-0.8nb8: copying /opt/local/share/examples/avahi/services/ssh.service to /opt/local/etc/avahi/services/ssh.service
avahi-0.8nb8: copying /opt/local/share/examples/avahi/avahi-dbus.conf to /opt/local/etc/dbus-1/system.d/avahi-dbus.conf
===========================================================================
This package has SMF support.  You may use svcadm(1M) to 'enable', 'disable'
or 'restart' services.  To enable the instance(s) for this package, run:

        /usr/sbin/svcadm enable -r svc:/pkgsrc/avahi:default

Use svcs(1) to check on service status.  See smf(5) for more information.
===========================================================================
[32/39] installing jansson-2.14.1...
[33/39] installing lmdb-0.9.33...
[34/39] installing p5-JSON-4.10nb3...
[35/39] installing py313-dns-2.8.0...
[36/39] installing tevent-0.16.2...
[37/39] installing tdb-1.4.14...
[38/39] installing libgcrypt-1.11.2...
[39/39] installing samba-4.18.11...
samba-4.18.11: copying /opt/local/share/examples/samba/smb.conf.default to /opt/local/etc/samba/smb.conf
===========================================================================
This package has SMF support.  You may use svcadm(1M) to 'enable', 'disable'
or 'restart' services.  To enable the instance(s) for this package, run:

        /usr/sbin/svcadm enable -r svc:/pkgsrc/samba:smbd
        /usr/sbin/svcadm enable -r svc:/pkgsrc/samba:nmbd

Use svcs(1) to check on service status.  See smf(5) for more information.
===========================================================================
pkg_install warnings: 0, errors: 0
reading local summary...
processing local summary...
[root@ADS ~]# samba-tool domain provision   --server-role=dc   --use-rfc2307   --dns-backend=SAMBA_INTERNAL   --realm=EXAMPLE.COM   --domain=EXAMPLE 
INFO 2026-12-11 01:09:58,138 pid:10596 /opt/local/lib/python3.13/site-packages/samba/netcmd/domain.py #463: Administrator password will be set randomly!
ERROR(<class 'samba.provision.ProvisioningError'>): Provision failed - ProvisioningError: guess_names: 'server role=standalone server' in /opt/local/etc/samba/smb.conf must match chosen server role 'active directory domain controller'!  Please remove the smb.conf file and let provision generate it
[root@ADS ~]# rm /opt/local/etc/sa
samba/ sasl2/ 
[root@ADS ~]# rm /opt/local/etc/samba/smb.conf 
[root@ADS ~]# samba-tool domain provision   --server-role=dc   --use-rfc2307   --dns-backend=SAMBA_INTERNAL   --realm=EXAMPLE.COM   --domain=EXAMPLE 
INFO 2026-12-11 01:10:21,475 pid:10603 /opt/local/lib/python3.13/site-packages/samba/netcmd/domain.py #463: Administrator password will be set randomly!
INFO 2026-12-11 01:10:21,483 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #2113: Looking up IPv4 addresses
INFO 2026-12-11 01:10:21,484 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #2130: Looking up IPv6 addresses
WARNING 2026-12-11 01:10:21,484 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #2137: No IPv6 address will be assigned
INFO 2026-12-11 01:10:21,979 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #2279: Setting up share.ldb
INFO 2026-12-11 01:10:22,039 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #2283: Setting up secrets.ldb
INFO 2026-12-11 01:10:22,098 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #2288: Setting up the registry
INFO 2026-12-11 01:10:22,262 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #2291: Setting up the privileges database
INFO 2026-12-11 01:10:22,352 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #2294: Setting up idmap db
INFO 2026-12-11 01:10:22,414 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #2301: Setting up SAM db
INFO 2026-12-11 01:10:22,445 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #881: Setting up sam.ldb partitions and settings
INFO 2026-12-11 01:10:22,447 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #893: Setting up sam.ldb rootDSE
INFO 2026-12-11 01:10:22,458 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1306: Pre-loading the Samba 4 and AD schema
Unable to determine the DomainSID, can not enforce uniqueness constraint on local domainSIDs

INFO 2026-12-11 01:10:22,564 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1384: Adding DomainDN: DC=example,DC=com
INFO 2026-12-11 01:10:22,604 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1416: Adding configuration container
INFO 2026-12-11 01:10:22,642 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1431: Setting up sam.ldb schema
INFO 2026-12-11 01:10:25,638 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1451: Setting up sam.ldb configuration data
INFO 2026-12-11 01:10:25,802 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1493: Setting up display specifiers
INFO 2026-12-11 01:10:27,661 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1501: Modifying display specifiers and extended rights
INFO 2026-12-11 01:10:27,696 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1508: Adding users container
INFO 2026-12-11 01:10:27,697 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1514: Modifying users container
INFO 2026-12-11 01:10:27,698 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1517: Adding computers container
INFO 2026-12-11 01:10:27,699 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1523: Modifying computers container
INFO 2026-12-11 01:10:27,700 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1527: Setting up sam.ldb data
INFO 2026-12-11 01:10:27,831 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1558: Setting up well known security principals
INFO 2026-12-11 01:10:27,870 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1572: Setting up sam.ldb users and groups
INFO 2026-12-11 01:10:28,023 pid:10603 /opt/local/lib/python3.13/site-packages/samba/provision/__init__.py #1580: Setting up self join
Repacking database from v1 to v2 format (first record CN=Shell-Property-Pages,CN=Schema,CN=Configuration,DC=example,DC=com)
Repack: re-packed 10000 records so far
Repacking database from v1 to v2 format (first record CN=nTDSDSA-Display,CN=406,CN=DisplaySpecifiers,CN=Configuration,DC=example,DC=com)
Repacking database from v1 to v2 format (first record CN=10b3ad2a-6883-4fa7-90fc-6377cbdc1b26,CN=Operations,CN=DomainUpdates,CN=System,DC=example,DC=com)
fsp_get_io_fd: fsp [/var/db/samba4/sysvol/tmpkmd5p617] is a path referencing fsp
ERROR(<class 'samba.provision.ProvisioningError'>): Provision failed - ProvisioningError: Samba was compiled without the posix ACL support that s3fs requires.  Try installing libacl1-dev or libacl-devel, then re-run configure and make.
[root@ADS ~]# 
