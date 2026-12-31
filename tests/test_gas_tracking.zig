// File: tests/test_gas_tracking.zig

const std = @import("std");
const testing = std.testing;
const EVM = @import("../src/main.zig").EVM;
const Opcode = @import("../src/main.zig").Opcode;
const BigInt = @import("../src/main.zig").BigInt;

test "gas tracking: basic gas consumption" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Set initial gas limit
    evm.setGasLimit(1000);

    // Execute a simple ADD operation (costs 3 gas)
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(10));

    evm.code = &[_]u8{0x01}; // ADD
    evm.pc = 0;

    try evm.execute();

    // Check gas consumption
    try testing.expect(evm.gas_used == 3);
    try testing.expect(evm.gas == 997); // 1000 - 3
}

test "gas tracking: multiple operations" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    evm.setGasLimit(1000);

    // Execute ADD (3 gas) + MUL (3 gas) + SUB (3 gas) = 9 gas total
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(10));
    try evm.stack.push(evm.allocator, BigInt.init(2));
    try evm.stack.push(evm.allocator, BigInt.init(3));

    evm.code = &[_]u8{ 0x01, 0x02, 0x03 }; // ADD, MUL, SUB
    evm.pc = 0;

    try evm.execute();

    try testing.expect(evm.gas_used == 9);
    try testing.expect(evm.gas == 991); // 1000 - 9
}

test "gas tracking: GAS opcode returns remaining gas" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    evm.setGasLimit(1000);

    // Execute GAS opcode (costs 2 gas)
    evm.code = &[_]u8{0x5a}; // GAS
    evm.pc = 0;

    try evm.execute();

    // The GAS opcode should have consumed 2 gas, then pushed 998 onto the stack
    try testing.expect(evm.gas_used == 2);
    try testing.expect(evm.gas == 998);

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 998);
}

test "gas tracking: out of gas error" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Set very low gas limit
    evm.setGasLimit(2);

    // Try to execute ADD (costs 3 gas, but we only have 2)
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(10));

    evm.code = &[_]u8{0x01}; // ADD
    evm.pc = 0;

    // Should fail with OutOfGas error
    const result = evm.execute();
    try testing.expectError(error.OutOfGas, result);

    // Gas should not have been consumed
    try testing.expect(evm.gas_used == 0);
    try testing.expect(evm.gas == 2);
}

test "gas tracking: exact gas consumption" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Set gas limit to exactly what we need for one ADD operation
    evm.setGasLimit(3);

    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(10));

    evm.code = &[_]u8{0x01}; // ADD
    evm.pc = 0;

    try evm.execute();

    // Should consume exactly all gas
    try testing.expect(evm.gas_used == 3);
    try testing.expect(evm.gas == 0);

    // Result should still be correct
    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 15);
}

test "gas tracking: expensive operations" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    evm.setGasLimit(10000);

    // BALANCE on a cold account costs 2600 gas (EIP-2929); the same account
    // is warm afterwards, so a second BALANCE costs 100.
    var address = BigInt.init(0);
    address.data[0] = 0x1234567890abcdef;
    try evm.stack.push(evm.allocator, address);

    evm.code = &[_]u8{0x31}; // BALANCE
    evm.pc = 0;

    try evm.execute();

    try testing.expectEqual(@as(u64, EVM.COLD_ACCOUNT_ACCESS_COST), evm.gas_used);
    try testing.expectEqual(@as(u64, 10000 - EVM.COLD_ACCOUNT_ACCESS_COST), evm.gas);

    _ = evm.stack.pop();
    try evm.stack.push(evm.allocator, address);
    evm.pc = 0;
    try evm.execute();

    try testing.expectEqual(@as(u64, EVM.COLD_ACCOUNT_ACCESS_COST + EVM.WARM_STORAGE_READ_COST), evm.gas_used);
}

test "gas tracking: different gas costs for different opcodes" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    evm.setGasLimit(1000);

    // Test different opcodes with different costs
    // PUSH1 (3 gas) + ADDRESS (2 gas) + EQ (3 gas) = 8 gas total
    evm.code = &[_]u8{ 0x60, 0x01, 0x30, 0x14 }; // PUSH1 1, ADDRESS, EQ
    evm.pc = 0;

    try evm.execute();

    try testing.expect(evm.gas_used == 8);
    try testing.expect(evm.gas == 992);
}

test "gas tracking: STOP opcode costs zero gas" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    evm.setGasLimit(1000);

    // Execute STOP opcode (costs 0 gas)
    evm.code = &[_]u8{0x00}; // STOP
    evm.pc = 0;

    try evm.execute();

    try testing.expect(evm.gas_used == 0);
    try testing.expect(evm.gas == 1000);
}

