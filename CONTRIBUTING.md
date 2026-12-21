# Contributing

Thanks for your interest in Nesos. Bug reports, ideas and pull requests are welcome.

By taking part you agree to follow the [code of conduct](CODE_OF_CONDUCT.md).

## Reporting a bug or suggesting an idea

Open an issue with the templates provided. For a bug, say what you did, what you expected and what happened, with your Mac model and macOS version.

Security issues are the exception: report them privately, as described in [SECURITY.md](SECURITY.md).

## Making a change

1. For anything larger than a small fix, open an issue first so we can agree on the approach.
2. Set up the project with [Getting started](docs/getting-started.md).
3. Make your change on a branch, with tests where it makes sense (`Tests/NesosKitTests` for the core, `Tests/FeaturesTests` for features).
4. Run `swift build && swift test`. The build must have no warnings.
5. Open a pull request that explains what changes and why.

A new feature is usually a new module: see [Adding a feature](docs/adding-a-feature.md).

## Conventions

- Swift 6 language mode, MainActor by default, structured concurrency (a feature's life is a task).
- `@Observable` for state, Swift Testing for tests.
- Every user-facing string goes through the string catalog: run `scripts/update-strings.sh` and add the French translation in `Sources/NesosApp/Resources/Localizable.xcstrings`.
- No comments that restate the code.
- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org): `feat(scope): …`, `fix(scope): …`, `docs: …`.

## License

By contributing, you agree that your contributions are licensed under the [GNU General Public License v3.0](LICENSE).
