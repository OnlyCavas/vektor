const std = @import("std");
const builtin = @import("builtin");

const Allocator = std.mem.Allocator;
const Recipe = struct { url: []const u8, sha256: []const u8 };
const version = "0.17.1";

const recipe: Recipe = switch (builtin.cpu.arch) {
    .x86_64 => .{
        .url = "https://ziglang.org/download/" ++ version ++ "/zig-x86_64-linux-" ++ version ++ ".tar.xz",
        .sha256 = "3581863e3cbcfd0fce0efc682ce7e9e93da96668a977791d356a26d2a7e9b17a",
    },
    else => @compileError("no toolchain recipe for this arch"),
};

pub const Toolchain = struct {
    zig_path: []const u8,

    pub const Error = error{ NoHomeDir, DownloadFailed, HashMismatch, ExtractFailed };

    pub fn ensure(io: std.Io, allocator: Allocator, environ: *const std.process.Environ.Map) !Toolchain {
        const root = try cacheRoot(allocator, environ);
        const install_dir = try std.fs.path.join(allocator, &.{ root, "zig-" ++ version });
        const zig_path = try std.fs.path.join(allocator, &.{ install_dir, "zig" });

        const cwd = std.Io.Dir.cwd();

        if (cwd.access(io, zig_path, .{})) |_| {
            return .{ .zig_path = zig_path };
        } else |_| {}

        try cwd.createDirPath(io, root);
        const tar_path = try std.fs.path.join(allocator, &.{ root, "download.tar.xz.part" });
        const tmp_dir = try std.fs.path.join(allocator, &.{ root, "extract.tmp" });

        try cwd.deleteTree(io, tmp_dir);
        defer cwd.deleteFile(io, tar_path) catch {};
        defer cwd.deleteTree(io, tmp_dir) catch {};

        try execute(io, &.{ "curl", "-fL", "--retry", "3", "-o", tar_path, recipe.url }, Error.DownloadFailed);
        try verifySha256(io, tar_path);

        try cwd.createDirPath(io, tmp_dir);
        try execute(io, &.{ "tar", "-xJf", tar_path, "-C", tmp_dir, "--strip-components=1" }, Error.ExtractFailed);

        try cwd.rename(tmp_dir, cwd, install_dir, io);

        return .{ .zig_path = zig_path };
    }

    fn cacheRoot(allocator: Allocator, environ: *const std.process.Environ.Map) ![]u8 {
        if (environ.get("XDG_CACHE_HOME")) |xdg| {
            if (xdg.len > 0 and std.fs.path.isAbsolute(xdg))
                return std.fs.path.join(allocator, &.{ xdg, "vektor" });
        }

        const home = environ.get("HOME") orelse return Error.NoHomeDir;
        return std.fs.path.join(allocator, &.{ home, ".cache", "vektor" });
    }

    fn verifySha256(io: std.Io, path: []const u8) !void {
        const file = try std.Io.Dir.cwd().openFile(io, path, .{});
        defer file.close(io);

        var rbuf: [64 * 1024]u8 = undefined;
        var reader = file.reader(io, &rbuf);

        var hasher = std.crypto.hash.sha2.Sha256.init(.{});
        var chunk: [64 * 1024]u8 = undefined;

        while (true) {
            const n = try reader.interface.readSliceShort(&chunk);
            if (n == 0) break;
            hasher.update(chunk[0..n]);
        }

        const hex = std.fmt.bytesToHex(hasher.finalResult(), .lower);
        if (!std.mem.eql(u8, &hex, recipe.sha256)) return Error.HashMismatch;
    }

    fn execute(io: std.Io, argv: []const []const u8, comptime err: Error) !void {
        var child = try std.process.spawn(io, .{ .argv = argv });
        const term = try child.wait(io);

        switch (term) {
            .exited => |code| if (code != 0) return err,
            else => return err,
        }
    }
};
