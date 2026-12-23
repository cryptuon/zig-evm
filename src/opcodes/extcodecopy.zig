// File: src/opcodes/extcodecopy.zig
// EXTCODECOPY (0x3c): Copy an account's code to memory
// Stack: address, destOffset, offset, size -> (none)
// Copies 'size' bytes of code from account at 'address' to memory

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../main.zig").BigInt;
const StateKey = @import("../main.zig").StateKey;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.EXTCODECOPY),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    const addr_big = evm.stack.pop() orelse return error.StackUnderflow;
    const dest_offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const code_offset_big = evm.stack.pop() orelse return error.StackUnderflow;
    const size_big = evm.stack.pop() orelse return error.StackUnderflow;

    // Convert address
    const addr_bytes = addr_big.toBytes();
    var address: [20]u8 = undefined;
    @memcpy(&address, addr_bytes[12..32]);

    // EIP-2929 account access (2600 cold / 100 warm) + record the code read.
    const cold = try evm.accessAccount(address);
    try evm.consumeGas(if (cold) EVM.COLD_ACCOUNT_ACCESS_COST else EVM.WARM_STORAGE_READ_COST);
    try evm.noteRead(StateKey.codeOf(address));

    const dest = try evm.expandMemory(dest_offset_big, size_big, 3);
    // Get external code
    const ext_code: []const u8 = if (evm.accounts.get(address)) |account|
        account.code
    else
        &[_]u8{};

    const start: usize = if (code_offset_big.fitsInU64())
        @intCast(@min(code_offset_big.data[0], ext_code.len))
    else
        ext_code.len;
    const count = @min(dest.len, ext_code.len - start);
    @memcpy(dest[0..count], ext_code[start..][0..count]);
    @memset(dest[count..], 0);
}
