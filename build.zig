const std = @import("std");
const builtin = @import("builtin");
const buildpkg = @import("src/build/main.zig");

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const root_mod = b.addModule("vektor", .{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
    });

    const vektor_config = b.createModule(.{
        .root_source_file = b.path("src/core/config.zig"),
        .target = target,
        .optimize = optimize,
    });
    root_mod.addImport("vektor-config", vektor_config);

    const janet: buildpkg.Janet = .init(b, b.graph.host, .ReleaseSafe);
    janet.link(root_mod, b);

    const exe = b.addExecutable(.{
        .name = "vektor",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "vektor", .module = root_mod },
            },
        }),
    });

    const cli = try buildpkg.Cli.init(b, root_mod);
    try cli.addImport(exe);

    const embedded_core = try buildpkg.EmbeddedCore.init(b);
    try embedded_core.addImport(exe, root_mod);

    b.installArtifact(exe);

    const run_step = b.step("run", "Run the app");

    const run_cmd = b.addRunArtifact(exe);
    run_step.dependOn(&run_cmd.step);

    run_cmd.step.dependOn(b.getInstallStep());
    run_cmd.addPassthruArgs();
}
