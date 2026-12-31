// File: src/state_test.zig
//
// Offline replay/conformance harness. Given a JSON state test
//
//   { "pre":  { "<addr>": {balance,nonce,code,storage}, ... },
//     "txs":  [ {from,to,value,data,gas,accessList?}, ... ],
//     "post": { "<addr>": {balance?,nonce?,storage?}, ... } }
//
// it loads the pre-state, runs each transaction through EVM.executeTransaction,
// and checks the resulting accounts against the (partial) expected post-state.
// This is the structure of `geth evm t8n` input/output (alloc + txs -> alloc),
// so expected post-states can be produced by a reference client and replayed
// here with no archive node — the path to real E1 conformance numbers.
//
// Simplifications: the sender is given explicitly as `from` (no secp256k1
// signature recovery), and post checks are partial (only the fields present).

const std = @import("std");
const Allocator = std.mem.Allocator;
const main = @import("main.zig");
const EVM = main.EVM;
const BigInt = main.BigInt;
const Transaction = main.Transaction;

fn strip0x(s: []const u8) []const u8 {
    if (s.len >= 2 and s[0] == '0' and (s[1] == 'x' or s[1] == 'X')) return s[2..];
    return s;
}

fn bigFromHex(s: []const u8) !BigInt {
    const h = strip0x(s);
    if (h.len == 0) return BigInt.zero();
    const v = try std.fmt.parseInt(u256, h, 16);
    return BigInt{ .data = .{
        @truncate(v),
        @truncate(v >> 64),
        @truncate(v >> 128),
        @truncate(v >> 192),
    } };
}

fn addrFromHex(s: []const u8) ![20]u8 {
    const v = try std.fmt.parseInt(u160, strip0x(s), 16);
    var out: [20]u8 = undefined;
    var i: usize = 0;
    while (i < 20) : (i += 1) out[19 - i] = @truncate(v >> @intCast(8 * i));
    return out;
}

fn bytesFromHex(allocator: Allocator, s: []const u8) ![]u8 {
    const h = strip0x(s);
    const out = try allocator.alloc(u8, h.len / 2);
    errdefer allocator.free(out);
    _ = try std.fmt.hexToBytes(out, h);
    return out;
}

fn getStr(obj: std.json.ObjectMap, key: []const u8) ?[]const u8 {
    const v = obj.get(key) orelse return null;
    return switch (v) {
        .string => |s| s,
        else => null,
    };
}

fn parseAccessList(arena: Allocator, value: std.json.Value) ![]const main.AccessListEntry {
    if (value != .array) return error.InvalidAccessList;
    const entries = try arena.alloc(main.AccessListEntry, value.array.items.len);
    for (entries, value.array.items) |*entry, item| {
        if (item != .object) return error.InvalidAccessList;
        const address = getStr(item.object, "address") orelse return error.InvalidAccessList;
        const keys = item.object.get("storageKeys") orelse return error.InvalidAccessList;
        if (keys != .array) return error.InvalidAccessList;
        const slots = try arena.alloc(BigInt, keys.array.items.len);
        for (slots, keys.array.items) |*slot, key| {
            if (key != .string) return error.InvalidAccessList;
            slot.* = try bigFromHex(key.string);
        }
        entry.* = .{ .address = try addrFromHex(address), .storage_keys = slots };
    }
    return entries;
}

pub const Result = struct {
    gas: u64 = 0,
    checks: usize = 0,
    mismatches: usize = 0,
};

/// Run a state test against a fresh EVM and check the post-state. Mismatch
/// diagnostics are printed via std.debug.print.
pub fn run(allocator: Allocator, json_bytes: []const u8) !Result {
    var parsed = try std.json.parseFromSlice(std.json.Value, allocator, json_bytes, .{});
    defer parsed.deinit();
    const root = parsed.value.object;

    const evm = try EVM.init(allocator);
    defer evm.deinit();

    try loadPre(allocator, evm, root);
    return replay(allocator, evm, root);
}

