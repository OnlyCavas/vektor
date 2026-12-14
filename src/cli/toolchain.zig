const std = @import("std");
const builtin = @import("builtin");

const cli = @import("cli");

const ArenaAllocator = std.heap.ArenaAllocator;

const Ctx = cli.Ctx;
const Allocator = std.mem.Allocator;
const Parser = cli.Parser;
const Toolchain = @import("vektor").Toolchain;

const log = std.log.scoped(.toolchain);

/// @flags
pub const Options = struct {
    _arena: ?ArenaAllocator = null,

    fn deinit(self: *Options) void {
        if (self._arena) |arena|
            arena.deinit();

        self.* = undefined;
    }
};

/// @vektor Download and cache the pinned Zig toolchain.
/// @example vektor toolchain
pub fn run(ctx: *const Ctx, parser: *Parser) !u8 {
    _ = parser;

    var arena: std.heap.ArenaAllocator = .init(ctx.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    _ = try Toolchain.ensure(ctx.io, allocator, ctx.environ_map);
    return 0;
}
