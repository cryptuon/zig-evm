# Zig EVM

An embeddable Ethereum Virtual Machine written in Zig, with experimental
parallel transaction execution and a C ABI so Python, Rust and C can embed the
interpreter directly. It is an execution engine, not a chain: the goal is a
library you can link into an L2 sequencer, rollup prover, simulator or indexer.

**Status: research prototype.** The interpreter passes its own unit tests and a
small set of built-in vectors, but it does not yet run the official Ethereum
test suites, lacks Shanghai/Cancun opcodes such as `PUSH0`, `TLOAD`/`TSTORE`
and `MCOPY`, and has not been audited. There is no wall-clock benchmark of
parallel against sequential execution yet, so this README makes no speedup
claim; see [Performance](#performance).

**Token:** none. This project has no token, and none is planned.

[![CI](https://github.com/cryptuon/zig-evm/actions/workflows/ci.yml/badge.svg)](https://github.com/cryptuon/zig-evm/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](https://opensource.org/licenses/MIT)

**[🌐 Site](https://zig-evm.cryptuon.com/) · [📚 Docs](https://docs.cryptuon.com/zig-evm/) · [🗺️ Roadmap](ROADMAP.md) · [🔬 Cryptuon Research](https://github.com/cryptuon)**

## Why this matters in 2026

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
| **Zig EVM** | Embeddable EVM engine (Zig), prototype | Block-STM engine (single-threaded reference) plus experimental wave schedulers; no wall-clock benchmark yet | Yes, C ABI + Python/Rust bindings (JS experimental) | Not a chain; you bring the network |
| **Monad** | Full L1 chain / client | Optimistic parallel execution | No — you run/join the chain | High-throughput chain, not a drop-in engine |
| **reth** (revm) | Full Ethereum execution client | Varies by version; see the reth docs | Partially — `revm` is embeddable in Rust | Mature, widely used; reth 2.0 shipped April 2026 |
| **geth** | Full Ethereum execution client | Sequential | No — client, not a library | The de-facto reference implementation |
| **Solana SVM** | Non-EVM runtime (Sealevel) | Parallel via declared access lists | Partially (via Agave/sig) | Not EVM-compatible; different programming model |

Zig EVM aims at the gap between these: an EVM you can link into your own
system and, once the multi-threaded scheduler lands, run in parallel.

## Features

### EVM interpreter (in progress)
- **About 140 opcodes implemented**, including:
  - Arithmetic, comparison, bitwise, and shift operations
  - Stack operations (PUSH1-32, DUP1-16, SWAP1-16)
  - Memory and storage operations (MLOAD, MSTORE, SLOAD, SSTORE)
  - Control flow (JUMP, JUMPI, CALL, CREATE, RETURN, REVERT)
  - Logging (LOG0-LOG4)
  - Cryptographic operations (SHA3/Keccak-256)
- **256-bit arithmetic** - Full BigInt support with modular operations
- **Gas metering** - static costs, EIP-2929 warm/cold access, EIP-3529 refunds
- **Call stack** - Nested execution with CALL, DELEGATECALL, STATICCALL
- **Not yet implemented:** `PUSH0` (Shanghai), `TLOAD`/`TSTORE`/`MCOPY`/`BLOBHASH`/`BLOBBASEFEE` (Cancun), `SELFDESTRUCT`. Bytecode compiled by a recent `solc` uses `PUSH0` and fails with `UnknownOpcode`.

### Parallel execution (experimental)
- **Block-STM engine** (`src/block_stm.zig`, `src/mvcc.zig`, `src/evm_block.zig`) - multi-version store, read/write-set validation and re-execution, run against real EVM bytecode. It is a single-threaded, deterministic reference: it proves the committed state matches sequential execution and measures the block's conflict structure, but does not yet run on multiple threads.
- **Wave schedulers** (`src/parallel.zig`, `src/parallel_optimized.zig`, `src/batch_executor.zig`) - dependency analysis plus thread pools. The two scheduler demos execute each transaction in a fresh, empty EVM, so they exercise scheduling, not real state; `batch_executor.zig` (used by the FFI) shares account state across waves.
- **Conflict-structure reports** - `zig build parallel-report` and `zig build trace-report -- <file>` compute the achievable speedup bound (transactions / critical path) at account, slot and dynamic read-after-write granularity.

> How much a block can be parallelised depends on its conflict rate.
> Independent transfers across many senders have short critical paths;
> blocks dominated by shared state (one AMM pair, long single-sender nonce
> chains) do not. See [Limitations](#limitations).

### Embeddable via FFI
- **C ABI** - Use from any language with FFI support
- **Python bindings** - ctypes wrapper
- **Rust bindings** - Safe Rust API (links the static library; see `bindings/rust/build.rs`)
- **JavaScript bindings** - experimental `ffi-napi` wrapper, untested in CI

## Quick Start

```bash
# Build and run
zig build run

# Run tests (CI also runs engine-test and recording-test)
zig build test

# Run the 27 built-in compliance vectors (not the official ethereum/tests suite)
zig build compliance

# Build shared library for FFI
zig build lib

# Run parallel execution demo
zig build parallel-opt
```

## Usage Examples

### Zig - Direct Usage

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

### C - FFI Usage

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

### Python

```python
from zigevm import EVM

evm = EVM()
evm.set_gas_limit(100000)

code = bytes([0x60, 0x03, 0x60, 0x05, 0x01, 0x00])
result = evm.execute(code)

print(f"Success: {result.success}, Gas used: {result.gas_used}")
evm.destroy()
```

### JavaScript

```javascript
const { EVM } = require('zigevm');

const evm = new EVM();
evm.setGasLimit(100000n);

const code = Buffer.from([0x60, 0x03, 0x60, 0x05, 0x01, 0x00]);
const result = evm.execute(code);

console.log(`Success: ${result.success}, Gas used: ${result.gasUsed}`);
evm.destroy();
```

## Performance

There is no reproducible wall-clock benchmark of parallel against sequential
EVM execution in this repository yet, so we do not publish a speedup figure.
Earlier versions of this README quoted "5-6x"; that number came from
hard-coded estimates in the demo programs, not from a measurement, and has
been withdrawn. Adding a real benchmark is tracked in the issue tracker.

What you can measure today:

- `zig build parallel-report` prints the speedup *bound* (transactions /
  critical path of the conflict graph) for a synthetic block at several
  contention levels.
- `zig build trace-report -- <trace.json>` does the same for a real block
  access trace (see `testdata/sample_trace.json`).
- `zig build bench-full -Doptimize=ReleaseFast` times individual opcodes and
  dependency analysis on your machine.

## Project Structure

```
zig-evm/
├── src/
│   ├── main.zig              # Core EVM implementation
│   ├── bigint.zig            # 256-bit arithmetic
│   ├── stack.zig             # EVM stack
│   ├── memory.zig            # EVM memory
│   ├── call_frame.zig        # Call stack for nested calls
│   ├── ffi.zig               # C ABI exports
│   ├── batch_executor.zig    # Parallel batch execution
│   ├── parallel_optimized.zig # Optimized parallel scheduler
│   ├── block_stm.zig         # Block-STM reference executor
│   ├── mvcc.zig              # Multi-version store
│   └── opcodes/              # one file per opcode
├── include/
│   └── zigevm.h              # C header file
├── bindings/
│   ├── python/               # Python ctypes bindings
│   ├── rust/                 # Rust FFI bindings
│   └── js/                   # Node.js ffi-napi bindings (experimental)
├── tests/
│   ├── test_*.zig            # Unit tests
│   ├── eth_compliance.zig    # Ethereum test infrastructure
│   └── run_compliance.zig    # Compliance test runner
└── docs/                     # Documentation
```

## Build Targets

| Command | Description |
|---------|-------------|
| `zig build run` | Build and run CLI demo |
| `zig build test` | Run unit tests |
| `zig build engine-test` | Run Block-STM engine tests |
| `zig build recording-test` | Run access-recording and replay tests |
| `zig build compliance` | Run the built-in compliance vectors |
| `zig build parallel-report` | Conflict-structure report for a synthetic block |
| `zig build lib` | Build shared/static libraries |
| `zig build parallel-opt` | Run parallel execution demo |
| `zig build bench-full` | Run comprehensive benchmark suite |
| `zig build benchmark` | Dependency-analysis, memory-pool and thread-pool micro-benchmarks |
| `zig build bench` | Run simple benchmarks |

## Documentation

### Architecture & API
- [Architecture Overview](docs/ARCHITECTURE.md) - System design and components
- [FFI Reference](docs/FFI.md) - Complete C ABI documentation
- [Language Bindings](docs/BINDINGS.md) - Python, Rust, JavaScript guides
- [Parallel Execution](docs/PARALLEL.md) - Batch processing guide
- [Benchmarks](docs/BENCHMARK.md) - Performance numbers and optimization

### Development
- [Developer Guide](docs/DEVELOPER_GUIDE.md) - Setup and development workflows
- [EVM Fundamentals](docs/EVM_FUNDAMENTALS.md) - Educational EVM concepts
- [Opcodes](docs/OPCODES.md) - Implementation status
- [Contributing](docs/CONTRIBUTING.md) - Contribution guidelines

## Requirements

- Zig 0.15.2 (0.16 and later are not supported yet)
- For bindings:
  - Python 3.8+ (Python bindings)
  - Rust 1.70+ (Rust bindings)
  - Node.js with a working `ffi-napi` build (JavaScript bindings, experimental)

## Limitations

Zig EVM is an execution engine under active development. Being honest about
what it is and isn't:

- **No measured parallel speedup yet.** The Block-STM engine is a
  single-threaded reference and the wave-scheduler demos do not execute
  against shared state. Any speedup depends on the block's conflict
  structure; use `parallel-report` / `trace-report` to see the bound for your
  workload.
- **Fork coverage.** Shanghai and Cancun opcodes (`PUSH0`, `TLOAD`/`TSTORE`,
  `MCOPY`, blob opcodes) and `SELFDESTRUCT` are not implemented.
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

## Contributors

Thanks to everyone who has contributed. Pick an issue labelled [`good first issue`](https://github.com/cryptuon/zig-evm/issues?q=is%3Aopen+label%3A%22good+first+issue%22)
or browse the [roadmap board](https://github.com/orgs/cryptuon/projects/1) to join them.

[![Contributors](https://contrib.rocks/image?repo=cryptuon/zig-evm)](https://github.com/cryptuon/zig-evm/graphs/contributors)

See the [org-wide contributors wall](https://github.com/cryptuon/.github/blob/main/CONTRIBUTORS.md).

## License

MIT License - see [LICENSE](LICENSE) for details.

## Acknowledgments

- [Ethereum Yellow Paper](https://ethereum.github.io/yellowpaper/paper.pdf)
- [EVM Opcodes Reference](https://www.evm.codes/)
- [Zig Programming Language](https://ziglang.org/)

---

## Part of Cryptuon Research

`zig-evm` is one of [20 open-source blockchain-infrastructure projects](https://www.cryptuon.com/projects) from **[Cryptuon Research](https://www.cryptuon.com)** — blockchain theory, shipped as protocols.

**Related projects:** [SolScript](https://solscript.cryptuon.com/) · [Tesseract](https://tesseract.cryptuon.com/) · [EVMORE](https://evmore.cryptuon.com/)

Docs: [docs.cryptuon.com/zig-evm](https://docs.cryptuon.com/zig-evm/) · Contact: [contact@cryptuon.com](mailto:contact@cryptuon.com)