fn loadPre(allocator: Allocator, evm: *EVM, root: std.json.ObjectMap) !void {
    // --- load pre-state ---
    if (root.get("pre")) |pre_v| {
        var it = pre_v.object.iterator();
        while (it.next()) |entry| {
            const addr = try addrFromHex(entry.key_ptr.*);
            const acct = entry.value_ptr.*.object;
            var storage = std.AutoHashMap(BigInt, BigInt).init(allocator);
            if (acct.get("storage")) |st_v| {
                var sit = st_v.object.iterator();
                while (sit.next()) |se| {
                    try storage.put(try bigFromHex(se.key_ptr.*), try bigFromHex(se.value_ptr.*.string));
                }
            }
            const code: []const u8 = if (getStr(acct, "code")) |c| try bytesFromHex(allocator, c) else &[_]u8{};
            try evm.accounts.put(addr, .{
                .balance = if (getStr(acct, "balance")) |b| try bigFromHex(b) else BigInt.zero(),
                .nonce = if (getStr(acct, "nonce")) |n| @intCast((try bigFromHex(n)).data[0]) else 0,
                .code = code,
                .storage = storage,
            });
        }
    }
}

fn replay(allocator: Allocator, evm: *EVM, root: std.json.ObjectMap) !Result {
    var result = Result{};
    // --- run transactions ---
    if (root.get("txs")) |txs_v| {
        for (txs_v.array.items) |tx_v| {
            const t = tx_v.object;
            const from = try addrFromHex(getStr(t, "from").?);
            const to: ?[20]u8 = if (getStr(t, "to")) |s|
                (if (strip0x(s).len == 0) null else try addrFromHex(s))
            else
                null;
            const data: []const u8 = if (getStr(t, "data")) |d| try bytesFromHex(allocator, d) else &[_]u8{};
            defer if (data.len > 0) allocator.free(data);
            const gas: u64 = if (getStr(t, "gas")) |g| @intCast((try bigFromHex(g)).data[0]) else 1_000_000;
            var arena = std.heap.ArenaAllocator.init(allocator);
            defer arena.deinit();
            const tx = Transaction{
                .access_list = if (t.get("accessList")) |list| try parseAccessList(arena.allocator(), list) else &.{},
                .from = from,
                .to = to,
                .value = if (getStr(t, "value")) |v| try bigFromHex(v) else BigInt.zero(),
                .data = data,
                .gas_limit = gas,
                .gas_price = BigInt.init(1),
            };
            _ = evm.executeTransaction(tx) catch {}; // a failed/reverted tx still leaves committed state
            result.gas += evm.gas_used;
        }
    }

    // --- check post-state ---
    if (root.get("post")) |post_v| {
        var it = post_v.object.iterator();
        while (it.next()) |entry| {
            const addr = try addrFromHex(entry.key_ptr.*);
            const want = entry.value_ptr.*.object;
            const got = evm.accounts.getPtr(addr);

            if (getStr(want, "balance")) |b| {
                result.checks += 1;
                const expected = try bigFromHex(b);
                const actual = if (got) |g| g.balance else BigInt.zero();
                if (!actual.eq(expected)) {
                    result.mismatches += 1;
                    std.debug.print("  balance mismatch @ {s}\n", .{entry.key_ptr.*});
                }
            }
            if (getStr(want, "nonce")) |n| {
                result.checks += 1;
                const expected: u64 = @intCast((try bigFromHex(n)).data[0]);
                const actual: u64 = if (got) |g| g.nonce else 0;
                if (actual != expected) {
                    result.mismatches += 1;
                    std.debug.print("  nonce mismatch @ {s}: want {d} got {d}\n", .{ entry.key_ptr.*, expected, actual });
                }
            }
            if (want.get("storage")) |st_v| {
                var sit = st_v.object.iterator();
                while (sit.next()) |se| {
                    result.checks += 1;
                    const slot = try bigFromHex(se.key_ptr.*);
                    const expected = try bigFromHex(se.value_ptr.*.string);
                    const actual = if (got) |g| (g.storage.get(slot) orelse BigInt.zero()) else BigInt.zero();
                    if (!actual.eq(expected)) {
                        result.mismatches += 1;
                        std.debug.print("  storage[{s}] mismatch @ {s}\n", .{ se.key_ptr.*, entry.key_ptr.* });
                    }
                }
            }
        }
    }
    return result;
}

