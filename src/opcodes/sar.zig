// File: src/opcodes/sar.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.SAR),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

// Stack: shift on top, value below (EIP-145). Sign is the top bit of the
// full 256-bit value; BigInt.sar handles shifts >= 256 and sign fill.
fn execute(evm: *EVM) !void {
    const shift = evm.stack.pop() orelse return error.StackUnderflow;
    const value = evm.stack.pop() orelse return error.StackUnderflow;
    try evm.stack.push(evm.allocator, value.sar(shift));
}
