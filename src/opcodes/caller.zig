// File: src/opcodes/caller.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.CALLER),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    // Push the caller address onto the stack
    // An address is the low 20 bytes of the 256-bit word, big-endian (the
    // layout BALANCE, EXTCODESIZE and CALL decode).
    var word = [_]u8{0} ** 32;
    @memcpy(word[12..32], &evm.caller_address);
    const caller_value = BigInt.fromBytes(word);

    try evm.stack.push(evm.allocator, caller_value);
}