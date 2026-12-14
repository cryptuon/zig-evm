// File: src/opcodes/slt.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.SLT),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

// Operand order follows the Yellow Paper: a = top of stack (mu_s[0]),
// b = next (mu_s[1]). BigInt helpers implement full 256-bit semantics
// (division by zero yields 0; signed ops use two's complement).
fn execute(evm: *EVM) !void {
    const a = evm.stack.pop() orelse return error.StackUnderflow;
    const b = evm.stack.pop() orelse return error.StackUnderflow;
    try evm.stack.push(evm.allocator, if (a.slt(b)) BigInt.one() else BigInt.zero());
}