test "gas tracking: gas reset when setting new limit" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    evm.setGasLimit(500);

    // Consume some gas
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(10));

    evm.code = &[_]u8{0x01}; // ADD
    evm.pc = 0;

    try evm.execute();

    try testing.expect(evm.gas_used == 3);
    try testing.expect(evm.gas == 497);

    // Reset gas limit
    evm.setGasLimit(1000);

    try testing.expect(evm.gas_used == 0);
    try testing.expect(evm.gas == 1000);
    try testing.expect(evm.gas_limit == 1000);
}

test "gas tracking: complex operation sequence" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    evm.setGasLimit(1000);

    // Simple sequence: PUSH1 (3) + PUSH1 (3) + ADD (3) = 9 gas
    evm.code = &[_]u8{ 0x60, 0x02, 0x60, 0x04, 0x01 }; // PUSH1 2, PUSH1 4, ADD
    evm.pc = 0;

    try evm.execute();

    // Gas costs: PUSH1(3) + PUSH1(3) + ADD(3) = 9
    try testing.expect(evm.gas_used == 9);
    try testing.expect(evm.gas == 991);

    // Stack should have result of 2+4 = 6
    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 6);
}

test "gas tracking: gas info helper function" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    evm.setGasLimit(1000);

    // Execute a few operations
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(10));

    evm.code = &[_]u8{0x01}; // ADD
    evm.pc = 0;

    try evm.execute();

    const gas_info = evm.getGasInfo();
    try testing.expect(gas_info.used == 3); // ADD(3)
    try testing.expect(gas_info.remaining == 997);
    try testing.expect(gas_info.limit == 1000);
}

fn installCallee(evm: *EVM, code: []const u8) ![20]u8 {
    const address = [_]u8{0} ** 19 ++ [_]u8{0x42};
    try evm.accounts.put(address, .{
        .balance = BigInt.zero(),
        .nonce = 0,
        .code = try evm.allocator.dupe(u8, code),
        .storage = std.AutoHashMap(BigInt, BigInt).init(evm.allocator),
    });
    return address;
}

fn expectFailedCallGas(code: []const u8, callee_used: u64) !void {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();
    evm.setGasLimit(100_000);
    _ = try installCallee(evm, code);

    // Empty input/output, no value, target 0x42, forward 50,000 gas.
    for (0..5) |_| try evm.stack.push(evm.allocator, BigInt.zero());
    try evm.stack.push(evm.allocator, BigInt.init(0x42));
    try evm.stack.push(evm.allocator, BigInt.init(50_000));
    evm.code = &.{ 0xf1, 0x5a }; // CALL, GAS
    try evm.execute();

    const used = EVM.getGasCost(.CALL) + EVM.COLD_ACCOUNT_ACCESS_COST + callee_used + EVM.getGasCost(.GAS);
    try testing.expectEqual(used, evm.gas_used);
    try testing.expectEqual(100_000 - used, evm.gas);
    try testing.expectEqual(evm.gas, evm.stack.pop().?.data[0]);
    try testing.expect(evm.stack.pop().?.isZero());
}

test "CALL consumes all forwarded gas on exceptional halts" {
    try expectFailedCallGas(&.{0xfe}, 50_000); // INVALID
    try expectFailedCallGas(&.{0x0c}, 50_000); // undefined opcode
    try expectFailedCallGas(&.{0x50}, 50_000); // POP underflow
    try expectFailedCallGas(&.{ 0x60, 0, 0x56 }, 50_000); // bad JUMP
    try expectFailedCallGas(&.{ 0x5b, 0x60, 0, 0x56 }, 50_000); // loop until out of gas
}

test "CALL returns unused gas on REVERT" {
    try expectFailedCallGas(&.{ 0x60, 0, 0x60, 0, 0xfd }, 2 * EVM.getGasCost(.PUSH1) + EVM.getGasCost(.REVERT));
}

test "INVALID consumes the entire transaction gas limit" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();
    const target = try installCallee(evm, &.{0xfe});
    const ok = try evm.executeTransaction(.{
        .from = [_]u8{0} ** 20,
        .to = target,
        .value = BigInt.zero(),
        .data = &.{},
        .gas_limit = 100_000,
        .gas_price = BigInt.zero(),
    });
    try testing.expect(!ok);
    try testing.expectEqual(100_000, evm.gas_used);
    try testing.expectEqual(0, evm.gas);
}

test "INVALID has a dedicated opcode error" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();
    evm.setGasLimit(100);
    evm.code = &.{0xfe};
    try testing.expectError(error.InvalidOpcode, evm.execute());
}

