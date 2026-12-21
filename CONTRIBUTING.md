# Contributing

Thanks for your interest in contributing. This project is part of an active development portfolio; APIs and behavior may change between releases. Issues and PRs are welcome.

## Reporting issues

When opening an issue, please include:

- The version (or commit) you're on
- Your platform / language runtime version
- A minimal reproduction
- What you expected vs. what happened

If you have a fix or workaround, mention it — even partial information helps.

## Pull requests

1. **Fork** the repository and create a feature branch from `main`.
2. **Make focused changes**: keep each PR scoped to one logical change.
3. **Add tests** for new behavior or bug fixes when there's a reasonable place to put them.
4. **Run existing tests** locally and ensure they pass.
5. **Write a clear commit message** that explains *why* the change is needed, not just *what* changed.
6. **Open a PR** with a description that covers motivation, approach, and any tradeoffs.

Smaller, well-described PRs are merged faster than large multi-purpose ones.

## Code style

- Match the existing style in the file you're editing.
- Run `zig fmt` on the files you change (and `cargo fmt` / `black` in the bindings).
- Add type annotations where the language supports them.
- Avoid drive-by reformatting unrelated code in the same PR.

## Tests

- Add tests for new behavior when there's a reasonable place to put them.
- Update tests that the change breaks rather than deleting them; if behavior is genuinely deprecated, document why in the PR.

## Documentation

- Update the README or docs site (`documentation/`) when public behavior changes.
- New features that are reachable from the public API need at least a one-paragraph note.

## Areas that need help

- Documentation polish and missing examples
- Test coverage on edge cases
- Platform-specific bug reports
- Real-world usage notes

## Building and testing

You need Zig **0.15.2**. `AGENTS.md` lists every command CI runs; at minimum:

```sh
zig build test
zig build engine-test
zig build recording-test
zig build compliance
```

EVM semantics follow the Yellow Paper and the execution specs. If an existing
test disagrees with the spec, fix the test in the same PR and say so. Do not
add performance figures to the docs without a reproducible benchmark.

## Pick an issue

- All open work is on the public roadmap board: https://github.com/orgs/cryptuon/projects/1
- Labels: [`good first issue`](https://github.com/cryptuon/zig-evm/labels/good%20first%20issue) for small, self-contained items; [`help wanted`](https://github.com/cryptuon/zig-evm/labels/help%20wanted) for work the maintainers would welcome; [`agent-ready`](https://github.com/cryptuon/zig-evm/labels/agent-ready) for issues that name the files involved and have "Done when" criteria, suitable for a coding agent.
- Comment on an issue to claim it before you start, keep the PR to one issue, and reference it with `Fixes #N`.
- `AGENTS.md` lists the build, test and lint commands and the project layout.
- The Cryptuon-wide guide is at https://github.com/cryptuon/.github/blob/main/CONTRIBUTING.md.
- Questions are welcome in [Discussions Q&A](https://github.com/cryptuon/zig-evm/discussions/categories/q-a).

## Releasing

Maintainers only. Move the `[Unreleased]` entries in `CHANGELOG.md` under a new `## [X.Y.Z] - YYYY-MM-DD` heading, bump `.version` in `build.zig.zon`, and merge that to `main`.
Then tag the merge commit `vX.Y.Z` and push the tag (`git tag vX.Y.Z && git push origin vX.Y.Z`).
The `Release` job in `ci.yml` builds the libraries and creates the GitHub Release with that `CHANGELOG.md` section as its notes, followed by GitHub's generated PR list.
If the section is missing, the job fails and no release is created.

## Code of conduct

This project follows the Cryptuon [Code of Conduct](https://github.com/cryptuon/.github/blob/main/CODE_OF_CONDUCT.md).

## Questions

Ask in [Discussions Q&A](https://github.com/cryptuon/zig-evm/discussions/categories/q-a) if you're unsure about:

- Whether a contribution is in scope
- How to set up the development environment
- Architecture or design decisions
- Whether a feature is planned

Reaching the maintainers privately: **contact@cryptuon.com**. Security findings go in public issues with the `security` label by default; see [SECURITY.md](SECURITY.md) for the private option.
