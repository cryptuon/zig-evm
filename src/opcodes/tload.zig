// TLOAD (0x5c): read a transaction-local word for the executing contract.
const main = @import("../main.zig");

pub fn getImpl() struct { code: u8, impl: main.OpcodeImpl } {
    return .{ .code = @intFromEnum(main.Opcode.TLOAD), .impl = .{ .execute = execute } };
}

fn execute(evm: *main.EVM) !void {
    const slot = evm.stack.pop() orelse return error.StackUnderflow;
    const key = main.StateKey.storageOf(evm.current_address, slot);
    try evm.stack.push(evm.allocator, evm.transient.get(key) orelse main.BigInt.zero());
}
