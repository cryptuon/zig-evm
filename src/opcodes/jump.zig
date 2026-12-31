// File: src/opcodes/jump.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const isValidJumpDest = @import("jumpdest.zig").isValidJumpDest;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.JUMP),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    if (evm.stack.pop()) |dest_bigint| {
        // The destination must be a JUMPDEST instruction, not PUSH data.
        if (!isValidJumpDest(evm.code, dest_bigint)) {
            return error.InvalidJump;
        }
        const dest: usize = @intCast(dest_bigint.data[0]);

        // Set program counter to jump destination
        evm.pc = dest;
    } else return error.StackUnderflow;
}