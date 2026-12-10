const LuaLib = @This();

const Config = @import("config.zig");
const std = @import("std");

lualib: *std.Build.Step.Compile,

const lua_src = [_][]const u8{
    "lapi.c",
    "lauxlib.c",
    "lbaselib.c",
    "lcode.c",
    "lcorolib.c",
    "lctype.c",
    "ldblib.c",
    "ldebug.c",
    "ldo.c",
    "ldump.c",
    "lfunc.c",
    "lgc.c",
    "linit.c",
    "liolib.c",
    "llex.c",
    "lmathlib.c",
    "lmem.c",
    "loadlib.c",
    "lobject.c",
    "lopcodes.c",
    "loslib.c",
    "lparser.c",
    "lstate.c",
    "lstring.c",
    "lstrlib.c",
    "ltable.c",
    "ltablib.c",
    "ltm.c",
    "lundump.c",
    "lutf8lib.c",
    "lvm.c",
    "lzio.c",
};

pub fn init(b: *std.Build, vektor: *std.Build.Module, config: Config) !LuaLib {
    const lua_module = b.createModule(.{
        .optimize = config.optimize,
        .target = config.target,
        .link_libc = true,
    });

    lua_module.addIncludePath(b.path("vendor/lua"));
    lua_module.addCSourceFiles(.{
        .root = b.path("vendor/lua"),
        .files = &lua_src,
        .flags = &.{"-std=c99"},
    });

    const lualib = b.addLibrary(.{
        .linkage = .static,
        .name = "lualib",
        .root_module = lua_module,
    });

    const translate_c = b.addTranslateC(.{
        .root_source_file = b.path("vendor/lua/lua_include.h"),
        .target = config.target,
        .optimize = config.optimize,
    });

    translate_c.addIncludePath(b.path("vendor/lua"));
    vektor.addImport("lua_c", translate_c.createModule());

    return .{
        .lualib = lualib,
    };
}

pub fn addImport(self: *const LuaLib, step: *std.Build.Step.Compile) !void {
    step.root_module.linkLibrary(self.lualib);
}
