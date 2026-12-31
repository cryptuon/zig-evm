// File: src/opcodes/delegatecall.zig
// DELEGATECALL (0xf4): Call with another contract's code, preserving context
// Stack: gas, addr, argsOffset, argsSize, retOffset, retSize -> success
// Preserves msg.sender and msg.value, uses caller's storage

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;
const StateKey = @import("../main.zig").StateKey;

// Gas costs
const CALL_BASE_GAS: u64 = 100;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.DELEGATECALL),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    // Pop stack arguments (no value parameter in DELEGATECALL)
    const gas_big = evm.stack.pop() orelse return error.StackUnderflow;
    const addr_big = evm.stack.pop() orelse return error.StackUnderflow;
    const args_offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const args_size_big = evm.stack.pop() orelse return error.StackUnderflow;
    const ret_offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const ret_size_big = evm.stack.pop() orelse return error.StackUnderflow;

    // Extract address (last 20 bytes)
    const addr_bytes = addr_big.toBytes();
    var target_addr: [20]u8 = undefined;
    @memcpy(&target_addr, addr_bytes[12..32]);

    // Expand both windows before forwarding gas. Keep only the output
    // indices since expanding the input may relocate memory.
    const ret_size = (try evm.expandMemory(ret_offset_big, ret_size_big, 0)).len;
    const ret_offset: usize = if (ret_size == 0) 0 else @intCast(ret_offset_big.data[0]);
    const calldata = try evm.expandMemory(args_offset_big, args_size_big, 0);

    // Consume base gas
    try evm.consumeGas(CALL_BASE_GAS);

    // Check call depth
    if (evm.call_stack.depth() >= 1024) {
        try evm.stack.push(evm.allocator, BigInt.zero());
        return;
    }

    // Record the dependency on the target's code (EIP-2929 account access + the
    // code read that selects what to execute).
    _ = try evm.accessAccount(target_addr);
    try evm.noteRead(StateKey.codeOf(target_addr));

    // Get target's code
    const target_code = if (evm.accounts.get(target_addr)) |acc| acc.code else &[_]u8{};

    // If no code, call succeeds with no execution and empty return data.
    if (target_code.len == 0) {
        if (evm.return_data.len > 0) evm.allocator.free(evm.return_data);
        evm.return_data = &[_]u8{};
        try evm.stack.push(evm.allocator, BigInt.init(1));
        return;
    }

    // Read calldata and execute the target's code in the CALLER's context:
    // storage and address stay the current contract's, and msg.sender / msg.value
    // are preserved from the parent frame.

    const gas_requested: u64 = if (gas_big.fitsInU64()) gas_big.data[0] else std.math.maxInt(u64);
    const call_gas = @min(gas_requested, evm.gas - evm.gas / 64);
    const ok = try evm.runSubContext(target_code, evm.current_address, evm.caller_address, evm.call_value, calldata, evm.call_stack.isStatic(), call_gas);

    const ncopy = @min(ret_size, evm.return_data.len);
    for (0..ncopy) |i| try evm.memory.storeByte(evm.allocator, ret_offset + i, evm.return_data[i]);

    try evm.stack.push(evm.allocator, if (ok) BigInt.init(1) else BigInt.zero());
}
