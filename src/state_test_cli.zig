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
    if (args.len >= 2 and std.mem.eql(u8, args[1], "--bench")) {
        if (args.len != 4) return error.ExpectedCountAndPath;
        const count = try std.fmt.parseUnsigned(usize, args[2], 10);
        if (count == 0) return error.InvalidCount;
        const samples = try alloc.alloc(u64, count);
        defer alloc.free(samples);
        if (try benchPath(alloc, args[3], samples)) std.process.exit(1);
        return;
    }
    const json = args.len >= 2 and std.mem.eql(u8, args[1], "--json-outcome");
    const index: usize = if (json) 2 else 1;
    if (args.len != index + 1) {
        std.debug.print("usage: state-test [--json-outcome] <state_test.json>\n       state-test --bench N <file.json|directory>\n", .{});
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

fn benchPath(alloc: std.mem.Allocator, path: []const u8, samples: []u64) !bool {
    if ((try std.fs.cwd().statFile(path)).kind != .directory) {
        return benchFile(alloc, path, samples);
    }
    var dir = try std.fs.cwd().openDir(path, .{ .iterate = true });
    defer dir.close();
    var walker = try dir.walk(alloc);
    defer walker.deinit();
    var failed = false;
    var files: usize = 0;
    while (try walker.next()) |entry| {
        if (entry.kind != .file or !std.mem.endsWith(u8, entry.basename, ".json")) continue;
        const full = try std.fs.path.join(alloc, &.{ path, entry.path });
        defer alloc.free(full);
        files += 1;
        const bad = benchFile(alloc, full, samples) catch |err| {
            std.debug.print("{s}: error {s}\n", .{ full, @errorName(err) });
            failed = true;
            continue;
        };
        failed = failed or bad;
    }
    if (files == 0) return error.NoFixtures;
    return failed;
}

fn benchFile(alloc: std.mem.Allocator, path: []const u8, samples: []u64) !bool {
    const bytes = try std.fs.cwd().readFileAlloc(alloc, path, 256 * 1024 * 1024);
    defer alloc.free(bytes);
    return state_test.benchFile(alloc, path, bytes, samples);
}
