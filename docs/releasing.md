# Releasing

Installed copies update themselves with [Sparkle](https://sparkle-project.org).
They read `appcast.xml` from the latest GitHub release, so each release needs
two files: the disk image and that feed.

1. Write the release notes in a file outside the repository. The first three
   points under `## New` show in the island, before the update. What shows after
   it is in `Sources/Features/Updates/Novelty.swift`: add the few things worth a
   card there, with the version you are about to release.
2. From an up-to-date `main`, with nothing left to commit:

   ```sh
   scripts/release.sh 0.12.0 ~/notes.md --dry-run   # everything but publishing
   scripts/release.sh 0.12.0 ~/notes.md
   ```

The script raises the version, runs the tests, builds and signs the disk image
and the feed, and asks before it pushes to `main` and publishes. It then checks
that the feed is online. If something fails before that question, `Info.plist`
goes back to what it was.

Last, it starts the workflow of [nesos-web](https://github.com/0xS4cha/nesos-web)
that points the download button to the new version and lists it on the site, and that of
[homebrew-nesos](https://github.com/0xS4cha/homebrew-nesos), which points Homebrew to it.

## The window of the disk image

`scripts/dmg-settings.py` places the icons, and `scripts/make-dmg-background.sh`
draws what is behind them. [dmgbuild](https://dmgbuild.readthedocs.io) puts them
together: `make-dmg.sh` installs it in `.build/dmg-tools`, in the versions and with
the hashes of `scripts/dmg-requirements.txt`. It needs Python 3.

## By hand

1. Raise both `CFBundleShortVersionString` and `CFBundleVersion` in
   `Sources/NesosApp/Info.plist`. Sparkle compares the second one. Commit and push.
2. Build, sign and publish both files on a release tagged `v<version>`:

   ```sh
   scripts/make-dmg.sh
   scripts/make-appcast.sh notes.md
   gh release create v0.12.0 build/Nesos-0.12.0.dmg build/appcast.xml --title "Nesos 0.12.0" --notes-file notes.md
   ```

A latest release without `appcast.xml` stops updates until the next one.

## The certificate

macOS remembers permissions, such as Accessibility, for the signature of an app.
Releases are signed with a certificate made once by `scripts/make-certificate.sh`,
so that they stay valid from one version to the next. `make-dmg.sh` finds it by
its name, "Nesos Release". It is not from Apple: the first launch still needs
**Open Anyway**.

Keep a copy: in Keychain Access, select "Nesos Release" with its private key,
then File › Export Items. A new certificate would make every user grant
permissions again.

## The signing key

The feed and the disk image are signed with a private key kept in the publisher's
keychain, under the account `nesos`. The app holds the public half, and refuses
anything the key did not sign.

Keep a copy somewhere safe: without it, installed copies can no longer update
themselves. `generate_keys --account nesos -x <file>` exports it, and `-f <file>`
imports it on another Mac. The tool is in `.build/artifacts/sparkle/Sparkle/bin`.
Never commit that file.

A fork needs its own key, and its own `SUFeedURL` and `SUPublicEDKey` in `Info.plist`.
