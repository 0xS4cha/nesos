# Releasing

Installed copies update themselves with [Sparkle](https://sparkle-project.org).
They read `appcast.xml` from the latest GitHub release, so each release needs
two files: the disk image and that feed.

1. Raise both `CFBundleShortVersionString` and `CFBundleVersion` in
   `Sources/NesosApp/Info.plist`. Sparkle compares the second one.
2. Write the release notes in a file. The first three points under `## New`
   show in the island.
3. Build and sign:

   ```sh
   scripts/make-dmg.sh
   scripts/make-appcast.sh notes.md
   ```

4. Publish both files on a release tagged `v<version>`:

   ```sh
   gh release create v0.4.0 build/Nesos-0.4.0.dmg build/appcast.xml --title "Nesos 0.4.0" --notes-file notes.md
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
