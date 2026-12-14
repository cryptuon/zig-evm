// File: tests/test_advanced_arithmetic.zig

const std = @import("std");
const testing = std.testing;
const EVM = @import("../src/main.zig").EVM;
const BigInt = @import("../src/main.zig").BigInt;

test "SMOD: signed modulo operation" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test positive % positive: 7 % 3 = 1
    try evm.stack.push(evm.allocator, BigInt.init(3));
    try evm.stack.push(evm.allocator, BigInt.init(7));

    evm.code = &[_]u8{0x07}; // SMOD
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 1);
    try testing.expect(result.data[1] == 0);
    try testing.expect(result.data[2] == 0);
    try testing.expect(result.data[3] == 0);
}

test "SMOD: signed modulo with negative dividend" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test -7 % 3 = -1 (signed remainder behavior)
    const neg_seven = BigInt.init(7).negate();
    try evm.stack.push(evm.allocator, BigInt.init(3));
    try evm.stack.push(evm.allocator, neg_seven);

    evm.code = &[_]u8{0x07}; // SMOD
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.eq(BigInt.init(1).negate()));
}

test "SMOD: modulo by zero returns zero" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    try evm.stack.push(evm.allocator, BigInt.init(0));
    try evm.stack.push(evm.allocator, BigInt.init(7));

    evm.code = &[_]u8{0x07}; // SMOD
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.isZero());
}

test "ADDMOD: addition modulo operation" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test (5 + 3) % 4 = 0
    try evm.stack.push(evm.allocator, BigInt.init(4));
    try evm.stack.push(evm.allocator, BigInt.init(3));
    try evm.stack.push(evm.allocator, BigInt.init(5));

    evm.code = &[_]u8{0x08}; // ADDMOD
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.isZero());
}

test "ADDMOD: large numbers modulo" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test (10 + 15) % 7 = 4
    try evm.stack.push(evm.allocator, BigInt.init(7));
    try evm.stack.push(evm.allocator, BigInt.init(15));
    try evm.stack.push(evm.allocator, BigInt.init(10));

    evm.code = &[_]u8{0x08}; // ADDMOD
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 4);
}

test "ADDMOD: modulo by zero returns zero" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    try evm.stack.push(evm.allocator, BigInt.init(0));
    try evm.stack.push(evm.allocator, BigInt.init(3));
    try evm.stack.push(evm.allocator, BigInt.init(5));

    evm.code = &[_]u8{0x08}; // ADDMOD
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.isZero());
}

test "MULMOD: multiplication modulo operation" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test (3 * 4) % 5 = 2
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(4));
    try evm.stack.push(evm.allocator, BigInt.init(3));

    evm.code = &[_]u8{0x09}; // MULMOD
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 2);
}

test "MULMOD: large multiplication modulo" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test (7 * 8) % 10 = 6
    try evm.stack.push(evm.allocator, BigInt.init(10));
    try evm.stack.push(evm.allocator, BigInt.init(8));
    try evm.stack.push(evm.allocator, BigInt.init(7));

    evm.code = &[_]u8{0x09}; // MULMOD
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 6);
}

test "MULMOD: modulo by zero returns zero" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    try evm.stack.push(evm.allocator, BigInt.init(0));
    try evm.stack.push(evm.allocator, BigInt.init(4));
    try evm.stack.push(evm.allocator, BigInt.init(3));

    evm.code = &[_]u8{0x09}; // MULMOD
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.isZero());
}

test "EXP: basic exponentiation" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test 2^3 = 8
    try evm.stack.push(evm.allocator, BigInt.init(3));
    try evm.stack.push(evm.allocator, BigInt.init(2));

    evm.code = &[_]u8{0x0a}; // EXP
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 8);
}

test "EXP: power of zero" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test 5^0 = 1
    try evm.stack.push(evm.allocator, BigInt.init(0));
    try evm.stack.push(evm.allocator, BigInt.init(5));

    evm.code = &[_]u8{0x0a}; // EXP
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 1);
}

test "EXP: zero to positive power" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test 0^5 = 0
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(0));

    evm.code = &[_]u8{0x0a}; // EXP
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.isZero());
}

test "EXP: one to any power" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test 1^100 = 1
    try evm.stack.push(evm.allocator, BigInt.init(100));
    try evm.stack.push(evm.allocator, BigInt.init(1));

    evm.code = &[_]u8{0x0a}; // EXP
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 1);
}

