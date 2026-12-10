const std = @import("std");

const emit = @import("emit.zig");
const embedded_core = @import("embedded_core");

pub const VektorBuild = struct {
    const DIR_PATH: []const u8 = ".vektor-build";

    dir: std.Io.Dir = undefined,
    io: std.Io,

    pub fn init(io: std.Io) VektorBuild {
        return .{ .io = io };
    }

    pub fn deinit(self: *VektorBuild) void {
        self.dir.close(self.io);
    }

    pub fn open(self: *VektorBuild) !void {
        const cwd = std.Io.Dir.cwd();

        self.dir = cwd.openDir(self.io, DIR_PATH, .{}) catch |err| switch (err) {
            error.FileNotFound => try cwd.createDirPathOpen(self.io, DIR_PATH, .{}),
            else => return err,
        };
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

    pub fn createOrOpen(self: *VektorBuild) !void {
        try self.open();
        try self.writeEmbeddedFiles();
    }
};
