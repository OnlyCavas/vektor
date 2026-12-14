const std = @import("std");
const builtin = @import("builtin");

const cli = @import("cli");
const gen = cli.generate;
const core_utils = @import("vektor").core_utils;

const ArenaAllocator = std.heap.ArenaAllocator;

const Ctx = cli.Ctx;
const Allocator = std.mem.Allocator;
const Parser = cli.Parser;
const Toolchain = @import("vektor").Toolchain;
const IsoBuilder = @import("vektor").IsoBuilder;
const VektorBuild = core_utils.VektorBuild;

const log = std.log.scoped(.build);
const release_dir = "vektor-release";

/// @flags
pub const Options = struct {
    _arena: ?ArenaAllocator = null,

    /// @description vektor janet configuration.
    /// @short c
    config: []const u8 = if (builtin.mode == .debug) "examples/" ++ gen.vektorConfig else gen.vektorConfig,

    /// @description vektor janet configuration.
    /// @short c
    keep: bool = false,

    fn deinit(self: *Options) void {
        if (self._arena) |arena|
            arena.deinit();

        self.* = undefined;
    }
};

/// @vektor Compile the vektor-install binary from your Janet config.
/// @example vektor build
/// @example vektor build --config vektor.janet
pub fn run(ctx: *const Ctx, parser: *Parser) !u8 {
    var cfg: Options = .{};
    defer cfg.deinit();

    var arena: std.heap.ArenaAllocator = .init(ctx.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    try parser.parseArguments(Options, ctx.allocator, &cfg);

    var vektor_build: VektorBuild = try .create(ctx.io, allocator);
    defer if (cfg.keep) vektor_build.deinit() else vektor_build.destroy();

    try gen.create_profile(ctx.io, allocator, cfg.config, vektor_build.path);

    const toolchain: Toolchain = try .ensure(ctx.io, allocator, ctx.environ_map);
    const cwd_abs = try std.process.currentPathAlloc(ctx.io, allocator);
    const out_dir = try std.fs.path.join(allocator, &.{ cwd_abs, release_dir });

    // compile vektor-install
    try core_utils.run(ctx.io, ctx.environ_map, vektor_build.path, &.{
        toolchain.zig,
        "build",
        "--prefix",
        out_dir,
        "-Doptimize=ReleaseSafe",
    }, error.BuildFailed);

    const overlay = try IsoBuilder.overlay_dir(ctx.io, allocator, vektor_build.path);

    const vektor_install = try std.fs.path.join(allocator, &.{ out_dir, "bin", "vektor-install" });
    const vektor_dest = try std.fs.path.join(allocator, &.{ overlay, "usr", "local", "bin", "vektor-install" });

    // install vektor-install
    try core_utils.run(ctx.io, ctx.environ_map, cwd_abs, &.{
        "install", "-Dm755", vektor_install, vektor_dest,
    }, error.StageFailed);

    // generate iso
    const iso: IsoBuilder = .{
        .out_path = out_dir,
    };

    _ = try iso.build(ctx.io, allocator, ctx.environ_map, toolchain, overlay);
    return 0;
}