test "EXP: 2^100 spans two limbs" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Stack: base on top, exponent below. 2^100 = 2^64 * 2^36.
    try evm.stack.push(evm.allocator, BigInt.init(100));
    try evm.stack.push(evm.allocator, BigInt.init(2));

    evm.code = &[_]u8{0x0a}; // EXP
    evm.pc = 0;
    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expectEqual(@as(u64, 0), result.data[0]);
    try testing.expectEqual(@as(u64, 1) << 36, result.data[1]);
    try testing.expectEqual(@as(u64, 0), result.data[2]);
    try testing.expectEqual(@as(u64, 0), result.data[3]);
}

test "EXP: 100^10 exceeds 64 bits without being truncated" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    try evm.stack.push(evm.allocator, BigInt.init(10));
    try evm.stack.push(evm.allocator, BigInt.init(100));

    evm.code = &[_]u8{0x0a}; // EXP
    evm.pc = 0;
    try evm.execute();

    // 10^20 = 0x5_6BC75E2D_63100000
    const result = evm.stack.pop().?;
    try testing.expectEqual(@as(u256, 100000000000000000000), result.toU256());
}

test "EXP: result wraps modulo 2^256" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // 2^256 mod 2^256 = 0
    try evm.stack.push(evm.allocator, BigInt.init(256));
    try evm.stack.push(evm.allocator, BigInt.init(2));
    // 2^255 sets only the top bit
    try evm.stack.push(evm.allocator, BigInt.init(255));
    try evm.stack.push(evm.allocator, BigInt.init(2));

    // First run consumes (base 2, exponent 255); the second (2, 256).
    evm.code = &[_]u8{0x0a}; // EXP
    evm.pc = 0;
    try evm.execute();
    const top = evm.stack.pop().?;
    try testing.expectEqual(@as(u64, 0x8000000000000000), top.data[3]);
    try testing.expectEqual(@as(u64, 0), top.data[0]);

    evm.pc = 0;
    try evm.execute();
    try testing.expect(evm.stack.pop().?.isZero());
}

test "EXP: charges 50 gas per exponent byte (EIP-160)" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();
    evm.setGasLimit(1000);

    // exponent 0x0100 is two bytes: 10 static + 2 * 50 dynamic
    try evm.stack.push(evm.allocator, BigInt.init(0x0100));
    try evm.stack.push(evm.allocator, BigInt.init(1));

    evm.code = &[_]u8{0x0a}; // EXP
    evm.pc = 0;
    try evm.execute();

    try testing.expectEqual(@as(u64, 110), evm.gas_used);
}

test "SGT: signed greater than comparison - positive numbers" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test 10 > 5 = true (1)
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(10));

    evm.code = &[_]u8{0x13}; // SGT
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 1);
}

test "SGT: signed greater than comparison - equal numbers" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test 5 > 5 = false (0)
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, BigInt.init(5));

    evm.code = &[_]u8{0x13}; // SGT
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 0);
}

test "SGT: signed greater than - positive vs negative" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test 5 > -3 = true (1)
    const neg_three = BigInt.init(3).negate();
    try evm.stack.push(evm.allocator, neg_three);
    try evm.stack.push(evm.allocator, BigInt.init(5));

    evm.code = &[_]u8{0x13}; // SGT
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 1);
}

test "SGT: signed greater than - negative vs positive" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test -3 > 5 = false (0)
    const neg_three = BigInt.init(3).negate();
    try evm.stack.push(evm.allocator, BigInt.init(5));
    try evm.stack.push(evm.allocator, neg_three);

    evm.code = &[_]u8{0x13}; // SGT
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 0);
}

test "SGT: signed greater than - negative numbers" {
    var evm = try EVM.init(testing.allocator);
    defer evm.deinit();

    // Test -2 > -5 = true (1)
    const neg_two = BigInt.init(2).negate();
    const neg_five = BigInt.init(5).negate();
    try evm.stack.push(evm.allocator, neg_five);
    try evm.stack.push(evm.allocator, neg_two);

    evm.code = &[_]u8{0x13}; // SGT
    evm.pc = 0;

    try evm.execute();

    const result = evm.stack.pop().?;
    try testing.expect(result.data[0] == 1);
}