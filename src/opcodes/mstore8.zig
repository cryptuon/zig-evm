// File: src/opcodes/mstore8.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.MSTORE8),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    const offset = evm.stack.pop() orelse return error.StackUnderflow;
    const value = evm.stack.pop() orelse return error.StackUnderflow;
    const data = try evm.expandMemory(offset, .init(1), 0);
    data[0] = @truncate(value.data[0]);
}
