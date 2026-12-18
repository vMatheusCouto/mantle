# Contributing to Mantle

Thanks for helping. These rules keep issues and pull requests easy to follow.

## Issues

- Search first, and add to an existing issue when there is one.
- Use one of the forms, with one bug or request per issue.
- Issues are public. Remove personal information from text, logs and screenshots.
- Report security problems privately, as described in [SECURITY.md](SECURITY.md).

## Pull requests

- Open an issue before starting a new feature or a large change, so we can agree on it first. Small fixes can go straight to a pull request.
- Keep each pull request to one topic.
- Submit only code that you understand, have tested and have the right to share.
- All checks must pass before a pull request is merged.
- Pull requests are squashed into one commit that uses the pull request's title.

### Titles

Titles follow [Conventional Commits](https://www.conventionalcommits.org), and a check enforces this:

```
feat(timer): add a pause button
fix: keep files after a restart
```

The type is one of `feat`, `fix`, `perf`, `refactor`, `docs`, `test`, `build`, `ci` or `chore`. The scope is optional. Add `!` before the colon for a breaking change.

## What fits Mantle

- **Native:** use system controls, materials and behavior instead of imitations.
- **Smooth:** animations must not drop frames.
- **Quiet:** react to events instead of polling, and do no work while nothing changes.
- **Modular:** new features are modules, and modules do not depend on each other.
- **Private:** ask only for the access a feature needs, and keep data on the Mac.
- **Small:** discuss new dependencies in an issue first.

## Checking your change

```sh
swift test --package-path Packages/MantleKit
swift test --package-path Packages/MantleSDK
xcodebuild -project Mantle.xcodeproj -scheme Mantle -derivedDataPath build build
```

## Conduct

Be respectful and keep to the topic. Comments that insult, harass or spam are removed, and repeat offenders are blocked.

## License

Contributions to `Packages/MantleSDK` are licensed under [MIT](Packages/MantleSDK/LICENSE). All other contributions are licensed under [GPL-3.0](LICENSE).
