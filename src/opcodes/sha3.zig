// File: src/opcodes/sha3.zig
// SHA3/KECCAK256 (0x20): Compute Keccak-256 hash
// Stack: offset, size -> hash
// Computes the Keccak-256 hash of memory[offset:offset+size]
//
// Gas cost: 30 + 6 * ceil(size / 32)

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;
const crypto = @import("../crypto.zig");

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.SHA3),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    const offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const size_big = evm.stack.pop() orelse return error.StackUnderflow;

    const data = try evm.expandMemory(offset_big, size_big, 6);
    try evm.stack.push(evm.allocator, BigInt.fromBytes(crypto.keccak256(data)));
}
