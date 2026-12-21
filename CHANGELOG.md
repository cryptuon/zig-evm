# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

No version has been tagged yet. This section describes the project as it stands.

### Added

- Embeddable EVM interpreter in Zig with gas metering, memory, storage and the
  precompiles, including BN254 add/mul/pairing and BLAKE2f.
- Experimental Block-STM style parallel transaction execution with access
  recording and replay.
- C ABI (`include/zigevm.h`) with Python, Rust and JavaScript bindings.
- 27 built-in compliance vectors (`zig build compliance`), benchmarks and a
  parallel execution demo.

### Changed

- Targets Zig 0.15.2; CI builds and tests on Linux, macOS and Windows and
  cross-compiles the library.
- README no longer claims an unmeasured parallel speedup.

### Fixed

- `PUSH6`–`PUSH32` stored 64-bit limbs in reverse order.
- Operand order and 256-bit semantics of arithmetic opcodes.
- Data races, early dependency release and a hang in the parallel schedulers.

### Security

- Undefined opcode bytes no longer trigger illegal behaviour.

[Unreleased]: https://github.com/cryptuon/zig-evm/commits/main
