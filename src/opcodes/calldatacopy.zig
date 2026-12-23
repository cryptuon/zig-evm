// File: src/opcodes/calldatacopy.zig
// CALLDATACOPY (0x37): Copy calldata to memory
// Stack: destOffset, offset, size -> (none)
// Copies 'size' bytes from calldata at 'offset' to memory at 'destOffset'
// Pads with zeros if reading beyond calldata length

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.CALLDATACOPY),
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
    const start: usize = if (data_offset_big.fitsInU64())
        @intCast(@min(data_offset_big.data[0], evm.calldata.len))
    else
        evm.calldata.len;
    const count = @min(dest.len, evm.calldata.len - start);
    @memcpy(dest[0..count], evm.calldata[start..][0..count]);
    @memset(dest[count..], 0);
}
