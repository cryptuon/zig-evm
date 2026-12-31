// File: src/opcodes/jumpdest.zig

const std = @import("std");
const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;
const BigInt = @import("../bigint.zig").BigInt;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.JUMPDEST),
        .impl = OpcodeImpl{
            .execute = execute,
        },
    };
}

fn execute(evm: *EVM) !void {
    // JUMPDEST is a no-op instruction that marks valid jump destinations
    // It consumes no stack items and produces no effects
    _ = evm; // Suppress unused parameter warning
}

/// Whether `dest` is a valid jump destination in `code`: a JUMPDEST byte that
/// is an instruction, not part of a PUSH1..PUSH32 immediate. Destinations
/// that do not fit in the code (including any with high bits set) are invalid.
pub fn isValidJumpDest(code: []const u8, dest: BigInt) bool {
    if (!dest.fitsInU64() or dest.data[0] >= code.len) return false;
    const target: usize = @intCast(dest.data[0]);
    var pc: usize = 0;
    while (pc < target) {
        const op = code[pc];
        // PUSH1 (0x60) .. PUSH32 (0x7f) are followed by 1..32 data bytes.
        pc += if (op >= 0x60 and op <= 0x7f) @as(usize, op - 0x5f) + 1 else 1;
    }
    return pc == target and code[target] == 0x5b;
}
