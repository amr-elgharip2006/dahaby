# Contributing to Dahaby

Any contribution is welcome: code, a bug fix, a translation, or even a suggestion.

## Steps

1. **Fork** the repo to your account.
2. Create a new branch with a clear name:
   ```bash
   git checkout -b feature/price-alerts
   ```
3. Make your changes, and make sure the code is sound:
   ```bash
   flutter analyze
   flutter test
   ```
4. Commit with a clear message, and push to your fork.
5. Open a **Pull Request** against `main` and explain what you did and why.

## Simple rules

- One thing per Pull Request.
- No direct pushes to `main`. Everything goes through a Pull Request.
- Keep the code split: `data` / `logic` / `ui`.
- Run `dart format .` before you commit.
- If the change is big, open an Issue first so we can discuss it.

## Found a problem?

Open an Issue and write: what happened, what you expected, and the steps to reproduce the problem.
