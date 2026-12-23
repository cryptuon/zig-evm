// File: src/opcodes/create.zig
// CREATE (0xf0): Create a new contract
// Stack: value, offset, size -> address
// Deploys a new contract using keccak256(rlp([sender, nonce]))

const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;
const crypto = @import("../crypto.zig");

// Gas costs for CREATE
const CREATE_GAS: u64 = 32000;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.CREATE),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    // Check if in static context (CREATE not allowed)
    if (evm.call_stack.isStatic()) {
        return error.StaticCallViolation;
    }

    // Consume base gas
    try evm.consumeGas(CREATE_GAS);

    // Pop stack arguments
    const value_big = evm.stack.pop() orelse return error.StackUnderflow;
    const offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const size_big = evm.stack.pop() orelse return error.StackUnderflow;

    if (!size_big.fitsInU64()) return error.OutOfGas;
    try evm.chargeInitCode(size_big.data[0], 0);
    if (!offset_big.fitsInU64()) {
        try evm.stack.push(evm.allocator, BigInt.zero());
        return;
    }
    const offset: usize = @intCast(offset_big.data[0]);
    const size: usize = @intCast(size_big.data[0]);

    // Check call depth
    if (evm.call_stack.depth() >= 1024) {
        try evm.stack.push(evm.allocator, BigInt.zero());
        return;
    }

    // Sender balance check (read through the recording helper; no account
    // pointer is held across the map mutations that follow).
    const sender_bal = try evm.loadBalance(evm.current_address);
    if (sender_bal.lt(value_big)) {
        try evm.stack.push(evm.allocator, BigInt.zero());
        return;
    }

    // Read init_code from memory.
    try evm.memory.ensureCapacity(evm.allocator, offset + size);
    var init_code = try evm.allocator.alloc(u8, size);
    defer evm.allocator.free(init_code);
    for (0..size) |i| {
        init_code[i] = evm.memory.loadByte(offset + i);
    }

    const sender_nonce = try evm.bumpNonce(evm.current_address);
    const new_address = crypto.createAddress(evm.current_address, sender_nonce);
    const ok = try evm.createContract(new_address, init_code, value_big, sender_bal, evm.gas / 64);
    if (!ok) {
        try evm.stack.push(evm.allocator, BigInt.zero());
        return;
    }

    // Push new address to stack
    var addr_bytes: [32]u8 = [_]u8{0} ** 32;
    @memcpy(addr_bytes[12..32], &new_address);
    const result = BigInt.fromBytes(addr_bytes);
    try evm.stack.push(evm.allocator, result);
}
