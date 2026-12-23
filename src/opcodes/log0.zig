// File: src/opcodes/log0.zig
// LOG0 (0xa0): Emit log with no topics
// Stack: offset, size ->
// Gas: 375 + 8*size + memory expansion

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;
const Log = @import("../main.zig").Log;

const LOG_BASE_GAS: u64 = 375;
const LOG_DATA_GAS: u64 = 8; // Per byte of data
const LOG_TOPIC_GAS: u64 = 375; // Per topic

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.LOG0),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    // Check if in static context
    if (evm.call_stack.isStatic()) {
        return error.StaticCallViolation;
    }

    // Pop stack arguments
    const offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const size_big = evm.stack.pop() orelse return error.StackUnderflow;

    const data = try evm.expandMemory(offset_big, size_big, 0);
    const data_gas: u64 = @as(u64, data.len) * LOG_DATA_GAS;
    try evm.consumeGas(LOG_BASE_GAS + data_gas);

    var log = Log.init(evm.allocator, evm.current_address);
    try log.setData(evm.allocator, data);

    // Add to logs
    try evm.logs.append(log);
}
