const Janet = @This();
const std = @import("std");
const Translator = @import("translate_c").Translator;

module: *std.Build.Module,

const flags = &.{
    "-std=gnu99",
    "-DJANET_NO_NET",
    "-DJANET_NO_FFI",
    "-DJANET_NO_DYNAMIC_MODULES",
    "-DJANET_NO_PROCESSES",
};

pub fn init(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode) Janet {
    const translate_c = b.dependency("translate_c", .{});

    const translator: Translator = .init(translate_c, .{
        .c_source_file = b.path("vendor/janet/preload.h"),
        .target = target,
        .optimize = optimize,
    });

    return .{ .module = translator.mod };
}

pub fn link(self: Janet, m: *std.Build.Module, b: *std.Build) void {
    // janet fmt configuration
    const spork = b.dependency("spork", .{});
    m.addAnonymousImport("fmt_janet", .{
        .root_source_file = spork.path("spork/fmt.janet"),
    });

    // janet configuration
    m.addImport("janet", self.module);
    m.addCSourceFile(.{ .file = b.path("vendor/janet/janet.c"), .flags = flags });
    m.addIncludePath(b.path("vendor/janet"));
    m.linkSystemLibrary("m", .{});
    m.linkSystemLibrary("dl", .{});
}
