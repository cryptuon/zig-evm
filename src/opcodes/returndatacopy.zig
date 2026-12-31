// File: src/opcodes/returndatacopy.zig
// RETURNDATACOPY (0x3e): Copy return data to memory
// Stack: destOffset, offset, size -> (none)
// Copies 'size' bytes from return data at 'offset' to memory at 'destOffset'

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.RETURNDATACOPY),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    const dest_offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const data_offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const size_big = evm.stack.pop() orelse return error.StackUnderflow;

    const dest = try evm.expandMemory(dest_offset_big, size_big, 3);
    if (!data_offset_big.fitsInU64() or data_offset_big.data[0] > evm.return_data.len)
        return error.ReturnDataOutOfBounds;
    const start: usize = @intCast(data_offset_big.data[0]);
    if (dest.len > evm.return_data.len - start) return error.ReturnDataOutOfBounds;
    @memcpy(dest, evm.return_data[start..][0..dest.len]);
}
