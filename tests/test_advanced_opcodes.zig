const std = @import("std");
const expect = std.testing.expect;
const EVM = @import("../src/main.zig").EVM;
const BigInt = @import("../src/bigint.zig").BigInt;
const crypto = @import("../src/crypto.zig");

test "PUSH3 opcode" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var evm = try EVM.init(allocator);
    defer evm.deinit();

    // Execute PUSH3 with value 0x123456
    const bytecode = &[_]u8{ 0x62, 0x12, 0x34, 0x56 }; // PUSH3 0x123456
    evm.code = bytecode;
    evm.pc = 0;

    try evm.execute();

    // Check result
    if (evm.stack.pop()) |result| {
        try expect(result.data[0] == 0x123456);
    } else {
        try expect(false);
    }
}

test "SDIV signed division" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var evm = try EVM.init(allocator);
    defer evm.deinit();

    // Test positive division: 20 / 4 = 5
    try evm.stack.push(allocator, BigInt.init(4));
    try evm.stack.push(allocator, BigInt.init(20));

    const bytecode = &[_]u8{0x05}; // SDIV
    evm.code = bytecode;
    evm.pc = 0;

    try evm.execute();

    if (evm.stack.pop()) |result| {
        try expect(result.data[0] == 5);
    } else {
        try expect(false);
    }
}

test "SDIV signed division by zero" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var evm = try EVM.init(allocator);
    defer evm.deinit();

    // Test division by zero: 10 / 0 = 0 (EVM rule)
    try evm.stack.push(allocator, BigInt.init(0));
    try evm.stack.push(allocator, BigInt.init(10));

    const bytecode = &[_]u8{0x05}; // SDIV
    evm.code = bytecode;
    evm.pc = 0;

    try evm.execute();

    if (evm.stack.pop()) |result| {
        try expect(result.data[0] == 0);
    } else {
        try expect(false);
    }
}

test "SLT signed less than" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var evm = try EVM.init(allocator);
    defer evm.deinit();

    // Test positive comparison: 5 < 10 = true
    try evm.stack.push(allocator, BigInt.init(10));
    try evm.stack.push(allocator, BigInt.init(5));

    const bytecode = &[_]u8{0x12}; // SLT
    evm.code = bytecode;
    evm.pc = 0;

    try evm.execute();

    if (evm.stack.pop()) |result| {
        try expect(result.data[0] == 1); // true
    } else {
        try expect(false);
    }
}

test "DUP3 opcode" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var evm = try EVM.init(allocator);
    defer evm.deinit();

    // Push three values: 10, 20, 30 (stack: [10, 20, 30])
    try evm.stack.push(allocator, BigInt.init(10));
    try evm.stack.push(allocator, BigInt.init(20));
    try evm.stack.push(allocator, BigInt.init(30));

    // Execute DUP3 - should duplicate the third item (10)
    const bytecode = &[_]u8{0x82}; // DUP3
    evm.code = bytecode;
    evm.pc = 0;

    try evm.execute();

    // Should have [10, 20, 30, 10] on stack
    try expect(evm.stack.items.items.len == 4);

    if (evm.stack.pop()) |val1| {
        if (evm.stack.pop()) |val2| {
            if (evm.stack.pop()) |val3| {
                if (evm.stack.pop()) |val4| {
                    try expect(val1.data[0] == 10); // Duplicated value
                    try expect(val2.data[0] == 30); // Original top
                    try expect(val3.data[0] == 20); // Original middle
                    try expect(val4.data[0] == 10); // Original third
                } else try expect(false);
            } else try expect(false);
        } else try expect(false);
    } else try expect(false);
}

test "SWAP3 opcode" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var evm = try EVM.init(allocator);
    defer evm.deinit();

    // Push four values: 10, 20, 30, 40 (stack: [10, 20, 30, 40])
    try evm.stack.push(allocator, BigInt.init(10));
    try evm.stack.push(allocator, BigInt.init(20));
    try evm.stack.push(allocator, BigInt.init(30));
    try evm.stack.push(allocator, BigInt.init(40));

    // Execute SWAP3 - should swap top (40) with fourth (10)
    const bytecode = &[_]u8{0x92}; // SWAP3
    evm.code = bytecode;
    evm.pc = 0;

    try evm.execute();

    // Should have [40, 20, 30, 10] on stack
    if (evm.stack.pop()) |val1| {
        if (evm.stack.pop()) |val2| {
            if (evm.stack.pop()) |val3| {
                if (evm.stack.pop()) |val4| {
                    try expect(val1.data[0] == 10); // Was fourth, now top
                    try expect(val2.data[0] == 30); // Unchanged
                    try expect(val3.data[0] == 20); // Unchanged
                    try expect(val4.data[0] == 40); // Was top, now fourth
                } else try expect(false);
            } else try expect(false);
        } else try expect(false);
    } else try expect(false);
}

