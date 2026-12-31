<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.svg">
    <img src=".github/assets/banner-light.svg" alt="Zig EVM: embeddable EVM in Zig exploring Block-STM parallel execution" width="100%">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/cryptuon/zig-evm/actions/workflows/ci.yml"><img src="https://github.com/cryptuon/zig-evm/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="License: MIT"></a>
  <a href="#status"><img src="https://img.shields.io/badge/status-research_prototype-orange" alt="Status: research prototype"></a>
  <a href="#status"><img src="https://img.shields.io/badge/token-none-lightgrey" alt="Token: none"></a>
  <a href="https://ziglang.org/download/#release-0.15.2"><img src="https://img.shields.io/badge/Zig-0.15.2-f7a41d?logo=zig&logoColor=white" alt="Zig 0.15.2"></a>
  <a href="https://github.com/cryptuon/zig-evm/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22"><img src="https://img.shields.io/github/issues/cryptuon/zig-evm/good%20first%20issue?label=good%20first%20issues" alt="Good first issues"></a>
  <a href="https://github.com/cryptuon/zig-evm/discussions"><img src="https://img.shields.io/github/discussions/cryptuon/zig-evm" alt="Discussions"></a>
</p>

<p align="center">
  <a href="https://docs.cryptuon.com/zig-evm/">Docs</a> ·
  <a href="https://zig-evm.cryptuon.com/">Website</a> ·
  <a href="https://github.com/orgs/cryptuon/projects/1">Roadmap board</a> ·
  <a href="https://github.com/cryptuon/zig-evm/discussions">Discussions</a> ·
  <a href="CONTRIBUTING.md">Contributing</a> ·
  <a href="https://github.com/cryptuon/talent">Talent hub</a>
</p>

## What and why

