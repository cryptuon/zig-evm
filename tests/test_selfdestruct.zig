const std = @import("std");
const main = @import("../src/main.zig");
const EVM = main.EVM;
const BigInt = main.BigInt;
const crypto = @import("../src/crypto.zig");
const expect = std.testing.expect;
const expectEqual = std.testing.expectEqual;

const sender = [_]u8{0} ** 19 ++ [_]u8{0x11};
const contract = [_]u8{0} ** 19 ++ [_]u8{0x22};
const recipient = [_]u8{0} ** 19 ++ [_]u8{0x33};
const destroy = &[_]u8{ 0x60, 0x33, 0xff, 0xfe }; // INVALID must never run

fn setup(code: []const u8) !*EVM {
    var evm = try EVM.init(std.testing.allocator);
    errdefer evm.deinit();
    try evm.storeBalance(contract, BigInt.init(42));
    const account = evm.accounts.getPtr(contract).?;
    account.nonce = 1;
    account.code = try evm.allocator.dupe(u8, code);
    try account.storage.put(BigInt.zero(), BigInt.init(7));
    return evm;
}

fn transaction(to: ?[20]u8, data: []const u8) main.Transaction {
    return .{ .from = sender, .to = to, .value = BigInt.zero(), .data = data, .gas_limit = 200_000, .gas_price = BigInt.zero() };
}

test "SELFDESTRUCT retains existing code, nonce and storage and charges for a new beneficiary" {
    const evm = try setup(destroy);
    defer evm.deinit();
    try expect(try evm.executeTransaction(transaction(contract, &.{})));
    const account = evm.accounts.get(contract).?;
    try expect(account.balance.isZero());
    try expectEqual(1, account.nonce);
    try std.testing.expectEqualSlices(u8, destroy, account.code);
    try expectEqual(BigInt.init(7), account.storage.get(BigInt.zero()).?);
    try expectEqual(BigInt.init(42), try evm.loadBalance(recipient));
    try expectEqual(21000 + 3 + 5000 + 2600 + 25000, evm.gas_used);
    try expectEqual(0, evm.gas_refund);
}

test "SELFDESTRUCT charges for a beneficiary that exists but is empty" {
    const evm = try setup(destroy);
    defer evm.deinit();
    try evm.storeBalance(recipient, BigInt.zero());
    try expect(evm.accounts.contains(recipient));
    evm.resetForExecution(destroy, contract, 100_000);
    try evm.execute();
    try expectEqual(3 + 5000 + 2600 + 25000, evm.gas_used);
}

test "SELFDESTRUCT cold then warm beneficiary and zero balance" {
    const evm = try setup(destroy);
    defer evm.deinit();
    try evm.storeBalance(recipient, BigInt.init(8));
    evm.resetForExecution(destroy, contract, 100_000);
    try evm.execute();
    try expectEqual(3 + 5000 + 2600, evm.gas_used);
    try expectEqual(BigInt.init(50), try evm.loadBalance(recipient));
    evm.pc = 0;
    try evm.execute();
    try expectEqual(2 * (3 + 5000) + 2600, evm.gas_used);
    evm.resetForExecution(&.{ 0x60, 0x44, 0xff }, contract, 100_000);
    try evm.execute();
    try expectEqual(3 + 5000 + 2600, evm.gas_used);
}

test "SELFDESTRUCT to self preserves existing balance" {
    const evm = try setup(&.{ 0x60, 0x22, 0xff });
    defer evm.deinit();
    try expect(try evm.executeTransaction(transaction(contract, &.{})));
    try expectEqual(BigInt.init(42), try evm.loadBalance(contract));
    try expectEqual(21000 + 3 + 5000, evm.gas_used);
}

test "SELFDESTRUCT during transaction init code deletes the created account" {
    const evm = try setup(destroy);
    defer evm.deinit();
    try evm.storeBalance(sender, BigInt.init(10));
    var tx = transaction(null, destroy);
    tx.value = BigInt.init(9);
    try expect(try evm.executeTransaction(tx));
    try expect(!evm.accounts.contains(crypto.createAddress(sender, 0)));
    try expectEqual(BigInt.init(9), try evm.loadBalance(recipient));
}

