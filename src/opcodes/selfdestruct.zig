const std = @import("std");
const main = @import("../main.zig");

pub fn getImpl() struct { code: u8, impl: main.OpcodeImpl } {
    return .{ .code = @intFromEnum(main.Opcode.SELFDESTRUCT), .impl = .{ .execute = execute } };
}

fn execute(evm: *main.EVM) !void {
    if (evm.call_stack.isStatic()) return error.StaticCallViolation;
    const word = evm.stack.pop() orelse return error.StackUnderflow;
    const beneficiary = word.toBytes()[12..32].*;
    if (try evm.accessAccount(beneficiary)) try evm.consumeGas(main.EVM.COLD_ACCOUNT_ACCESS_COST);

    const address = evm.current_address;
    const balance = try evm.loadBalance(address);
    const to_self = std.mem.eql(u8, &address, &beneficiary);
    if (!to_self and !balance.isZero()) {
        try evm.noteRead(main.StateKey.codeOf(beneficiary));
        const prior = try evm.loadBalance(beneficiary);
        // EIP-161: an account is empty when it has no balance, nonce or code.
        const empty = prior.isZero() and if (evm.accounts.get(beneficiary)) |acct| acct.nonce == 0 and acct.code.len == 0 else true;
        if (empty) try evm.consumeGas(25000);
        try evm.storeBalance(beneficiary, prior.add(balance));
    }
    // EIP-6780 burns a self-transfer only for a newly created contract.
    if (!balance.isZero() and (!to_self or evm.created.contains(address))) {
        try evm.storeBalance(address, main.BigInt.zero());
    }
    try evm.scheduleDeletion(address);
    if (evm.return_data.len > 0) evm.allocator.free(evm.return_data);
    evm.return_data = &.{};
    evm.stop_execution = true;
}
