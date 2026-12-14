// File: src/opcodes/addmod.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.ADDMOD),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

// Operand order follows the Yellow Paper: a = top of stack, b = next,
// N = third. Result is (a + b) mod N computed without intermediate
// overflow; N == 0 yields 0.
fn execute(evm: *EVM) !void {
    const a = evm.stack.pop() orelse return error.StackUnderflow;
    const b = evm.stack.pop() orelse return error.StackUnderflow;
    const n = evm.stack.pop() orelse return error.StackUnderflow;
    try evm.stack.push(evm.allocator, BigInt.addmod(a, b, n));
}
