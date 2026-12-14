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

    /// @description Read source from stdin and write the formatted result to stdout.
    stdin: bool = false,

    fn deinit(self: *Options) void {
        if (self._arena) |arena|
            arena.deinit();

        self.* = undefined;
    }
};

/// @vektor Format a Janet config file in place.
/// @example vektor fmt
/// @example cat diff-config.vektor | vektor fmt --stdin
pub fn run(ctx: *const Ctx, parser: *Parser) !u8 {
    var cfg: Options = .{};
    defer cfg.deinit();

    var arena: std.heap.ArenaAllocator = .init(ctx.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    try parser.parseArguments(Options, ctx.allocator, &cfg);

    const cwd = std.Io.Dir.cwd();
    const src = try cwd.readFileAlloc(ctx.io, gen.vektorConfig, allocator, .limited(1 << 20));

    var lang_runtime: LangRuntime = try .init();
    defer lang_runtime.deinit();

    if (cfg.stdin) return formatStdin(ctx, allocator, &lang_runtime);
    const formatted = try lang_runtime.format(allocator, src);

    if (formatted.len == 0 and src.len != 0) {
        std.log.err("formatter returned empty output, refusing to overwrite " ++ gen.vektorConfig, .{});
        return 1;
    }

    if (std.mem.eql(u8, src, formatted)) return 0;
    try cwd.writeFile(ctx.io, .{ .sub_path = gen.vektorConfig, .data = formatted });

    return 0;
}

fn formatStdin(ctx: *const Ctx, allocator: Allocator, rt: *LangRuntime) !u8 {
    var in_buf: [4096]u8 = undefined;
    var stdin_reader = std.Io.File.stdin().reader(ctx.io, &in_buf);
    const src = try stdin_reader.interface.allocRemaining(allocator, .limited(1 << 20));

    const formatted = try rt.format(allocator, src);

    if (formatted.len == 0 and src.len != 0) {
        log.err("formatter returned empty output", .{});
        return 1;
    }

    var out_buf: [4096]u8 = undefined;
    var stdout_writer = std.Io.File.stdout().writer(ctx.io, &out_buf);
    try stdout_writer.interface.writeAll(formatted);
    try stdout_writer.interface.flush();

    return 0;
}
