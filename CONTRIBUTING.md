# Contributing

Run these before you open a pull request:

```sh
dart format .
flutter analyze
flutter test
(cd example && flutter test)
```

Write a failing test first. Send real key events when keys matter. The code
in `doc/getting-started.md` and `doc/analytics.md` is the code of the example, and
a test in `example/test` compares them.

## Branches and commits

`main` is always ready to release. Work on a short-lived branch, such as
`feat/chapter-markers` or `fix/seek-at-end`, and open a pull request to `main`.
Pull requests are squashed, so the title becomes the commit. Titles follow
[Conventional Commits](https://www.conventionalcommits.org): `feat: ...`,
`fix: ...`, `docs: ...`, with a `!` for a breaking change (`feat!: ...`).

## Versions

Versions follow Dart's rules before 1.0.0: `0.1.1` adds features or fixes,
`0.2.0` breaks something. Add your change to `CHANGELOG.md` under
`## Unreleased`. Each release is a tag `vX.Y.Z` on `main` with a GitHub Release.

## Release checklist

1. Check that `repository` and `issue_tracker` in `pubspec.yaml` open.
2. Check that CI passes, with the job on the oldest supported Flutter.
3. Set the version in `pubspec.yaml`, add its entry to `CHANGELOG.md`, and
   update the constraint under "Install" in the README if it no longer fits.
4. Run `flutter pub get` in `example`, so that its `pubspec.lock` has the new
   version.
5. Run `dart pub publish --dry-run` on a clean tree, then publish.
6. Publish this package before `astraplay_webos`, whose example uses it.