test "Advanced stack operations combination" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var evm = try EVM.init(allocator);
    defer evm.deinit();

    // Complex operation: PUSH3, DUP3, SWAP3, arithmetic
    const bytecode = &[_]u8{
        0x62, 0x01, 0x00, 0x00, // PUSH3 0x010000 (65536)
        0x60, 0x02, // PUSH1 2
        0x60, 0x03, // PUSH1 3
        0x82, // DUP3     stack: [65536, 2, 3, 65536]
        0x92, // SWAP3    stack: [65536, 2, 3, 65536] -> [65536, 2, 3, 65536] (swap top with 4th)
        0x01, // ADD      stack: [65536, 2, (3 + 65536)]
        0x02, // MUL      stack: [65536, (2 * 65539)]
        0x00, // STOP
    };
    evm.code = bytecode;
    evm.pc = 0;

    try evm.execute();

    // Check final results
    if (evm.stack.pop()) |result1| {
        if (evm.stack.pop()) |result2| {
            // result1 should be 2 * (3 + 65536) = 2 * 65539 = 131078
            try expect(result1.data[0] == 131078);
            // result2 should be original 65536
            try expect(result2.data[0] == 65536);
        } else try expect(false);
    } else try expect(false);
}

test "DUP3 underflow error" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var evm = try EVM.init(allocator);
    defer evm.deinit();

    // Push only two values, try DUP3 (needs 3)
    try evm.stack.push(allocator, BigInt.init(10));
    try evm.stack.push(allocator, BigInt.init(20));

    const bytecode = &[_]u8{0x82}; // DUP3
    evm.code = bytecode;
    evm.pc = 0;

    const result = evm.execute();
    try expect(result == error.StackUnderflow);
}

test "SWAP3 underflow error" {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var evm = try EVM.init(allocator);
    defer evm.deinit();

    // Push only three values, try SWAP3 (needs 4)
    try evm.stack.push(allocator, BigInt.init(10));
    try evm.stack.push(allocator, BigInt.init(20));
    try evm.stack.push(allocator, BigInt.init(30));

    const bytecode = &[_]u8{0x92}; // SWAP3
    evm.code = bytecode;
    evm.pc = 0;

    const result = evm.execute();
    try expect(result == error.StackUnderflow);
}

fn deploy(evm: *EVM, init: []const u8, deterministic: bool) !BigInt {
    try evm.memory.store(evm.allocator, 0, init);
    if (deterministic) try evm.stack.push(evm.allocator, BigInt.zero());
    try evm.stack.push(evm.allocator, BigInt.init(init.len));
    try evm.stack.push(evm.allocator, BigInt.zero());
    try evm.stack.push(evm.allocator, BigInt.zero());
    evm.code = if (deterministic) &.{0xf5} else &.{0xf0};
    evm.pc = 0;
    try evm.execute();
    return evm.stack.pop().?;
}

fn expectRejected(init: []const u8, gas: u64) !void {
    var evm = try EVM.init(std.testing.allocator);
    defer evm.deinit();
    evm.setGasLimit(gas);
    const address = crypto.createAddress(evm.current_address, 0);
    try expect((try deploy(evm, init, false)).isZero());
    if (evm.accounts.get(address)) |acct| {
        try expect(acct.code.len == 0 and acct.nonce == 0);
    }
}

test "CREATE rejects 24577 bytes of runtime code" {
    try expectRejected(&.{ 0x61, 0x60, 1, 0x60, 0, 0xf3 }, 10_000_000);
}

test "CREATE rejects runtime code starting with EF" {
    try expectRejected(&.{ 0x60, 0xef, 0x60, 0, 0x53, 0x60, 1, 0x60, 0, 0xf3 }, 100_000);
}

test "CREATE cannot spend reserved caller gas on code deposit" {
    try expectRejected(&.{ 0x60, 1, 0x60, 0, 0xf3 }, 32_213);
}

