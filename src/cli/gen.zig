const std = @import("std");
const cli = @import("cli");

const emit = @import("vektor").emit;
const ziggen = @import("vektor").ziggen;
const lang = @import("vektor").lang;

const LangRuntime = lang.Runtime;
const ZigValue = ziggen.ZigValue;
const ArenaAllocator = std.heap.ArenaAllocator;

const Ctx = cli.Ctx;
const Allocator = std.mem.Allocator;
const Parser = cli.Parser;

const log = std.log.scoped(.gen);

/// @flags
pub const Options = struct {
    _arena: ?ArenaAllocator = null,

    /// @description Where to write generated files.
    /// @short o
    output: ?u32 = null,

    fn deinit(self: *Options) void {
        if (self._arena) |arena|
            arena.deinit();

        self.* = undefined;
    }
};

/// @vektor Generate config and CLI bindings from your command modules.
/// @example vektor gen
/// @example vektor gen --config ./src/commands --dry-run
pub fn run(ctx: *const Ctx, parser: *Parser) !u8 {
    var cfg: Options = .{};
    defer cfg.deinit();

    var arena: std.heap.ArenaAllocator = .init(ctx.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    try parser.parseArguments(Options, ctx.allocator, &cfg);

    const cwd = std.Io.Dir.cwd();
    const src = try cwd.readFileAlloc(ctx.io, "config.janet", allocator, .limited(1 << 20));

    var lang_runtime: LangRuntime = try .init();
    defer lang_runtime.deinit();

    const result = try lang_runtime.eval(src, "config.janet");
    const config = try lang.toZig(allocator, result);

    try emit.writeProfile(ctx.allocator, ctx.io, config, "./src/core/profile.zig");

    return 0;
}
