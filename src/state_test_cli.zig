// CLI: replay a JSON state test and report post-state mismatches.
//   zig build state-test -- testdata/sample_state_test.json
// Exit code is nonzero if any post-state check fails, so it can gate CI.

const std = @import("std");
const state_test = @import("state_test.zig");

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const alloc = gpa.allocator();

    const args = try std.process.argsAlloc(alloc);
    defer std.process.argsFree(alloc, args);
    const json = args.len >= 2 and std.mem.eql(u8, args[1], "--json-outcome");
    const index: usize = if (json) 2 else 1;
    if (args.len != index + 1) {
        std.debug.print("usage: state-test [--json-outcome] <state_test.json>\n", .{});
        return;
    }

    const file = try std.fs.cwd().openFile(args[index], .{});
    defer file.close();
    const bytes = try file.readToEndAlloc(alloc, 256 * 1024 * 1024);
    defer alloc.free(bytes);

    if (json) {
        var buffer: [4096]u8 = undefined;
        var stdout = std.fs.File.stdout().writer(&buffer);
        const passed = try state_test.writeOutcomes(alloc, bytes, &stdout.interface);
        try stdout.interface.flush();
        if (!passed) std.process.exit(1);
        return;
    }

    const res = try state_test.run(alloc, bytes);
    std.debug.print("{s}: {d} checks, {d} mismatches\n", .{ args[1], res.checks, res.mismatches });
    if (res.mismatches > 0) std.process.exit(1);
}
