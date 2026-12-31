// File: src/opcodes/jumpi.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const isValidJumpDest = @import("jumpdest.zig").isValidJumpDest;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.JUMPI),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    if (evm.stack.pop()) |dest_bigint| {
        if (evm.stack.pop()) |condition_bigint| {
            // Check if condition is non-zero (truthy)
            if (!condition_bigint.isZero()) {
                // The destination must be a JUMPDEST instruction, not PUSH data.
                if (!isValidJumpDest(evm.code, dest_bigint)) {
                    return error.InvalidJump;
                }
                const dest: usize = @intCast(dest_bigint.data[0]);

                // Set program counter to jump destination
                evm.pc = dest;
            }
            // If condition is zero, continue to next instruction (no jump)
        } else return error.StackUnderflow;
    } else return error.StackUnderflow;
}