// File: src/opcodes/revert.zig
// REVERT (0xfd): Halt execution, revert state changes, and return output data
// Stack: offset, size -> (none)
// Copies 'size' bytes from memory at 'offset' to return data,
// marks execution as reverted, and halts

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.REVERT),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    const offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const size_big = evm.stack.pop() orelse return error.StackUnderflow;

    const data = try evm.expandMemory(offset_big, size_big, 0);
    const result = try evm.allocator.dupe(u8, data);
    if (evm.return_data.len > 0) evm.allocator.free(evm.return_data);
    evm.return_data = result;
    evm.stop_execution = true;
    evm.execution_reverted = true;
}
