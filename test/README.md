# Tests

These cover data a reader can't get back: reads, counting and, as they are
added, the database, backups and imports.

## Running them

- Everything: `flutter test`
- One folder or file: `flutter test test/domain`
- Only failures shown: `flutter test -r failures-only`
- Android Studio: right-click `test` and choose Run, or use the arrow beside a test.

GitHub runs them all on every push (`.github/workflows/test.yml`). The Tests run's
page lists each test and how much of `lib/` they cover.

## Where things go

- `data/`, `domain/`, `ui/`, `a11y/`: tests, laid out like `lib/`
- `helpers/`: code the tests share
- `fixtures/`: small sample files, always made up, since the repo is public
