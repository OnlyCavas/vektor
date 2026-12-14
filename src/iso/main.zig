const IsoBuilder = @This();

const std = @import("std");
const linux = std.os.linux;
const core_utils = @import("../core.zig");

const root_bashrc = @embedFile("overlay/root/.bashrc");

const Allocator = std.mem.Allocator;
const Toolchain = @import("../toolchain.zig").Toolchain;

pub const Variant = enum { base, gnome, kde, mate, xfce, enlightenment, lxde, lxqt, cinnamon };
pub const Error = error{ SudoFailed, BuildFailed, OwnershipFailed };

arch: []const u8 = "x86_64",
keymap: []const u8 = "pt-latin1",
locale: []const u8 = "en_US.UTF-8",
variant: Variant = .base,
iso_packages: []const []const u8 = &.{ "parted", "neovim", "git", "wpa_supplicant" },
out_path: ?[]const u8 = null,

fn packages(allocator: Allocator, parts: []const []const u8) ![]u8 {
    return std.mem.join(allocator, " ", parts);
}

fn isoName(self: *const IsoBuilder, io: std.Io, allocator: Allocator) ![]const u8 {
    const secs: u64 = @intCast(std.Io.Clock.real.now(io).toSeconds());

    const es: std.time.epoch.EpochSeconds = .{ .secs = secs };
    const yd = es.getEpochDay().calculateYearDay();
    const md = yd.calculateMonthDay();

    return std.fmt.allocPrint(allocator, "void-live-{s}-{d:0>4}{d:0>2}{d:0>2}-{s}.iso", .{
        self.arch,
        yd.year,
        md.month.numeric(),
        md.day_index + 1,
        @tagName(self.variant),
    });
}

const root_bash_profile = "[ -f ~/.bashrc ] && . ~/.bashrc\n";

const files = [_]struct { rel: []const u8, data: []const u8 }{
    .{ .rel = "root/.bashrc", .data = root_bashrc },
    .{ .rel = "root/.bash_profile", .data = root_bash_profile },
};

pub fn overlay_dir(io: std.Io, allocator: Allocator, cwd_path: []const u8) ![]const u8 {
    const overlay = try std.fs.path.join(allocator, &.{ cwd_path, "overlay" });
    const cwd = std.Io.Dir.cwd();

    for (files) |f| {
        const path = try std.fs.path.join(allocator, &.{ overlay, f.rel });

        if (std.fs.path.dirname(path)) |parent|
            try cwd.createDirPath(io, parent);

        try cwd.writeFile(io, .{ .sub_path = path, .data = f.data });
    }

    return overlay;
}

pub fn build(
    self: *const IsoBuilder,
    io: std.Io,
    allocator: Allocator,
    environ: *const std.process.Environ.Map,
    toolchain: Toolchain,
    overlay: []const u8,
) ![]const u8 {
    // prevent user running as root
    if (linux.getuid() == 0) return error.RunAsUser;

    const mkiso = try std.fs.path.join(allocator, &.{ toolchain.mklive, "mkiso.sh" });
    const pkgs = try packages(allocator, self.iso_packages);
    defer allocator.free(pkgs);

    const iso_name = try isoName(self, io, allocator);

    const output_path = if (self.out_path) |out| out else toolchain.mklive;

    const iso_path = try std.fs.path.join(allocator, &.{
        output_path,
        iso_name,
    });

    try core_utils.run(io, environ, toolchain.mklive, &.{
        "sudo",
        mkiso,
        "-a",
        self.arch,
        "-b",
        @tagName(self.variant),
        "--",
        "-k",
        self.keymap,
        "-I",
        overlay,
        "-p",
        pkgs,
        "-o",
        iso_path,
    }, Error.BuildFailed);

    const owner = try std.fmt.allocPrint(allocator, "{d}:{d}", .{ linux.getuid(), linux.getgid() });
    try core_utils.run(io, environ, toolchain.mklive, &.{
        "sudo",
        "chown",
        owner,
        iso_path,
    }, Error.OwnershipFailed);

    return iso_path;
}
