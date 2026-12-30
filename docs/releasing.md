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

Releases are signed with a "Developer ID Application" certificate and notarized by
Apple, so macOS opens them without a warning. `make-dmg.sh` does both when the
certificate is in the keychain, and `release.sh` refuses to publish a build that is
not notarized. Once per Mac:

1. In Xcode › Settings › Accounts, select the team, then Manage Certificates › + ›
   Developer ID Application. Only the account holder can create it.
2. Create an app-specific password on [account.apple.com](https://account.apple.com),
   and keep it in the keychain under the name `nesos`:

   ```sh
   xcrun notarytool store-credentials nesos --apple-id <Apple Account> --team-id <Team ID>
   ```

`scripts/notarize.sh --check` tells whether that password works. What the app may ask
for under the hardened runtime is in `Resources/Nesos.entitlements`: a feature that
needs the camera, the contacts or another protected resource needs its line there.

macOS remembers permissions, such as Accessibility, for the signature of an app, so
keep the same team. Up to 0.21.0, releases were signed with a certificate made by
`scripts/make-certificate.sh`: the first notarized one asks for permissions again.
Without a Developer ID, `make-dmg.sh` still uses that certificate, for tests.

## The signing key

The feed and the disk image are signed with a private key kept in the publisher's
keychain, under the account `nesos`. The app holds the public half, and refuses
anything the key did not sign.

Keep a copy somewhere safe: without it, installed copies can no longer update
themselves. `generate_keys --account nesos -x <file>` exports it, and `-f <file>`
imports it on another Mac. The tool is in `.build/artifacts/sparkle/Sparkle/bin`.
Never commit that file.

A fork needs its own key, and its own `SUFeedURL` and `SUPublicEDKey` in `Info.plist`.
