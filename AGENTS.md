# AGENTS.md

Notes for coding agents (and humans) working on zig-evm, an embeddable Ethereum Virtual Machine in Zig with experimental parallel (Block-STM) execution and a C ABI.

## Commands

These match `.github/workflows/ci.yml`. The code targets **Zig 0.15.2** exactly (declared as `minimum_zig_version` in `build.zig.zon` and pinned as `ZIG_VERSION` in CI); 0.14 and earlier, and 0.16 and later, do not build.

```sh
zig build test                              # unit tests (test.zig imports every tests/*.zig file)
zig build engine-test                       # Block-STM engine tests (test_engine.zig)
zig build recording-test                    # access recording, EIP-2929, replay, state tests
zig build compliance                        # 27 built-in vectors (not the official ethereum/tests)
zig build run -Doptimize=ReleaseFast        # CLI demo
zig build lib -Doptimize=ReleaseFast        # libzigevm.{a,so} + zigevm.h into zig-out/
zig build benchmark -Doptimize=ReleaseFast  # micro-benchmarks (smoke run in CI)
zig build parallel-opt -Doptimize=ReleaseFast
zig test src/bigint.zig                     # one file's tests
```

Bindings (build the library first with `zig build lib`):

```sh
cd bindings/rust && cargo test --release    # build.rs links ../../zig-out/lib, or set ZIGEVM_LIB_DIR
pip install -e bindings/python              # ctypes wrapper; CI runs a SUB smoke test
```

The JavaScript bindings (`bindings/js`, ffi-napi) are not run in CI.

## Layout

- `src/main.zig`: the `EVM` struct, `Opcode` enum, gas table (`getGasCost`), opcode registration (`loadOpcodes`) and the interpreter loop (`execute`).
- `src/opcodes/`: one file per opcode, each exporting `getImpl()`; the `execute` function pops operands and pushes the result.
- `src/bigint.zig`: 256-bit integers. Limbs are little-endian: `data[0]` is least significant. `fromBytes`/`toBytes` convert to big-endian EVM words.
- `src/block_stm.zig`, `src/mvcc.zig`, `src/access_set.zig`, `src/state_key.zig`: the Block-STM reference executor (single-threaded). `src/evm_block.zig` runs real bytecode through it.
- `src/parallel.zig`, `src/parallel_optimized.zig`: experimental wave schedulers. `src/batch_executor.zig`: batch execution used by the FFI.
- `src/ffi.zig` + `include/zigevm.h`: the C ABI. `bindings/{python,rust,js}`: language wrappers.
- `src/parallelism_report.zig`, `src/trace_report.zig`: conflict-structure reports. `src/state_test*.zig`: state-test replay.
- `tests/`: unit tests, imported from `test.zig`. `test_engine.zig`, `test_recording.zig` and `compliance_main.zig` sit at the repo root so `../src` imports stay inside the module root.
- `docs/`: Markdown docs. `documentation/`: the mkdocs site (docs.cryptuon.com/zig-evm).

## Conventions

- Stack operand order follows the Yellow Paper: the first value popped is `a` (mu_s[0]), the second is `b`. `SUB` computes `a - b`. In tests, push operands right to left, as compiled code does.
- Signed arithmetic uses the 256-bit BigInt helpers (`sdiv`, `smod`, `slt`, `sgt`, `sar`, `negate`). Do not shortcut through the low 64 bits.
- `EVM.deinit` frees account code and return data; account `code` must be allocator-owned, never a static slice.
- Shared state touched by worker threads must be behind a mutex; the schedulers keep a `results_mutex`.
- Use `std.array_list.Managed` only where the code already does; new code uses unmanaged `std.ArrayList(T)` with an explicit allocator.
- Keep GitHub Actions pinned by commit SHA, as in the existing workflow.
- Add tests for behaviour changes. Tests must not need network access.

## Do not touch

- Performance or speedup claims in `README.md`, `ROADMAP.md`, `docs/` or `documentation/`. Do not add a figure without a reproducible benchmark committed alongside it.
- The `release` job in `.github/workflows/ci.yml` unless the issue is about releases.
- `include/zigevm.h` and exported `src/ffi.zig` signatures unless the issue asks for an ABI change; the bindings depend on them.
- Lockfiles beyond what your change needs.

## Picking work

- Look for issues labelled [`agent-ready`](https://github.com/cryptuon/zig-evm/issues?q=is%3Aissue+is%3Aopen+label%3Aagent-ready): they name the files involved and list "Done when" criteria.
- All open work is on the roadmap board: https://github.com/orgs/cryptuon/projects/1
- Comment on the issue to claim it, keep the PR to one issue, and link it with `Fixes #N`.
- See `CONTRIBUTING.md` for the PR flow.