fn expectMemoryGas(op: Opcode, operands: []const u64, expected: u64) !void {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();
    evm.setGasLimit(100_000);
    if (op == .RETURNDATACOPY) evm.return_data = try evm.allocator.dupe(u8, &([_]u8{0} ** 33));
    // Use the same warm target for every call variant.
    switch (op) {
        .CALL, .CALLCODE, .DELEGATECALL, .STATICCALL => _ = try evm.accessAccount(([_]u8{0} ** 19) ++ .{42}),
        else => {},
    }
    var i = operands.len;
    while (i > 0) {
        i -= 1;
        try evm.stack.push(evm.allocator, BigInt.init(operands[i]));
    }
    evm.code = &.{@intFromEnum(op)};
    try evm.execute();
    errdefer std.debug.print("opcode {s}\n", .{@tagName(op)});
    try testing.expectEqual(expected, evm.gas_used);
}

test "memory gas: loads, stores and quadratic expansion" {
    try expectMemoryGas(.MLOAD, &.{0}, 3 + 3);
    try expectMemoryGas(.MSTORE, &.{ 1, 42 }, 3 + 6);
    try expectMemoryGas(.MSTORE8, &.{ 704, 42 }, 3 + 23 * 3 + 1);
}

test "memory gas: copies charge per started word separately from expansion" {
    try expectMemoryGas(.CODECOPY, &.{ 32, 0, 33 }, 3 + 6 + 9);
    try expectMemoryGas(.EXTCODECOPY, &.{ 42, 32, 0, 33 }, 2600 + 6 + 9);
    try expectMemoryGas(.RETURNDATACOPY, &.{ 32, 0, 33 }, 3 + 6 + 9);
}

test "memory gas: repeated CALLDATACOPY expands only once" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();
    evm.setGasLimit(27);
    for ([_]u64{ 33, 0, 32, 33, 0, 32 }) |v| try evm.stack.push(evm.allocator, BigInt.init(v));
    evm.code = &.{ 0x37, 0x37 };
    try evm.execute();
    try testing.expectEqual(@as(u64, 2 * (3 + 6) + 9), evm.gas_used);
    try testing.expectEqual(@as(usize, 96), evm.memory.size());
    try testing.expectEqualSlices(u8, &([_]u8{0} ** 96), evm.memory.data.items);
}

test "memory gas: return, revert, hash and logs" {
    try expectMemoryGas(.RETURN, &.{ 32, 33 }, 9);
    try expectMemoryGas(.REVERT, &.{ 32, 33 }, 9);
    try expectMemoryGas(.SHA3, &.{ 32, 33 }, 30 + 12 + 9);
    const args = [_]u64{ 32, 1, 1, 2, 3, 4 };
    for ([_]Opcode{ .LOG0, .LOG1, .LOG2, .LOG3, .LOG4 }, 0..) |op, topics| {
        try expectMemoryGas(op, args[0 .. 2 + topics], 375 * (1 + topics) + 8 + 6);
    }
}

test "memory gas: call windows and creation" {
    for ([_]Opcode{ .CALL, .CALLCODE, .STATICCALL, .DELEGATECALL }) |op| {
        const value = op == .CALL or op == .CALLCODE;
        try expectMemoryGas(op, if (value) &.{ 0, 42, 0, 32, 1, 64, 1 } else &.{ 0, 42, 32, 1, 64, 1 }, 100 + 9);
        try expectMemoryGas(op, if (value) &.{ 0, 42, 0, 64, 1, 32, 1 } else &.{ 0, 42, 64, 1, 32, 1 }, 100 + 9);
    }
    try expectMemoryGas(.CREATE, &.{ 0, 32, 33 }, 32000 + 4 + 9);
    try expectMemoryGas(.CREATE2, &.{ 0, 32, 33, 0 }, 32000 + 4 + 12 + 9);
}

test "memory gas: MSTORE rejects oversized offsets before allocation" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();
    var huge = BigInt.zero();
    huge.data[1] = 1;
    for ([_]BigInt{ huge, BigInt.init(std.math.maxInt(u64)), BigInt.init(1 << 60), BigInt.init(1024) }) |offset| {
        evm.setGasLimit(6);
        evm.pc = 0;
        evm.code = &.{0x52};
        try evm.stack.push(evm.allocator, BigInt.zero());
        try evm.stack.push(evm.allocator, offset);
        try testing.expectError(error.OutOfGas, evm.execute());
        try testing.expectEqual(@as(usize, 0), evm.memory.data.capacity);
    }
    try evm.stack.push(evm.allocator, BigInt.zero());
    try evm.stack.push(evm.allocator, huge);
    evm.pc = 0;
    evm.code = &.{0xf3};
    try evm.execute();
    try testing.expectEqual(@as(usize, 0), evm.memory.size());
}