test "SELFDESTRUCT in CREATE and CREATE2 init code" {
    const init = [_]u8{ 0x60, 0x33, 0xff };
    for ([_]u8{ 0xf0, 0xf5 }) |op| {
        // MSTORE the init code, then create with value 5 (extra zero is CREATE2 salt).
        const factory = [_]u8{0x62} ++ init ++ [_]u8{ 0x60, 0, 0x52, 0x60, 0, 0x60, 3, 0x60, 29, 0x60, 5, op };
        const evm = try setup(&factory);
        defer evm.deinit();
        try expect(try evm.executeTransaction(transaction(contract, &.{})));
        const addr = if (op == 0xf0) crypto.createAddress(contract, 1) else crypto.create2Address(contract, @splat(0), &init);
        try expect(!evm.accounts.contains(addr));
        try expectEqual(BigInt.init(5), try evm.loadBalance(recipient));
    }
}

test "STATICCALL rejects SELFDESTRUCT" {
    const evm = try setup(destroy[0..3]);
    defer evm.deinit();
    evm.resetForExecution(&.{ 0x60, 0, 0x60, 0, 0x60, 0, 0x60, 0, 0x60, 0x22, 0x61, 0xff, 0xff, 0xfa }, sender, 100_000);
    try evm.execute();
    try expect(evm.stack.pop().?.isZero());
    evm.resetForExecution(destroy, contract, 100_000);
    try evm.call_stack.push(main.CallFrame.init(sender, contract, contract, sender, BigInt.zero(), &.{}, evm.gas, destroy, true, false, false, 0));
    defer _ = evm.call_stack.pop();
    try std.testing.expectError(error.StaticCallViolation, evm.execute());
    try expectEqual(BigInt.init(42), try evm.loadBalance(contract));
}

test "reverted parent undoes child SELFDESTRUCT" {
    const evm = try setup(destroy);
    defer evm.deinit();
    // CALL contract, then REVERT.
    const parent = [_]u8{ 0x60, 0, 0x60, 0, 0x60, 0, 0x60, 0, 0x60, 0, 0x60, 0x22, 0x61, 0xff, 0xff, 0xf1, 0x60, 0, 0x60, 0, 0xfd };
    evm.resetForExecution(&.{}, sender, 100_000);
    try expect(!try evm.runSubContext(&parent, sender, sender, BigInt.zero(), &.{}, false, evm.gas));
    try expect(evm.warm_accounts.contains(recipient));
    try expectEqual(BigInt.init(42), try evm.loadBalance(contract));
    try expect(!evm.accounts.contains(recipient));
}

// Init code returns PUSH1 0x33 SELFDESTRUCT.
const deploy_destroy = [_]u8{ 0x62, 0x60, 0x33, 0xff, 0x60, 0, 0x52, 0x60, 3, 0x60, 29, 0xf3 };

test "SELFDESTRUCT in a later transaction preserves deployed code" {
    const evm = try setup(destroy);
    defer evm.deinit();
    try expect(try evm.executeTransaction(transaction(null, &deploy_destroy)));
    const addr = crypto.createAddress(sender, 0);
    try expect(try evm.executeTransaction(transaction(addr, &.{})));
    try std.testing.expectEqualSlices(u8, destroy[0..3], evm.accounts.get(addr).?.code);
}

test "SELFDESTRUCT leaves newly deployed code callable until transaction end" {
    const create = [_]u8{0x6b} ++ deploy_destroy ++ [_]u8{ 0x60, 0, 0x52, 0x60, 12, 0x60, 20, 0x60, 0, 0xf0 };
    // DUP6 picks up the CREATE result. Send 5 on each CALL and pop success.
    const call = [_]u8{ 0x60, 0, 0x60, 0, 0x60, 0, 0x60, 0, 0x60, 5, 0x85, 0x61, 0xff, 0xff, 0xf1, 0x50 };
    const factory = create ++ call ++ call;
    const evm = try setup(&factory);
    defer evm.deinit();
    try expect(try evm.executeTransaction(transaction(contract, &.{})));
    try expectEqual(BigInt.init(10), try evm.loadBalance(recipient));
    try expect(!evm.accounts.contains(crypto.createAddress(contract, 1)));
}
