// Root for the `compliance` build target. Kept at the repository root (like
// test_engine.zig and test_recording.zig) so that the runner's
// `@import("../src/main.zig")` resolves inside the module root.
// Run with: zig build compliance [-- file.json]
pub const main = @import("tests/run_compliance.zig").main;