const roots = @import("state_test_roots.zig");
const Indexes = struct { data: usize, gas: usize, value: usize };
const Post = struct {
    indexes: Indexes,
    hash: []const u8,
    logs: ?[]const u8 = null,
    expectException: ?[]const u8 = null,
};
const OfficialTx = struct {
    sender: []const u8,
    to: []const u8,
    data: []const []const u8,
    gasLimit: []const []const u8,
    value: []const []const u8,
    gasPrice: ?[]const u8 = null,
    maxFeePerGas: ?[]const u8 = null,
    maxPriorityFeePerGas: []const u8 = "0",
    // Official fixtures index access lists by the data index.
    accessLists: ?[]const std.json.Value = null,
};

fn runIndexed(a: Allocator, evm: *EVM, unit: std.json.ObjectMap, idx: Indexes) !?[]const u8 {
    const tx = try std.json.parseFromValueLeaky(OfficialTx, a, unit.get("transaction") orelse return error.MissingTransaction, .{ .ignore_unknown_fields = true });
    if (idx.data >= tx.data.len or idx.gas >= tx.gasLimit.len or idx.value >= tx.value.len) return error.InvalidIndexes;
    evm.base_fee = BigInt.zero();
    if (unit.get("env")) |env| {
        const e = env.object;
        if (getStr(e, "currentCoinbase")) |v| evm.coinbase = try addrFromHex(v);
        if (getStr(e, "currentNumber")) |v| evm.block_number = try std.fmt.parseInt(u64, strip0x(v), 16);
        if (getStr(e, "currentTimestamp")) |v| evm.block_timestamp = try std.fmt.parseInt(u64, strip0x(v), 16);
        if (getStr(e, "currentGasLimit")) |v| evm.block_gas_limit = try std.fmt.parseInt(u64, strip0x(v), 16);
        if (getStr(e, "currentBaseFee")) |v| evm.base_fee = try bigFromHex(v);
        if (getStr(e, "currentRandom") orelse getStr(e, "currentDifficulty")) |v| evm.block_difficulty = try bigFromHex(v);
    }
    evm.gas_price = try bigFromHex(tx.gasPrice orelse tx.maxFeePerGas orelse "0");
    if (tx.maxFeePerGas != null) {
        const price = evm.base_fee.add(try bigFromHex(tx.maxPriorityFeePerGas));
        if (price.lt(evm.gas_price)) evm.gas_price = price;
    }
    const access_list: []const main.AccessListEntry = if (tx.accessLists) |lists| blk: {
        if (idx.data >= lists.len) return error.InvalidIndexes;
        break :blk if (lists[idx.data] == .null) &.{} else try parseAccessList(a, lists[idx.data]);
    } else &.{};
    _ = evm.executeTransaction(.{
        .from = try addrFromHex(tx.sender),
        .to = if (strip0x(tx.to).len == 0) null else try addrFromHex(tx.to),
        .value = try bigFromHex(tx.value[idx.value]),
        .data = try bytesFromHex(a, tx.data[idx.data]),
        .gas_limit = try std.fmt.parseInt(u64, strip0x(tx.gasLimit[idx.gas]), 16),
        .gas_price = evm.gas_price,
        .access_list = access_list,
    }) catch |err| return @errorName(err);
    return null;
}

fn outcome(allocator: Allocator, writer: *std.Io.Writer, name: []const u8, fork: []const u8, unit: std.json.ObjectMap, post: ?Post) !bool {
    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();
    const a = arena.allocator();
    const evm = try EVM.init(a);
    defer evm.deinit();
    try loadPre(a, evm, unit);
    var failure: ?[]const u8 = null;
    var gas: u64 = 0;
    if (post) |p| {
        failure = try runIndexed(a, evm, unit, p.indexes);
        gas = evm.gas_used;
    } else {
        const result = try replay(a, evm, unit);
        gas = result.gas;
        if (result.mismatches != 0) failure = "post-state mismatch";
    }
    const state = "0x" ++ std.fmt.bytesToHex(try roots.state(a, evm), .lower);
    const logs = "0x" ++ std.fmt.bytesToHex(try roots.logs(a, evm), .lower);
    if (post) |p| {
        if (p.expectException != null) {
            failure = if (failure == null) "expected transaction exception" else null;
        } else if (failure == null) {
            if (!std.ascii.eqlIgnoreCase(p.hash, state)) failure = "state root mismatch";
            if (p.logs) |expected| {
                if (!std.ascii.eqlIgnoreCase(expected, logs)) failure = "logs hash mismatch";
            }
        }
    }
    const idx = if (post) |p| p.indexes else Indexes{ .data = 0, .gas = 0, .value = 0 };
    try std.json.Stringify.value(.{
        .name = name,
        .fork = fork,
        .pass = failure == null,
        .stateRoot = state[0..],
        .gasUsed = gas,
        .logsHash = logs[0..],
        .@"error" = failure,
        .d = idx.data,
        .g = idx.gas,
        .v = idx.value,
    }, .{}, writer);
    try writer.writeByte('\n');
    return failure == null;
}

