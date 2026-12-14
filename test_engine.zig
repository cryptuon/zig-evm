// Test entrypoint for the serializable parallel-execution engine.
//
// Kept as a separate, fast target for the Block-STM engine. Run with:
//
//     zig build engine-test
//
comptime {
    _ = @import("src/state_key.zig");
    _ = @import("src/mvcc.zig");
    _ = @import("src/access_set.zig");
    _ = @import("src/block_stm.zig");
    _ = @import("src/trace_loader.zig");
    _ = @import("src/precompiles.zig");
    _ = @import("tests/test_block_stm_random.zig");
}
