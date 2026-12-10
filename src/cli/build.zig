const std = @import("std");
const builtin = @import("builtin");
const cli = @import("cli");

const lua = @import("vektor").lua;
const schema = @import("vektor").schema;
const core_utils = @import("vektor").core_utils;

const LuaState = lua.State;
const SystemConfig = schema.SystemConfig;
const ConfigValidator = schema.ConfigValidator;
const ArenaAllocator = std.heap.ArenaAllocator;

const InstallConfig = schema.InstallConfig;

const Allocator = std.mem.Allocator;
const Ctx = cli.Ctx;
const Parser = cli.Parser;

const log = std.log.scoped(.build);

/// @flags
pub const Options = struct {
    _arena: ?ArenaAllocator = null,

    /// @description Lua vektor configuration, vektor.lua is loaded by default
    config: []const u8 = if (builtin.mode == .Debug) "examples/vektor.lua" else "vektor.lua",

    fn deinit(self: *Options) void {
        if (self._arena) |arena|
            arena.deinit();

        self.* = undefined;
    }
};

fn createCfg(io: std.Io, allocator: Allocator, config_path: []const u8, config: *InstallConfig) !void {
    const MAX_FILE_SIZE: u32 = 2 * 1024 * 1024;

    var state = try LuaState.init(allocator);
    defer state.deinit(allocator);

    try state.register(InstallConfig, config);

    const cwd = std.Io.Dir.cwd();
    const config_file = try cwd.readFileAlloc(io, config_path, allocator, .limited(MAX_FILE_SIZE));

    state.load(config_file) catch |err| {
        const msg_err = state.last_error orelse return err;

        log.err("{s}", .{msg_err});
    };

    try state.finalize(InstallConfig, config);

    var validator: ConfigValidator = .init();
    defer validator.deinit(allocator);

    validator.validate(allocator, InstallConfig, config.*) catch |err| {
        for (validator.diagnostics.items) |diag| {
            log.warn("{s} - {s}\n", .{ diag.key, diag.message });
        }

        log.err("validation err: {}", .{err});
    };
}

/// @vektor currently only for testing purpuses
pub fn run(ctx: *const Ctx, parser: *Parser) !u8 {
    const io = ctx.io;

    var arena: std.heap.ArenaAllocator = .init(ctx.allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var cfg: Options = .{};
    defer cfg.deinit();

    try parser.parseArguments(Options, ctx.allocator, &cfg);

    var system_config = schema.defaultInit(InstallConfig);
    createCfg(io, allocator, cfg.config, &system_config) catch return 1;

    var vektor_build: core_utils.VektorBuild = .init(io);
    defer vektor_build.deinit();

    try vektor_build.createOrOpen();

    // std.log.debug("{f}", .{std.json.fmt(system_config, .{ .whitespace = .indent_2 })});

    // try createVektorBuildDir(allocator, io);

    // gen cli logic
    //
    //   create .vektor-build
    //   output embbeded core into .vektor-build
    //   output zig configuration to .vektor-build
    //
    // spawn a zig-exe and compile .vektor-build content

    return 0;
}