pub fn writeOutcomes(allocator: Allocator, bytes: []const u8, writer: *std.Io.Writer) !bool {
    var parsed = try std.json.parseFromSlice(std.json.Value, allocator, bytes, .{});
    defer parsed.deinit();
    if (parsed.value != .object) return error.InvalidFixture;
    const root = parsed.value.object;
    if (root.contains("txs")) return outcome(allocator, writer, getStr(root, "name") orelse "state-test", getStr(root, "fork") orelse "default", root, null);

    var passed = true;
    var found = false;
    var units = root.iterator();
    while (units.next()) |entry| {
        if (entry.value_ptr.* != .object) return error.InvalidFixture;
        const unit = entry.value_ptr.object;
        const post = unit.get("post") orelse return error.MissingPost;
        if (post != .object) return error.InvalidPost;
        var forks = post.object.iterator();
        while (forks.next()) |fork| {
            if (fork.value_ptr.* != .array) return error.InvalidPost;
            for (fork.value_ptr.array.items) |item| {
                const p = try std.json.parseFromValueLeaky(Post, parsed.arena.allocator(), item, .{ .ignore_unknown_fields = true });
                if (!try outcome(allocator, writer, entry.key_ptr.*, fork.key_ptr.*, unit, p)) passed = false;
                found = true;
            }
        }
    }
    if (!found) return error.NoCases;
    return passed;
}

// ============================================================
// Tests
// ============================================================

const testing = std.testing;

// A counter contract (storage[0] += 1 per call) at 0xC0..C0, called once by
// Alice after she sends 1000 wei to Bob.
const fixture =
    \\{
    \\  "pre": {
    \\    "0xa1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1": {"balance":"0xf4240","nonce":"0x0"},
    \\    "0xc0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0": {"balance":"0x0","code":"0x6000546001016000556000"}
    \\  },
    \\  "txs": [
    \\    {"from":"0xa1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1","to":"0xb0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0","value":"0x3e8","gas":"0x186a0"},
    \\    {"from":"0xa1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1","to":"0xc0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0","gas":"0x30d40"}
    \\  ],
    \\  "post": {
    \\    "0xb0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0": {"balance":"0x3e8"},
    \\    "0xa1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1": {"nonce":"0x2"},
    \\    "0xc0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0c0": {"storage":{"0x0":"0x1"}}
    \\  }
    \\}
;

test "state_test: fixture replays with no mismatches" {
    const res = try run(testing.allocator, fixture);
    try testing.expect(res.checks >= 3);
    try testing.expectEqual(@as(usize, 0), res.mismatches);
}

const fixture_bad =
    \\{
    \\  "pre": { "0xa1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1": {"balance":"0xf4240"} },
    \\  "txs": [ {"from":"0xa1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1a1","to":"0xb0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0","value":"0x3e8","gas":"0x186a0"} ],
    \\  "post": { "0xb0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0": {"balance":"0x999"} }
    \\}
;

test "state_test: a wrong expectation is reported as a mismatch" {
    const res = try run(testing.allocator, fixture_bad);
    try testing.expectEqual(@as(usize, 1), res.mismatches);
}

