# Security policy

## Reporting a vulnerability

Please don't open a public issue. Report it privately through GitHub instead: in the repository's **Security** tab, choose **Report a vulnerability**.

Include what an attacker could do, the steps to reproduce it, and the version or commit you tested. You should get an answer within a week.

## Supported versions

Only the latest release gets fixes.

## Scope

In scope: the Nesos app and its Now Playing helper library, how they handle the data they read (notifications, clipboard, calendar, Focus), the permissions they ask for, how updates are checked before they install, how scripts and their output are handled, and how widgets from the gallery are checked before they install. Report a harmful widget in the [nesos-widgets](https://github.com/0xS4cha/nesos-widgets) repository.

Out of scope: macOS itself, third-party apps Nesos reads from, and lrclib.net, the lyrics service.
