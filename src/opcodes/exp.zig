// File: src/opcodes/exp.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.EXP),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

/// Dynamic gas per byte of exponent (EIP-160).
pub const EXP_BYTE_GAS: u64 = 50;

// Operand order follows the Yellow Paper: base = top of stack, exponent =
// next. The result wraps modulo 2^256, like every EVM arithmetic op.
fn execute(evm: *EVM) !void {
    const base = evm.stack.pop() orelse return error.StackUnderflow;
    const exponent = evm.stack.pop() orelse return error.StackUnderflow;

    // The static 10 gas is charged by the interpreter loop; add 50 per
    // significant byte of the exponent.
    const exp_bytes: u64 = (exponent.bitLength() + 7) / 8;
    try evm.consumeGas(EXP_BYTE_GAS * exp_bytes);

    try evm.stack.push(evm.allocator, pow(base, exponent));
}

/// base^exponent mod 2^256 by square-and-multiply.
pub fn pow(base: BigInt, exponent: BigInt) BigInt {
    var result = BigInt.one();
    var b = base;
    var e = exponent;
    while (!e.isZero()) {
        if (e.data[0] & 1 == 1) result = result.mul(b);
        b = b.mul(b);
        e = e.shr(1);
    }
    return result;
}
