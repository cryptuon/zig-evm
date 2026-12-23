// Ethereum secure hexary trie and log commitments for offline state tests.
// All intermediate encodings live in the caller's per-case arena.
const std = @import("std");
const EVM = @import("main.zig").EVM;
const hash = @import("crypto.zig").keccak256;
const Arena = std.mem.Allocator;
const Bytes = []const u8;
const Buffer = std.ArrayList(u8);

fn rlp(a: Arena, data: Bytes, list: bool) !Bytes {
    if (!list and data.len == 1 and data[0] < 128) return a.dupe(u8, data);
    const base: u8 = if (list) 0xc0 else 0x80;
    var prefix: [9]u8 = undefined;
    var start: usize = 8;
    if (data.len <= 55) {
        prefix[start] = base + @as(u8, @intCast(data.len));
    } else {
        var len = data.len;
        while (len != 0) : (len >>= 8) {
            prefix[start] = @truncate(len);
            start -= 1;
        }
        prefix[start] = base + 55 + @as(u8, @intCast(8 - start));
    }
    return std.mem.concat(a, u8, &.{ prefix[start..], data });
}

fn integer(a: Arena, word: Bytes) !Bytes {
    return rlp(a, std.mem.trimStart(u8, word, &.{0}), false);
}

const Entry = struct {
    key: [32]u8,
    value: Bytes,

    fn less(_: void, x: Entry, y: Entry) bool {
        return std.mem.lessThan(u8, &x.key, &y.key);
    }

    fn digit(self: Entry, pos: usize) u8 {
        const byte = self.key[pos / 2];
        return if (pos % 2 == 0) byte >> 4 else byte & 15;
    }
};

fn child(a: Arena, entries: []const Entry, depth: usize) !Bytes {
    const encoded = try node(a, entries, depth);
    return if (encoded.len < 32) encoded else rlp(a, &hash(encoded), false);
}

fn node(a: Arena, entries: []const Entry, depth: usize) std.mem.Allocator.Error!Bytes {
    const first = entries[0];
    const leaf = entries.len == 1;
    var end = depth;
    while (end < 64 and first.digit(end) == entries[entries.len - 1].digit(end)) end += 1;

    var body: Buffer = .empty;
    if (leaf or end > depth) {
        // Hex-prefix encoding packs the leaf and odd-length flags above the path.
        var path = [_]u8{0} ** 33;
        const odd = (end - depth) % 2;
        path[0] = if (leaf) 0x20 else 0;
        if (odd == 1) path[0] |= 0x10 | first.digit(depth);
        const size = 1 + (end - depth) / 2;
        for (path[1..size], 0..) |*byte, i| {
            const pos = depth + odd + 2 * i;
            byte.* = first.digit(pos) << 4 | first.digit(pos + 1);
        }
        try body.appendSlice(a, try rlp(a, path[0..size], false));
        try body.appendSlice(a, if (leaf) try rlp(a, first.value, false) else try child(a, entries, end));
    } else {
        var offset: usize = 0;
        for (0..16) |digit| {
            const start = offset;
            while (offset < entries.len and entries[offset].digit(depth) == digit) offset += 1;
            if (start == offset) try body.append(a, 0x80) else try body.appendSlice(a, try child(a, entries[start..offset], depth + 1));
        }
        try body.append(a, 0x80); // fixed-size keys never terminate at a branch
    }
    return rlp(a, body.items, true);
}

fn root(a: Arena, entries: []Entry) ![32]u8 {
    if (entries.len == 0) return hash(&.{0x80});
    std.mem.sort(Entry, entries, {}, Entry.less);
    return hash(try node(a, entries, 0));
}

pub fn state(a: Arena, evm: *EVM) ![32]u8 {
    var accounts: std.ArrayList(Entry) = .empty;
    var it = evm.accounts.iterator();
    while (it.next()) |item| {
        const account = item.value_ptr;
        var storage: std.ArrayList(Entry) = .empty;
        var slots = account.storage.iterator();
        while (slots.next()) |slot| {
            if (slot.value_ptr.isZero()) continue;
            try storage.append(a, .{
                .key = hash(&slot.key_ptr.toBytes()),
                .value = try integer(a, &slot.value_ptr.toBytes()),
            });
        }
        var nonce: [8]u8 = undefined;
        std.mem.writeInt(u64, &nonce, account.nonce, .big);
        const fields = try std.mem.concat(a, u8, &.{
            try integer(a, &nonce),
            try integer(a, &account.balance.toBytes()),
            try rlp(a, &try root(a, storage.items), false),
            try rlp(a, &hash(account.code), false),
        });
        try accounts.append(a, .{ .key = hash(item.key_ptr), .value = try rlp(a, fields, true) });
    }
    return root(a, accounts.items);
}

pub fn logs(a: Arena, evm: *EVM) ![32]u8 {
    var all: Buffer = .empty;
    for (evm.logs.items) |log| {
        var topics: Buffer = .empty;
        for (log.topics.items) |topic| try topics.appendSlice(a, try rlp(a, &topic, false));
        const fields = try std.mem.concat(a, u8, &.{
            try rlp(a, &log.address, false),
            try rlp(a, topics.items, true),
            try rlp(a, log.data, false),
        });
        try all.appendSlice(a, try rlp(a, fields, true));
    }
    return hash(try rlp(a, all.items, true));
}
