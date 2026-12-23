// File: src/opcodes/log4.zig
// LOG4 (0xa4): Emit log with 4 topics
// Stack: offset, size, topic1, topic2, topic3, topic4 ->

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;
const Log = @import("../main.zig").Log;

const LOG_BASE_GAS: u64 = 375;
const LOG_DATA_GAS: u64 = 8;
const LOG_TOPIC_GAS: u64 = 375;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.LOG4),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    if (evm.call_stack.isStatic()) {
        return error.StaticCallViolation;
    }

    const offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const size_big = evm.stack.pop() orelse return error.StackUnderflow;
    const topic1_big = evm.stack.pop() orelse return error.StackUnderflow;
    const topic2_big = evm.stack.pop() orelse return error.StackUnderflow;
    const topic3_big = evm.stack.pop() orelse return error.StackUnderflow;
    const topic4_big = evm.stack.pop() orelse return error.StackUnderflow;

    const data = try evm.expandMemory(offset_big, size_big, 0);
    const data_gas: u64 = @as(u64, data.len) * LOG_DATA_GAS;
    try evm.consumeGas(LOG_BASE_GAS + data_gas + LOG_TOPIC_GAS * 4);

    var log = Log.init(evm.allocator, evm.current_address);
    try log.addTopic(topic1_big.toBytes());
    try log.addTopic(topic2_big.toBytes());
    try log.addTopic(topic3_big.toBytes());
    try log.addTopic(topic4_big.toBytes());
    try log.setData(evm.allocator, data);

    try evm.logs.append(log);
}
