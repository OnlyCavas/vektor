const std = @import("std");
const builtin = @import("builtin");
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
const VektorBuild = @import("vektor").core_utils.VektorBuild;

const log = std.log.scoped(.generate);
pub const vektorConfig: []const u8 = "vektor.janet";

/// @flags
pub const Options = struct {
    _arena: ?ArenaAllocator = null,

    /// @description vektor janet configuration.
    /// @short c
    config: []const u8 = if (builtin.mode == .debug) "examples/" ++ vektorConfig else vektorConfig,

    fn deinit(self: *Options) void {
        if (self._arena) |arena|
            arena.deinit();

        self.* = undefined;
    }
};

/// @vektor Regenerate CLI bindings and the config profile.
/// @example vektor generate
/// @example vektor generate --config ./src/commands --dry-run
pub fn run(ctx: *const Ctx, parser: *Parser) !u8 {
    var cfg: Options = .{};
    defer cfg.deinit();

    var arena: std.heap.ArenaAllocator = .init(ctx.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    try parser.parseArguments(Options, ctx.allocator, &cfg);

    var vektor_build: VektorBuild = try .create(ctx.io, allocator);
    defer vektor_build.deinit();

    try create_profile(ctx.io, allocator, cfg.config, vektor_build.path);

    return 0;
}

pub fn create_profile(io: std.Io, allocator: Allocator, config_path: []const u8, output_path: []const u8) !void {
    const cwd = std.Io.Dir.cwd();

    const src_raw = try cwd.readFileAlloc(io, config_path, allocator, .limited(1 << 20));
    const src = try allocator.allocSentinel(u8, src_raw.len, 0);
    @memcpy(src, src_raw);

    const cfg = try allocator.allocSentinel(u8, config_path.len, 0);
    @memcpy(cfg, config_path);

    var lang_runtime: LangRuntime = try .init();
    defer lang_runtime.deinit();

    const result = try lang_runtime.eval(src, cfg);
    const config = try lang.toZig(allocator, result);

    const profile_path = try std.fs.path.join(allocator, &.{ output_path, "profile.zig" });
    try emit.writeProfile(allocator, io, config, profile_path);
}
