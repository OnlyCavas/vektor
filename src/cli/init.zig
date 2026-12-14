const std = @import("std");

const cli = @import("cli");
const emit = @import("vektor").emit;
const gen = cli.generate;

const ArenaAllocator = std.heap.ArenaAllocator;

const Ctx = cli.Ctx;
const Allocator = std.mem.Allocator;
const Parser = cli.Parser;
const VektorConfig = @import("vektor").VektorConfig;

const log = std.log.scoped(.init);

/// @vektor Create a starter vektor.janet config template.
/// @example vektor init
pub fn run(ctx: *const Ctx, parser: *Parser) !u8 {
    _ = parser;

    var arena: std.heap.ArenaAllocator = .init(ctx.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    try emit.writeConfig(VektorConfig, allocator, ctx.io, gen.vektorConfig);

    return 0;
}
