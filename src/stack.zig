const std = @import("std");

pub const BigInt = @import("bigint.zig").BigInt;

/// Maximum EVM stack depth.
pub const MAX_DEPTH = 1024;

// EVM Stack implementation
pub const Stack = struct {
    items: std.ArrayListUnmanaged(BigInt),

    pub fn init(allocator: std.mem.Allocator) Stack {
        _ = allocator; // Suppress unused parameter warning
        return Stack{
            .items = .{},
        };
    }

    pub fn deinit(self: *Stack, allocator: std.mem.Allocator) void {
        self.items.deinit(allocator);
    }

    pub fn push(self: *Stack, allocator: std.mem.Allocator, value: BigInt) !void {
        // Check stack limit (1024 items)
        if (self.items.items.len >= 1024) {
            return error.StackOverflow;
        }
        // Reserve the full EVM stack (1024 words, 32 KiB) up front so the
        // buffer never moves. DUPn/SWAPn pass a value read from the stack
        // itself, and Zig may pass that argument by reference; a growing
        // append would free the memory it points to before copying it
        // (this crashed DUP4 on Windows). With an empty stack `value` cannot
        // alias the buffer, so reserving on the first push is safe.
        if (self.items.capacity < MAX_DEPTH) {
            try self.items.ensureTotalCapacityPrecise(allocator, MAX_DEPTH);
        }
        self.items.appendAssumeCapacity(value);
    }

    pub fn pop(self: *Stack) ?BigInt {
        if (self.items.items.len == 0) {
            return null;
        }
        return self.items.pop();
    }

    // Add more stack operations as needed
};
