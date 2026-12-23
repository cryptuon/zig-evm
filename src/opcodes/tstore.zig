// TSTORE (0x5d): journal a transaction-local write without recording a state access.
const main = @import("../main.zig");

pub fn getImpl() struct { code: u8, impl: main.OpcodeImpl } {
    return .{ .code = @intFromEnum(main.Opcode.TSTORE), .impl = .{ .execute = execute } };
}

fn execute(evm: *main.EVM) !void {
    if (evm.call_stack.isStatic()) return error.StaticCallViolation;
    const slot = evm.stack.pop() orelse return error.StackUnderflow;
    const value = evm.stack.pop() orelse return error.StackUnderflow;
    const key = main.StateKey.storageOf(evm.current_address, slot);
    try evm.journal.ensureUnusedCapacity(evm.allocator, 1);
    const entry = try evm.transient.getOrPut(key);
    evm.journal.appendAssumeCapacity(.{
        .key = key,
        .old = if (entry.found_existing) entry.value_ptr.* else main.BigInt.zero(),
        .transient = true,
    });
    entry.value_ptr.* = value;
}