Zig EVM is an embeddable Ethereum Virtual Machine written in Zig, with
experimental Block-STM parallel transaction execution and a C ABI so Python,
Rust and C can embed the interpreter directly. It is an execution engine, not a
chain: the goal is a library you can link into an L2 sequencer, rollup prover,
simulator or indexer. Parallel EVM execution is now on Ethereum's own roadmap
([EIP-7928 Block-Level Access Lists](https://eips.ethereum.org/EIPS/eip-7928),
part of Glamsterdam); Zig EVM explores the parallel core as a small library
rather than a new network.

<p align="center"><img src=".github/assets/terminal.svg" alt="Terminal session: zig build compliance passes 27 of 27 built-in vectors, a JSON state test replays with 0 mismatches, and parallel-report prints the conflict-structure speedup bound for a synthetic block" width="860"></p>

## Status

**Research prototype.** The interpreter passes its own unit tests and a small
set of built-in vectors, but it does not yet run the official Ethereum test
suites, lacks Shanghai/Cancun opcodes such as `PUSH0`, `MCOPY` and
`SELFDESTRUCT` (Cancun's `TLOAD`/`TSTORE` are implemented), and has not been
audited. There is no wall-clock benchmark of parallel
against sequential execution yet, so this README makes no speedup claim; see
[Performance](#performance).

| | |
|---|---|
| **Works** | Interpreter with about 140 opcodes including `TLOAD`/`TSTORE` (EIP-1153), 256-bit arithmetic, EIP-2929 gas and EIP-3529 refunds, intrinsic transaction gas (calldata, creation, access lists, warm coinbase, Prague floor, Osaka cap), exceptional halts that consume the frame's gas, nested calls; precompiles 0x01-0x09; single-threaded Block-STM reference executor on real bytecode; conflict-structure reports; C ABI with Python and Rust bindings (tested in CI on Linux, macOS and Windows) and JavaScript bindings via Koffi (tested in CI on Linux) |
| **In progress** | Conformance against the official Ethereum tests; experimental wave schedulers; memory-expansion gas in every memory-touching opcode ([#30](https://github.com/cryptuon/zig-evm/issues/30)); CREATE/CREATE2 code-deposit gas, size limits and collision rules ([#33](https://github.com/cryptuon/zig-evm/issues/33)); `SELFDESTRUCT` with EIP-6780 semantics ([#26](https://github.com/cryptuon/zig-evm/issues/26)) |
| **Planned** | Shanghai/Cancun opcodes (`PUSH0` first), multi-threaded Block-STM scheduler and a reproducible parallel-vs-sequential benchmark, differential fuzzing, independent audit, versioned ABI ([Roadmap](ROADMAP.md)) |

**Token:** none. This project has no token, and none is planned.

## How it works

```mermaid
flowchart TB
    subgraph Hosts["Embedders"]
        PY["Python bindings - bindings/python"]
        RS["Rust bindings - bindings/rust"]
        JS["JS bindings - bindings/js (Koffi)"]
        CH["C programs - include/zigevm.h"]
    end

    FFI["C ABI - src/ffi.zig"]
    BATCH["Batch executor - src/batch_executor.zig"]
    WAVE["Wave schedulers (experimental) - src/parallel.zig, src/parallel_optimized.zig"]

    subgraph Interp["EVM interpreter: src/main.zig"]
        OPS["Opcodes - src/opcodes/"]
        CORE["Stack, memory, call frames - src/stack.zig, src/memory.zig, src/call_frame.zig"]
        BIG["256-bit integers - src/bigint.zig"]
        STATE["Account state and storage - Account map in src/main.zig"]
    end

    PRE["Precompiles 0x01-0x09 - src/precompiles.zig"]

    subgraph STM["Block-STM reference (single-threaded)"]
        EB["Block runner - src/evm_block.zig"]
        BS["Scheduler, validation, re-execution - src/block_stm.zig"]
        MV["Multi-version store - src/mvcc.zig"]
    end

    REP["Conflict reports - src/parallelism_report.zig, src/trace_report.zig"]
    MT["Multi-threaded Block-STM (planned)"]

    PY --> FFI
    RS --> FFI
    JS --> FFI
    CH --> FFI
    FFI --> Interp
    FFI --> BATCH
    BATCH --> WAVE
    BATCH --> Interp
    WAVE --> Interp
    OPS -- "CALL to 0x01-0x09" --> PRE
    EB --> BS
    BS --> MV
    EB --> Interp
    REP --> BS
    BS -.-> MT

    style MT stroke-dasharray: 5 5
```

The interpreter (`src/main.zig`) dispatches each opcode to its own file in
`src/opcodes/` and keeps account balances, code and storage in memory. The
Block-STM path runs a block of real transactions through a multi-version store,
validates read/write sets and re-executes on conflict, proving that the
committed state matches sequential execution. The C ABI exposes single
execution and batch execution to the language bindings. See
[`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) and
[`docs/PARALLEL.md`](docs/PARALLEL.md).

## Features

| Feature | Status | Link |
|---|---|---|
| Interpreter, about 140 opcodes (arithmetic, bitwise, stack, memory, storage, control flow, logs, Keccak-256) | ✅ works | [`src/opcodes/`](src/opcodes/), [`docs/OPCODES.md`](docs/OPCODES.md) |
| 256-bit arithmetic with modular and signed operations | ✅ works | [`src/bigint.zig`](src/bigint.zig) |
| Gas metering: static costs, EIP-2929 warm/cold access, EIP-3529 refunds; exceptional halts consume all gas given to the frame | ✅ works | [`src/main.zig`](src/main.zig) |
| Nested calls: CALL, DELEGATECALL, STATICCALL, CREATE, CREATE2 | ✅ works | [`src/call_frame.zig`](src/call_frame.zig) |
| Intrinsic transaction gas: calldata, contract creation, EIP-2930 access lists, warm coinbase, Prague calldata floor, Osaka gas-limit cap | ✅ works | [Transaction gas](#transaction-gas) |
| Transient storage: `TLOAD`/`TSTORE` (EIP-1153) | ✅ works | [`src/opcodes/tload.zig`](src/opcodes/tload.zig), [`src/opcodes/tstore.zig`](src/opcodes/tstore.zig) |
| Memory-expansion gas in every memory-touching opcode | 🚧 in progress | [#30](https://github.com/cryptuon/zig-evm/issues/30) |
| CREATE/CREATE2 code-deposit gas, size limits, `0xEF` prefix, nonce and collision rules | 🚧 in progress | [#33](https://github.com/cryptuon/zig-evm/issues/33) |
| Precompiles 0x01-0x09 (ecrecover, SHA-256, RIPEMD-160, identity, modexp, BN254 add/mul/pairing, BLAKE2f) | ✅ works | [`src/precompiles.zig`](src/precompiles.zig) |
| Block-STM reference executor (single-threaded, deterministic) | ✅ works | [`src/block_stm.zig`](src/block_stm.zig), [`src/evm_block.zig`](src/evm_block.zig) |
| Conflict-structure reports (synthetic blocks and real access traces) | ✅ works | [Performance](#performance) |
| JSON state-test replay | ✅ works | [`src/state_test.zig`](src/state_test.zig) |
| C ABI with Python and Rust bindings | ✅ works | [`docs/FFI.md`](docs/FFI.md), [`docs/BINDINGS.md`](docs/BINDINGS.md) |
| Wave schedulers and FFI batch executor | 🚧 in progress | [`src/parallel_optimized.zig`](src/parallel_optimized.zig), [`src/batch_executor.zig`](src/batch_executor.zig) |
| JavaScript bindings (`koffi`) | ✅ works | [`bindings/js`](bindings/js) |
| Official Ethereum execution-spec and state tests | 🚧 in progress | [Limitations](#limitations) |
| Cancun `SELFDESTRUCT` | ✅ works | [EIP-6780](https://eips.ethereum.org/EIPS/eip-6780) |
| Shanghai/Cancun opcodes (`PUSH0`, `MCOPY`, blob opcodes) | 📋 planned | [Roadmap](ROADMAP.md) |
| Multi-threaded Block-STM and a reproducible parallel benchmark | 📋 planned | [Roadmap](ROADMAP.md) |

`CREATE`, `CREATE2` and creation transactions charge 2 gas per started 32-byte
word of init code (up to 49,152 bytes) and 200 gas per deployed byte. Runtime
code may contain at most 24,576 bytes and cannot start with `0xEF`. New
contracts start with nonce 1. Existing code or a nonzero nonce at the target
address prevents creation.

Bytecode compiled by a recent `solc` uses `PUSH0` and currently fails with
`UnknownOpcode`.

## Quick start

Prerequisites: **Zig 0.15.2 exactly** (0.14 and earlier, and 0.16 and later, do
not build). For the bindings: Python 3.8+ (CI uses 3.12), Rust 1.70+, or
Node.js LTS.

```bash
git clone https://github.com/cryptuon/zig-evm.git
cd zig-evm

zig build test               # unit tests
zig build engine-test        # Block-STM engine tests
zig build recording-test     # access recording, EIP-2929, replay, state tests
zig build compliance         # 27 built-in vectors (not the official ethereum/tests suite)

zig build run -Doptimize=ReleaseFast   # CLI demo
zig build lib -Doptimize=ReleaseFast   # libzigevm.{a,so} + zigevm.h into zig-out/
```

Bindings (build the library first with `zig build lib`):

```bash
cd bindings/rust && cargo test --release   # links ../../zig-out/lib, or set ZIGEVM_LIB_DIR
pip install -e bindings/python             # ctypes wrapper
```

These are the commands CI runs ([`.github/workflows/ci.yml`](.github/workflows/ci.yml)).

## Project layout

```
zig-evm/
├── src/                 # interpreter (main.zig), opcodes/, bigint, precompiles,
│                        # Block-STM (block_stm, mvcc, evm_block), schedulers, ffi.zig
├── include/zigevm.h     # C header for the C ABI
├── bindings/            # python/ (ctypes), rust/ (safe API), js/ (koffi)
├── tests/               # unit tests, imported from test.zig
├── testdata/            # sample access trace and state test
├── test_engine.zig      # Block-STM engine tests (repo root so ../src imports work)
├── test_recording.zig   # access-recording and replay tests
├── compliance_main.zig  # built-in compliance vectors
├── docs/                # Markdown docs (architecture, FFI, bindings, parallel)
└── documentation/       # MkDocs site published at docs.cryptuon.com/zig-evm
```

## Contributing

Zig EVM is a good place to learn how an EVM and a parallel execution engine
work from the inside, and most tasks are small and self-contained (one opcode,
one test, one doc).

- Start with a [good first issue](https://github.com/cryptuon/zig-evm/issues?q=is%3Aissue+is%3Aopen+label%3A%22good+first+issue%22),
  or an [`agent-ready`](https://github.com/cryptuon/zig-evm/issues?q=is%3Aissue+is%3Aopen+label%3Aagent-ready)
  issue that names the files involved and lists "Done when" criteria.
- All open work is on the [roadmap board](https://github.com/orgs/cryptuon/projects/1);
  questions and ideas go to [Discussions](https://github.com/cryptuon/zig-evm/discussions).
- Read [`AGENTS.md`](AGENTS.md) (commands, layout, conventions) and
  [`CONTRIBUTING.md`](CONTRIBUTING.md) (PR flow) before opening a PR.
- Looking for collaborators or a place to show your work? See the
  [Cryptuon talent hub](https://github.com/cryptuon/talent).

Cryptuon Research is community-driven, with no company behind it; any mainnet
deployment or token happens only by community consensus (see the
[charter](https://github.com/cryptuon/.github/blob/main/CHARTER.md)).

## Contributors

Thanks to everyone who has contributed. Pick an issue labelled [`good first issue`](https://github.com/cryptuon/zig-evm/issues?q=is%3Aopen+label%3A%22good+first+issue%22)
or browse the [roadmap board](https://github.com/orgs/cryptuon/projects/1) to join them.

[![Contributors](https://contrib.rocks/image?repo=cryptuon/zig-evm)](https://github.com/cryptuon/zig-evm/graphs/contributors)

See the [org-wide contributors wall](https://github.com/cryptuon/.github/blob/main/CONTRIBUTORS.md).

## Reference

### Why parallel execution matters in 2026

Parallel EVM execution moved from research to production over the last year.
[Monad](https://monad.xyz/) (mainnet since November 2025) and
[MegaETH](https://thedefiant.io/newsletter/defi-daily/megaeth-launches-mainnet)
(mainnet since February 2026) ship it as whole new chains. On Ethereum itself,
[EIP-7928 Block-Level Access Lists](https://eips.ethereum.org/EIPS/eip-7928)
(in Last Call, part of the [Glamsterdam](https://ethereum.org/roadmap/glamsterdam/)
upgrade, no mainnet date yet) makes every block declare the accounts and slots
it touches, which is exactly the input a parallel scheduler needs.

Zig EVM explores the opposite approach: **the parallel execution core as a
small, embeddable library** rather than a new network. How much parallelism a
block offers depends on how much state its transactions share; the
`parallel-report` and `trace-report` tools measure that conflict structure
(the critical path of the dependency graph) for synthetic blocks and for real
block access traces. See [Limitations](#limitations) and
[`docs/PARALLEL.md`](docs/PARALLEL.md).

### How it compares

Qualitative positioning: Zig EVM is an *embeddable engine*, the others are
mostly *chains or full clients*. Cross-project performance numbers vary by
hardware and workload; treat this table as directional, not a benchmark.

| Project | What it is | Parallel execution | Embeddable as a library | Notes |
|---------|-----------|--------------------|--------------------------|-------|
| **Zig EVM** | Embeddable EVM engine (Zig), prototype | Block-STM engine (single-threaded reference) plus experimental wave schedulers; no wall-clock benchmark yet | Yes, C ABI + Python/Rust/JS bindings | Not a chain; you bring the network |
| **Monad** | Full L1 chain / client | Optimistic parallel execution | No — you run/join the chain | High-throughput chain, not a drop-in engine |
| **reth** (revm) | Full Ethereum execution client | Varies by version; see the reth docs | Partially — `revm` is embeddable in Rust | Mature, widely used; reth 2.0 shipped April 2026 |
| **geth** | Full Ethereum execution client | Sequential | No — client, not a library | The de-facto reference implementation |
| **Solana SVM** | Non-EVM runtime (Sealevel) | Parallel via declared access lists | Partially (via Agave/sig) | Not EVM-compatible; different programming model |

Zig EVM aims at the gap between these: an EVM you can link into your own
system and, once the multi-threaded scheduler lands, run in parallel.

### Parallel execution details

- **Block-STM engine** (`src/block_stm.zig`, `src/mvcc.zig`, `src/evm_block.zig`) - multi-version store, read/write-set validation and re-execution, run against real EVM bytecode. It is a single-threaded, deterministic reference: it proves the committed state matches sequential execution and measures the block's conflict structure, but does not yet run on multiple threads.
- **Wave schedulers** (`src/parallel.zig`, `src/parallel_optimized.zig`, `src/batch_executor.zig`) - dependency analysis plus thread pools. The two scheduler demos execute each transaction in a fresh, empty EVM, so they exercise scheduling, not real state; `batch_executor.zig` (used by the FFI) shares account state across waves.
- **Conflict-structure reports** - `zig build parallel-report` and `zig build trace-report -- <file>` compute the achievable speedup bound (transactions / critical path) at account, slot and dynamic read-after-write granularity.

> How much a block can be parallelised depends on its conflict rate.
> Independent transfers across many senders have short critical paths;
> blocks dominated by shared state (one AMM pair, long single-sender nonce
> chains) do not. See [Limitations](#limitations).

### Usage examples

#### Zig - direct usage

```zig
const std = @import("std");
const EVM = @import("main.zig").EVM;

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();

    var evm = try EVM.init(gpa.allocator());
    defer evm.deinit();

    // Execute: PUSH1 3, PUSH1 5, ADD, STOP
    evm.code = &[_]u8{ 0x60, 0x03, 0x60, 0x05, 0x01, 0x00 };
    evm.setGasLimit(100000);

    try evm.execute();

    const result = evm.stack.pop().?;
    std.debug.print("Result: {}\n", .{result.data[0]}); // 8
}
```

`execute()` reports `error.InvalidOpcode` for `0xfe`. In `executeTransaction()`
and nested calls, an exceptional halt consumes the frame’s entire gas allowance.
`REVERT` returns unused gas to the caller.

#### C - FFI usage

```c
#include "zigevm.h"

int main() {
    EVMHandle evm = evm_create();
    evm_set_gas_limit(evm, 100000);

    uint8_t code[] = {0x60, 0x03, 0x60, 0x05, 0x01, 0x00};
    EVMResult result = evm_execute(evm, code, sizeof(code), NULL, 0);

    printf("Success: %d, Gas used: %lu\n", result.success, result.gas_used);

    evm_destroy(evm);
    return 0;
}
```

#### Python

```python
from zigevm import EVM

evm = EVM()
evm.set_gas_limit(100000)

code = bytes([0x60, 0x03, 0x60, 0x05, 0x01, 0x00])
result = evm.execute(code)

print(f"Success: {result.success}, Gas used: {result.gas_used}")
evm.destroy()
```

#### JavaScript

```sh
zig build lib -Doptimize=ReleaseFast
cd bindings/js && npm install && npm test
```

```javascript
const { EVM } = require('zigevm');

const evm = new EVM();
evm.setGasLimit(100000n);

const code = Buffer.from([0x60, 0x03, 0x60, 0x05, 0x01, 0x00]);
const result = evm.execute(code);

console.log(`Success: ${result.success}, Gas used: ${result.gasUsed}`);
evm.destroy();
```

### Performance

There is no reproducible wall-clock benchmark of parallel against sequential
EVM execution in this repository yet, so we do not publish a speedup figure.
An earlier speedup figure in this README came from hard-coded estimates in the
demo programs, not from a measurement, and has been withdrawn. Adding a real
benchmark is tracked in the issue tracker.

What you can measure today:

- `zig build parallel-report` prints the speedup *bound* (transactions /
  critical path of the conflict graph) for a synthetic block at several
  contention levels.
- `zig build trace-report -- <trace.json>` does the same for a real block
  access trace (see `testdata/sample_trace.json`).
- `zig build bench-full -Doptimize=ReleaseFast` times individual opcodes and
  dependency analysis on your machine.

### Build targets

| Command | Description |
|---------|-------------|
| `zig build run` | Build and run CLI demo |
| `zig build test` | Run unit tests |
| `zig build engine-test` | Run Block-STM engine tests |
| `zig build recording-test` | Run access-recording and replay tests |
| `zig build compliance` | Run the built-in compliance vectors |
| `zig build parallel-report` | Conflict-structure report for a synthetic block |
| `zig build trace-report -- <file>` | Conflict-structure report for a block access trace |
| `zig build state-test -- <file>` | Replay a JSON state test and check the post-state |
| `zig build lib` | Build shared/static libraries |
| `zig build parallel-opt` | Run parallel execution demo |
| `zig build bench-full` | Run comprehensive benchmark suite |
| `zig build benchmark` | Dependency-analysis, memory-pool and thread-pool micro-benchmarks |
| `zig build bench` | Run simple benchmarks |

### Transaction gas

`EVM.executeTransaction` charges for calldata, contract creation and any
`Transaction.access_list` entries. JSON state tests accept an optional
`accessList` array of objects with an `address` and a `storageKeys` array.
The default `evm.transaction_fork` is `.cancun`. Set it to `.prague` for the
calldata gas floor or `.osaka` for both the floor and the 2²⁴ gas limit cap.
This setting controls transaction gas and prewarming only.

### Documentation

Architecture and API:
- [Architecture Overview](docs/ARCHITECTURE.md) - System design and components
- [FFI Reference](docs/FFI.md) - Complete C ABI documentation
- [Language Bindings](docs/BINDINGS.md) - Python, Rust, JavaScript guides
- [Parallel Execution](docs/PARALLEL.md) - Batch processing guide
- [Benchmarks](docs/BENCHMARK.md) - Benchmark programs and how to run them

Development:
- [Developer Guide](docs/DEVELOPER_GUIDE.md) - Setup and development workflows
- [EVM Fundamentals](docs/EVM_FUNDAMENTALS.md) - Educational EVM concepts
- [Opcodes](docs/OPCODES.md) - Implementation status
- [Contributing](docs/CONTRIBUTING.md) - Contribution guidelines

### Limitations

Zig EVM is an execution engine under active development. Being honest about
what it is and isn't:

- **No measured parallel speedup yet.** The Block-STM engine is a
  single-threaded reference and the wave-scheduler demos do not execute
  against shared state. Any speedup depends on the block's conflict
  structure; use `parallel-report` / `trace-report` to see the bound for your
  workload.
- **Fork coverage.** Cancun's `TLOAD` and `TSTORE` provide per-contract storage
  that resets each transaction. `PUSH0`, `MCOPY` and blob opcodes are not
  implemented. `SELFDESTRUCT` follows Cancun rules. It transfers the balance
  and halts the frame. At transaction end, `executeTransaction` deletes only
  contracts created and self-destructed in that same transaction.
- **Batch-level constraints.** Cross-transaction `CALL`s within the same batch,
  `CREATE`/`CREATE2` address dependencies, and block-level operations have
  restrictions — see the [Limitations section of `docs/PARALLEL.md`](docs/PARALLEL.md#limitations).
- **Conformance is in progress.** The official Ethereum execution-spec and
  state tests are not run yet; `zig build compliance` runs 27 hand-written
  vectors. Differential fuzzing against a reference EVM and an independent
  security audit are tracked roadmap items, not yet complete.
- **Not a chain.** There's no consensus, networking, or mempool here by design.
  You embed the engine and bring your own network.

For where this is going and what "production" means for an embeddable engine,
see the [Roadmap](ROADMAP.md) — including the **Cheapest path to production**
section.

### Acknowledgments

- [Ethereum Yellow Paper](https://ethereum.github.io/yellowpaper/paper.pdf)
- [EVM Opcodes Reference](https://www.evm.codes/)
- [Zig Programming Language](https://ziglang.org/)

## License

MIT License - see [LICENSE](LICENSE) for details.

---

## Part of Cryptuon Research

`zig-evm` is one of [20 open-source blockchain-infrastructure projects](https://www.cryptuon.com/projects) from **[Cryptuon Research](https://www.cryptuon.com)** — blockchain theory, shipped as protocols.

**Related projects:** [SolScript](https://solscript.cryptuon.com/) · [Tesseract](https://tesseract.cryptuon.com/) · [EVMORE](https://evmore.cryptuon.com/)

Docs: [docs.cryptuon.com/zig-evm](https://docs.cryptuon.com/zig-evm/) · Contact: [contact@cryptuon.com](mailto:contact@cryptuon.com) · License: MIT
