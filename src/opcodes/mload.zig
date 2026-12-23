// File: src/opcodes/mload.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.MLOAD),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    const offset = evm.stack.pop() orelse return error.StackUnderflow;
    const data = try evm.expandMemory(offset, .init(32), 0);
    try evm.stack.push(evm.allocator, BigInt.fromBytes(data[0..32].*));
}
