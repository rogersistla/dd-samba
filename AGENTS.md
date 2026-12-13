# dd-samba: workspace rules

This project builds a DIPDAP package; the shared rules are in
`/home/fbar/work/AGENTS.md` and the DDPKG contract in
`/home/fbar/work/ddpkg/DDPKG.md`.

- Package source: `pkgsrc/dd-samba` (pkgsrc, derived from `net/samba4`).
- Build host: `root@10.255.4.84` (ai-pkgbuild-lts-01), pkgsrc tree at
  `/opt/pkgsrc`.  Packages land in `/opt/pkgsrc/packages/All`.
- Build: `packaging/build-package.sh` (scp + `bmake clean package` + scp back).
- Test host: `root@10.255.4.83` (aitest-smartos-01).  Run
  `tests/run-tests.sh` there as root.
- Sign/publish through `~/work/ddpkg/packaging/sign-package.sh` and
  `~/work/ddpkg/bin/publish.sh`; never publish unsigned packages.
- Record changes in `README.md` / `docs/TESTLOG.md`; keep the licence notices
  (Samba GPL-3.0, DIPDAP code MPL-2.0).