test "state_test: accessList charges both address and storage key before nonce bump" {
    // One gas below 25,300, then exactly enough for the same list.
    const res = try run(testing.allocator,
        \\{
        \\  "pre": {"0xaa": {"nonce":"0x0"}},
        \\  "txs": [{"from":"0xaa","to":"0xbb","gas":"0x62d3",
        \\           "accessList":[{"address":"0xbb","storageKeys":["0x05"]}]},
        \\          {"from":"0xaa","to":"0xbb","gas":"0x62d4",
        \\           "accessList":[{"address":"0xbb","storageKeys":["0x05"]}]}],
        \\  "post": {"0xaa": {"nonce":"0x1"}}
        \\}
    );
    try testing.expectEqual(0, res.mismatches);
}

test "JSON outcomes replay each indexed transaction from fresh pre-state" {
    const input =
        \\{"transfer":{"pre":{"01":{"balance":"0x10"}},"transaction":{
        \\"sender":"01","to":"02","gasLimit":["0x7530"],"data":["0x"],"value":["0x01","0x02"]},
        \\"post":{"Cancun":[{"indexes":{"data":0,"gas":0,"value":1},"hash":"0x00"},
        \\{"indexes":{"data":0,"gas":0,"value":0},"hash":"0x00"}]}}}
    ;
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    try testing.expect(!try writeOutcomes(testing.allocator, input, &output.writer));
    var lines = std.mem.tokenizeScalar(u8, output.written(), '\n');
    const first = try std.json.parseFromSlice(std.json.Value, testing.allocator, lines.next().?, .{});
    defer first.deinit();
    const row = first.value.object;
    try testing.expectEqualStrings("transfer", getStr(row, "name").?);
    try testing.expectEqualStrings("Cancun", getStr(row, "fork").?);
    try testing.expectEqual(21000, row.get("gasUsed").?.integer);
    try testing.expectEqualStrings("0x1dcc4de8dec75d7aab85b567b6ccd41ad312451b948a7413f0a142fd40d49347", getStr(row, "logsHash").?);
    try testing.expect(!row.get("pass").?.bool);
    try testing.expect(std.mem.indexOf(u8, lines.next().?, getStr(row, "stateRoot").?) == null);
    try testing.expect(lines.next() == null);
}

// Reference commitments from revme v120 for SSTORE(0, 1) followed by LOG1.
test "state_test: JSON commitments match revme for nonempty storage and logs" {
    const input =
        \\{"example":{"pre":{
        \\"1000000000000000000000000000000000000000":{"balance":"0x1f4","code":"0x6001600055600160006000a100"},
        \\"a94f5374fce5edbc8e2a8697c15331677e6ebf0b":{"balance":"0x3635c9adc5dea00000"}},
        \\"transaction":{"sender":"a94f5374fce5edbc8e2a8697c15331677e6ebf0b",
        \\"to":"1000000000000000000000000000000000000000","gasLimit":["0x5f5e100"],"data":["0x"],"value":["0x00"]},
        \\"post":{"Cancun":[{"indexes":{"data":0,"gas":0,"value":0},
        \\"hash":"0x78245756b9185607e93c3857f62bc8b76ba9fb78a39dce2d45f6ab48aaca7f51",
        \\"logs":"0x0b15e23803e6376253d770434f613541d0181706ad59d534cb7d02cc94bc7a6a"}]}}}
    ;
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    try testing.expect(try writeOutcomes(testing.allocator, input, &output.writer));
}

test "JSON outcomes charge the indexed access list" {
    const input =
        \\{"al":{"pre":{"01":{"balance":"0x10"}},"transaction":{
        \\"sender":"01","to":"02","gasLimit":["0x7530"],"data":["0x","0x"],"value":["0x00"],
        \\"accessLists":[[],[{"address":"0x03","storageKeys":["0x05"]}]]},
        \\"post":{"Cancun":[{"indexes":{"data":1,"gas":0,"value":0},"hash":"0x00"}]}}}
    ;
    var output = std.Io.Writer.Allocating.init(testing.allocator);
    defer output.deinit();
    _ = try writeOutcomes(testing.allocator, input, &output.writer);
    const row = try std.json.parseFromSlice(std.json.Value, testing.allocator, std.mem.trimEnd(u8, output.written(), "\n"), .{});
    defer row.deinit();
    try testing.expectEqual(21_000 + 2_400 + 1_900, row.value.object.get("gasUsed").?.integer);
}