test "CREATE charges 200 gas per deployed byte" {
    var evm = try EVM.init(std.testing.allocator);
    defer evm.deinit();
    evm.setGasLimit(100_000);
    const address = crypto.createAddress(evm.current_address, 0);
    try expect(!(try deploy(evm, &.{ 0x60, 3, 0x60, 0, 0xf3 }, false)).isZero());
    try expect(evm.accounts.get(address).?.code.len == 3);
    try std.testing.expectEqual(32_000 + EVM.getGasCost(.CREATE) + 2 + 9 + 600, evm.gas_used);
}

test "CREATE2 with empty runtime sets nonce and rejects repeated salt and init code" {
    var evm = try EVM.init(std.testing.allocator);
    defer evm.deinit();
    evm.setGasLimit(200_000);
    const address = crypto.create2Address(evm.current_address, @splat(0), &.{0});
    try expect(!(try deploy(evm, &.{0}, true)).isZero());
    try expect(evm.accounts.get(address).?.nonce == 1);
    try expect((try deploy(evm, &.{0}, true)).isZero());
}

test "CREATE and CREATE2 charge rounded init words and reject oversized init code" {
    const init = [_]u8{0} ** 49_153;
    for ([_]bool{ false, true }) |deterministic| {
        var evm = try EVM.init(std.testing.allocator);
        defer evm.deinit();
        evm.setGasLimit(200_000);
        try expect(!(try deploy(evm, init[0..33], deterministic)).isZero());
        const word_cost: u64 = if (deterministic) 8 else 2;
        try std.testing.expectEqual(32_000 + EVM.getGasCost(.CREATE) + 2 * word_cost, evm.gas_used);
        try std.testing.expectError(error.OutOfGas, deploy(evm, &init, deterministic));
    }
}

test "creation transaction rolls back endowment and storage on failed deposit" {
    var evm = try EVM.init(std.testing.allocator);
    defer evm.deinit();
    const sender: [20]u8 = @splat(1);
    try evm.storeBalance(sender, BigInt.init(10));
    const address = crypto.createAddress(sender, 0);
    // SSTORE(0, 1), then return 1000 bytes.
    try expect(!try evm.executeTransaction(.{
        .from = sender,
        .to = null,
        .value = BigInt.init(5),
        .data = &.{ 0x60, 1, 0x60, 0, 0x55, 0x61, 3, 0xe8, 0x60, 0, 0xf3 },
        .gas_price = BigInt.zero(),
        .gas_limit = 100_000,
    }));
    try expect((try evm.loadBalance(sender)).eq(BigInt.init(10)));
    if (evm.accounts.get(address)) |acct| {
        try expect(acct.storage.count() == 0 and acct.nonce == 0 and acct.balance.isZero());
    }
}

test "CREATE preserves existing code even when the destination nonce is zero" {
    var evm = try EVM.init(std.testing.allocator);
    defer evm.deinit();
    evm.setGasLimit(100_000);
    const address = crypto.createAddress(evm.current_address, 0);
    try evm.storeBalance(address, BigInt.init(1));
    evm.accounts.getPtr(address).?.code = try evm.allocator.dupe(u8, &.{0x42});
    try expect((try deploy(evm, &.{0}, false)).isZero());
    try std.testing.expectEqualSlices(u8, &.{0x42}, evm.accounts.get(address).?.code);
}

test "creation transaction accepts both size limits and rejects one extra init byte" {
    var evm = try EVM.init(std.testing.allocator);
    defer evm.deinit();
    const sender: [20]u8 = @splat(1);
    const init = [_]u8{ 0x61, 0x60, 0, 0x60, 0, 0xf3 } ++ [_]u8{0} ** (49_153 - 6);
    var tx = @import("../src/main.zig").Transaction{
        .from = sender,
        .to = null,
        .value = BigInt.zero(),
        .data = &init,
        .gas_price = BigInt.zero(),
        .gas_limit = 10_000_000,
    };
    try std.testing.expectError(error.OutOfGas, evm.executeTransaction(tx));
    tx.data = init[0..49_152];
    try expect(try evm.executeTransaction(tx));
    const acct = evm.accounts.get(crypto.createAddress(sender, 0)).?;
    try expect(acct.nonce == 1 and acct.code.len == 24_576);
    // Intrinsic: base, creation, calldata tokens (4 non-zero bytes count 4 each), init-code words.
    const calldata_gas = 4 * (4 * 4 + (49_152 - 4));
    const return_memory_gas = 3 * 768 + 768 * 768 / 512;
    try std.testing.expectEqual(21_000 + 32_000 + calldata_gas + 2 * 1536 + 6 + return_memory_gas + 200 * 24_576, evm.gas_used);
}
