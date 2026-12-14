const std = @import("std");

const cli = @import("cli");
const lang = @import("vektor").lang;
const gen = cli.generate;

const LangRuntime = lang.Runtime;
const ArenaAllocator = std.heap.ArenaAllocator;

const Ctx = cli.Ctx;
const Allocator = std.mem.Allocator;
const Parser = cli.Parser;

const log = std.log.scoped(.fmt);

/// @flags
pub const Options = struct {
    _arena: ?ArenaAllocator = null,

    fn deinit(self: *Options) void {
        if (self._arena) |arena|
            arena.deinit();

        self.* = undefined;
    }
};

/// @vektor Format a Janet config file in place.
/// @example vektor fmt
pub fn run(ctx: *const Ctx, parser: *Parser) !u8 {
    _ = parser;

    var arena: std.heap.ArenaAllocator = .init(ctx.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    const cwd = std.Io.Dir.cwd();
    const src = try cwd.readFileAlloc(ctx.io, gen.vektorConfig, allocator, .limited(1 << 20));

    var lang_runtime: LangRuntime = try .init();
    defer lang_runtime.deinit();

    const formatted = try lang_runtime.format(allocator, src);

    if (formatted.len == 0 and src.len != 0) {
        std.log.err("formatter returned empty output, refusing to overwrite " ++ gen.vektorConfig, .{});
        return 1;
    }

    if (std.mem.eql(u8, src, formatted)) return 0;
    try cwd.writeFile(ctx.io, .{ .sub_path = gen.vektorConfig, .data = formatted });

    return 0;
}
