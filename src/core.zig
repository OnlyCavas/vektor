const std = @import("std");
const emit = @import("emit.zig");

const embedded_core = @import("embedded_core");

const Allocator = std.mem.Allocator;

pub fn run(io: std.Io, environ: *const std.process.Environ.Map, cwd_path: []const u8, argv: []const []const u8, comptime err: anytype) !void {
    var child = try std.process.spawn(io, .{
        .argv = argv,
        .cwd = .{ .path = cwd_path },
        .environ_map = environ,
    });

    switch (try child.wait(io)) {
        .exited => |code| if (code != 0) return err,
        else => return err,
    }
}

pub const VektorBuild = struct {
    const dir_name: []const u8 = ".vektor-build";

    dir: std.Io.Dir = undefined,
    io: std.Io,
    path: []const u8,

    pub fn create(io: std.Io, allocator: Allocator) !VektorBuild {
        const cwd = std.Io.Dir.cwd();
        var dir = try cwd.createDirPathOpen(io, dir_name, .{});
        errdefer dir.close(io);

        const abs = try cwd.realPathFileAlloc(io, dir_name, allocator);

        var self: VektorBuild = .{ .dir = dir, .path = abs, .io = io };
        try self.writeEmbeddedFiles();

        return self;
    }

    pub fn deinit(self: *VektorBuild) void {
        self.dir.close(self.io);
    }

    pub fn destroy(self: *VektorBuild) void {
        self.dir.close(self.io);
        std.Io.Dir.cwd().deleteTree(self.io, dir_name) catch {};
    }

    fn writeEmbeddedFiles(self: VektorBuild) !void {
        var file_buffer: [4096]u8 = undefined;

        // NOTE compute blake3 file hash and store alongside the embedded files
        // NOTE if a file is found, then check stats.mtime + stats.size to be sure if is modified with the last, if it is compute a new hash and mark it for replacement

        for (embedded_core.files) |file| {
            if (std.fs.path.dirname(file.rel_path)) |dirname|
                try self.dir.createDirPath(self.io, dirname);

            const handle = try self.dir.createFile(self.io, file.rel_path, .{});
            defer handle.close(self.io);

            var file_writer = handle.writer(self.io, &file_buffer);
            const writer = &file_writer.interface;

            try writer.writeAll(file.payload);
            try writer.flush();
        }
    }
};
