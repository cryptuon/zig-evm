// File: tests/test_push_ops.zig

const std = @import("std");
const testing = std.testing;
const EVM = @import("../src/main.zig").EVM;
const BigInt = @import("../src/main.zig").BigInt;

test "PUSH5: push 5 bytes" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // PUSH5 with bytes 0x01 0x02 0x03 0x04 0x05
    evm.code = &[_]u8{ 0x64, 0x01, 0x02, 0x03, 0x04, 0x05 };
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    // Should be 0x0102030405
    const expected: u64 = 0x0102030405;
    try testing.expect(result.data[0] == expected);
    try testing.expect(result.data[1] == 0);
    try testing.expect(result.data[2] == 0);
    try testing.expect(result.data[3] == 0);
}

test "PUSH8: push 8 bytes (full word)" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // PUSH8 with bytes 0x01 0x02 0x03 0x04 0x05 0x06 0x07 0x08
    evm.code = &[_]u8{ 0x67, 0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08 };
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    // 8 bytes fit in the least significant limb (data[0]).
    const expected: u64 = 0x0102030405060708;
    try testing.expect(result.data[0] == expected);
    try testing.expect(result.data[1] == 0);
    try testing.expect(result.data[2] == 0);
    try testing.expect(result.data[3] == 0);
}

test "PUSH16: push 16 bytes (two words)" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // PUSH16 with 16 bytes: 0x01..0x10
    evm.code = &[_]u8{
        0x6f, // PUSH16
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
        0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f, 0x10
    };
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    // Value 0x0102...10; limbs are little-endian (data[0] least significant).
    try testing.expect(result.data[0] == 0x090a0b0c0d0e0f10);
    try testing.expect(result.data[1] == 0x0102030405060708);
    try testing.expect(result.data[2] == 0);
    try testing.expect(result.data[3] == 0);
}

test "PUSH32: push maximum 32 bytes" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // PUSH32 with 32 bytes: 0x01..0x20
    var bytecode = [_]u8{
        0x7f, // PUSH32
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
        0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f, 0x10,
        0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18,
        0x19, 0x1a, 0x1b, 0x1c, 0x1d, 0x1e, 0x1f, 0x20
    };
    evm.code = &bytecode;
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    // All four limbs filled; the first pushed byte is the most significant.
    try testing.expect(result.data[0] == 0x191a1b1c1d1e1f20);
    try testing.expect(result.data[1] == 0x1112131415161718);
    try testing.expect(result.data[2] == 0x090a0b0c0d0e0f10);
    try testing.expect(result.data[3] == 0x0102030405060708);
}

test "PUSH20: ethereum address size" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // PUSH20 with 20 bytes (typical Ethereum address size)
    var bytecode = [_]u8{
        0x73, // PUSH20
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08,
        0x09, 0x0a, 0x0b, 0x0c, 0x0d, 0x0e, 0x0f, 0x10,
        0x11, 0x12, 0x13, 0x14
    };
    evm.code = &bytecode;
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    // 20 bytes 0x01..0x14 occupy the low 160 bits.
    try testing.expect(result.data[0] == 0x0D0E0F1011121314);
    try testing.expect(result.data[1] == 0x05060708090A0B0C);
    try testing.expect(result.data[2] == 0x01020304);
    try testing.expect(result.data[3] == 0);
}

test "PUSH opcodes boundary test" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test PUSH9 (crosses 8-byte boundary)
    evm.code = &[_]u8{
        0x68, // PUSH9
        0x01, 0x02, 0x03, 0x04, 0x05, 0x06, 0x07, 0x08, 0x09
    };
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    // 9 bytes 0x01..0x09: the top byte spills into data[1].
    try testing.expect(result.data[0] == 0x0203040506070809);
    try testing.expect(result.data[1] == 0x01);
    try testing.expect(result.data[2] == 0);
    try testing.expect(result.data[3] == 0);
}
test "PUSH1..PUSH32 match BigInt.fromBytes of the left-padded immediate" {
    inline for (1..33) |n| {
        var evm = try EVM.init(testing.allocator);
        defer evm.deinit();

        var code: [33]u8 = undefined;
        code[0] = 0x5f + n; // PUSHn
        var padded = [_]u8{0} ** 32;
        for (0..n) |i| {
            const b: u8 = @intCast(0x80 + i); // high bit set catches sign/limb mix-ups
            code[1 + i] = b;
            padded[32 - n + i] = b;
        }
        evm.code = code[0 .. 1 + n];
        evm.pc = 0;
        try evm.execute();

        const result = evm.stack.pop().?;
        try testing.expectEqual(BigInt.fromBytes(padded).data, result.data);
    }
}
