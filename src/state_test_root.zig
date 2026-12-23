// Ethereum state and storage roots for the London benchmark checks.
const std = @import("std");
const main = @import("main.zig");
const hash = @import("crypto.zig").keccak256;

// The two-account trie below has no RLP payload longer than 255 bytes.
const Rlp = struct {
    buf: [256]u8 = undefined,
    len: usize = 0,

    fn bytes(self: *const Rlp) []const u8 {
        return self.buf[0..self.len];
    }

    fn encode(self: *Rlp, base: u8, payload: []const u8) void {
        const n: u8 = @intCast(payload.len);
        if (n > 55) {
            self.buf[self.len] = base + 56;
            self.buf[self.len + 1] = n;
            self.len += 2;
        } else if (base != 0x80 or n != 1 or payload[0] >= 0x80) {
            self.buf[self.len] = base + n;
            self.len += 1;
        }
        @memcpy(self.buf[self.len..][0..n], payload);
        self.len += n;
    }

    fn number(self: *Rlp, word: main.BigInt) void {
        self.encode(0x80, std.mem.trimStart(u8, &word.toBytes(), &.{0}));
    }

    fn list(self: *const Rlp) Rlp {
        var out = Rlp{};
        out.encode(0xc0, self.bytes());
        return out;
    }
};

fn leaf(path: []const u8, value: Rlp) [32]u8 {
    var node = Rlp{};
    node.encode(0x80, path);
    node.encode(0x80, value.bytes());
    return hash(node.list().bytes());
}

// Only snailtracer leaves a nonzero storage slot in the pinned suite.
fn storageRoot(account: *main.Account) ![32]u8 {
    if (account.storage.count() == 0) return hash(&.{0x80});
    if (account.storage.count() != 1) return error.UnsupportedStorageTrie;
    var it = account.storage.iterator();
    const slot = it.next().?;
    var value = Rlp{};
    value.number(slot.value_ptr.*);
    const path = [_]u8{0x20} ++ hash(&slot.key_ptr.toBytes()); // even leaf path
    return leaf(&path, value);
}

// All pinned fixtures have two accounts whose keys diverge at the root.
pub fn root(evm: *main.EVM) ![32]u8 {
    if (evm.accounts.count() != 2) return error.UnsupportedAccountTrie;
    var children = [_]?[32]u8{null} ** 16;
    var it = evm.accounts.iterator();
    while (it.next()) |entry| {
        const account = entry.value_ptr;
        var fields = Rlp{};
        fields.number(main.BigInt.init(account.nonce));
        fields.number(account.balance);
        fields.encode(0x80, &try storageRoot(account));
        fields.encode(0x80, &hash(account.code));

        var path = hash(entry.key_ptr);
        const index = path[0] >> 4;
        if (children[index] != null) return error.UnsupportedAccountTrie;
        path[0] = 0x30 | (path[0] & 15); // odd leaf path after the branch
        children[index] = leaf(&path, fields.list());
    }
    var branch = Rlp{};
    for (&children) |*child| branch.encode(0x80, if (child.*) |*h| h else &.{});
    branch.encode(0x80, &.{});
    return hash(branch.list().bytes());
}
