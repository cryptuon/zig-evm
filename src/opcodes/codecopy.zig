// File: src/opcodes/codecopy.zig
// CODECOPY (0x39): Copy code running in current environment to memory
// Stack: destOffset, offset, size -> (none)
// Copies 'size' bytes of code from 'offset' to memory at 'destOffset'
// Pads with zeros if reading beyond code length

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.CODECOPY),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    const dest_offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const code_offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const size_big = evm.stack.pop() orelse return error.StackUnderflow;

    const dest = try evm.expandMemory(dest_offset_big, size_big, 3);
    const start: usize = if (code_offset_big.fitsInU64())
        @intCast(@min(code_offset_big.data[0], evm.code.len))
    else
        evm.code.len;
    const count = @min(dest.len, evm.code.len - start);
    @memcpy(dest[0..count], evm.code[start..][0..count]);
    @memset(dest[count..], 0);
}
