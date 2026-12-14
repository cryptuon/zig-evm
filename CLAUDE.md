# CLAUDE.md

Read [AGENTS.md](AGENTS.md) first: it has the exact CI commands (Zig 0.15.2), the source layout, conventions and the "do not touch" list. This file only adds notes specific to Claude Code.

- Run `zig build test`, `zig build engine-test`, `zig build recording-test` and `zig build compliance` before declaring a change done; CI runs all four.
- When a test disagrees with the Yellow Paper, fix the code and the test. Several old tests had been written to match buggy behaviour (operand order, PUSH limb order).
- Never add or restore a speedup figure (the withdrawn "5-6x" in particular) without a committed, reproducible benchmark.
- Do not add AI co-author or "Generated with" lines to commits or PRs.
