const EVM = @import("../main.zig").EVM;
const OpcodeImpl = @import("../main.zig").OpcodeImpl;
const Opcode = @import("../main.zig").Opcode;

pub fn getImpl() struct { code: u8, impl: OpcodeImpl } {
    return .{
        .code = @intFromEnum(Opcode.INVALID),
        .impl = .{ .execute = execute },
    };
}

fn execute(_: *EVM) !void {
    return error.InvalidOpcode;
}
