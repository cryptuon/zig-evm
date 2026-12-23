# Benchmarks

## Status (December 2026)

Zig EVM does **not** publish a parallel speedup figure yet.

Earlier versions of this page, the README and the docs site showed tables of
opcode throughput, transaction throughput, thread scaling and a "5-6x"
parallel speedup. Those numbers were not produced by the benchmark programs in
this repository: the batch-speedup table and the per-thread speedups are
hard-coded `print` statements in `src/benchmark_demo.zig`,
`src/simple_benchmark.zig` and `src/benchmark.zig` (now removed), and the
test environment ("AMD Ryzen 9 / Intel Core i9") was not a specific machine.
They have been withdrawn.

What is true today:

- The Block-STM engine (`src/block_stm.zig`) is a single-threaded,
  deterministic reference. It proves the committed state equals sequential
  execution and records read/write sets, but it does not run on multiple
  threads, so it cannot show a wall-clock speedup.
- The wave-scheduler demos (`zig build parallel`, `zig build parallel-opt`)
  run each transaction in a fresh, empty EVM. Every demo transfer fails for
  lack of balance, so their timings measure scheduling and thread-pool
  overhead, not execution.

A real benchmark (multi-threaded executor, shared pre-state, sequential
baseline on the same machine, conflict-rate sweep, published hardware and
commit) is tracked in the issue tracker and on the roadmap board.

## What you can run

```bash
# Speedup bound (transactions / critical path) for a synthetic block at
# several contention levels, at account, slot and dynamic-RAW granularity
zig build parallel-report -Doptimize=ReleaseFast

# The same bound for a real block access trace
zig build trace-report -Doptimize=ReleaseFast -- testdata/sample_trace.json

# Per-opcode and dependency-analysis timings on your machine
zig build bench-full -Doptimize=ReleaseFast

# Dependency analysis, memory pool and thread pool micro-benchmarks
zig build benchmark -Doptimize=ReleaseFast
```

`parallel-report` and `trace-report` are the most meaningful numbers in the
repository: they describe the workload, not the machine. For example, a
synthetic 64-transaction block touching one hot account has a critical path of
64 at account granularity (no parallelism) but 1 at slot granularity when the
transactions write distinct slots.

When reading `bench-full` output, note that "Simple transfer" executes a
single `STOP` and is credited 21,000 gas, so its MGas/s figure is not a
transfer throughput.

## Profiling

### CPU Profiling

```bash
# Build with debug info
zig build bench-full -Doptimize=ReleaseFast

# Profile with perf (Linux)
perf record ./zig-out/bin/full-benchmark
perf report
```

### Memory Profiling

```bash
# Use valgrind
valgrind --tool=massif ./zig-out/bin/full-benchmark
ms_print massif.out.*
```

### Flame Graphs

```bash
# Generate flame graph
perf record -g ./zig-out/bin/full-benchmark
perf script | stackcollapse-perf.pl | flamegraph.pl > flame.svg
```

## Reporting numbers

If you publish a number measured with this code, include the commit, the
exact command, `-Doptimize` mode, CPU model and core count, OS, and Zig
version, and say whether the transactions shared state.

## Ipsilon state-test benchmarks

Use Zig 0.15.2 from the repository root. The fetch script downloads
[ipsilon/evm-benchmarks](https://github.com/ipsilon/evm-benchmarks/tree/d8b88f4046a87d6b902378cef752591f95427b43)
at evmone's pinned revision into a Git-ignored directory. After that the
run works offline. No cross-EVM comparison is claimed.

```sh
./scripts/fetch-evm-benchmarks.sh
zig build state-test -Doptimize=ReleaseFast -- --bench 10 benchmarks/evm-benchmarks/benchmarks
```

The second command walks both `main/` and `micro/`. Append `/main`, `/micro`
or a relative JSON filename to select a subset. Each `London[i]` identifies
an entry in `post.London` and selects its data, gas and value by index.

The runner checks execution and the expected state root once, then reports
the median wall time in nanoseconds for N fresh transaction executions.
File I/O, JSON parsing, pre-state setup and root checks are outside the timed
region. An executed unknown opcode prints `unsupported` with its byte and skips
timing. A `mismatch` still gets a timing for diagnosis. Mismatches and harness
errors produce a nonzero exit after the directory run.

The root check covers this suite's two accounts with distinct first trie
nibbles, at most one nonzero storage slot per account and gas price equal
to base fee. It charges calldata
and burns the sender's gas fee using the interpreter's gas accounting.
Gas inaccuracies can therefore cause a mismatch even when execution succeeds.
