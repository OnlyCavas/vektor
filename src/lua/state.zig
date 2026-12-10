const std = @import("std");
const lua_c = @import("lua_c");
const api = @import("api.zig");

const Allocator = std.mem.Allocator;

pub const LuaState = lua_c.lua_State;

pub const State = struct {
    L: *LuaState,
    allocator: Allocator,

    last_error: ?[]const u8 = null,
    storage: ?*anyopaque = null,

    pub fn init(allocator: Allocator) !*State {
        const L = lua_c.luaL_newstate() orelse return error.LuaInitFailed;

        const open_libs = lua_c.LUA_GLIBK | lua_c.LUA_TABLIBK | lua_c.LUA_STRLIBK | lua_c.LUA_UTF8LIBK;
        lua_c.luaL_openselectedlibs(L, open_libs, 0);

        const self = try allocator.create(State);
        self.* = .{ .L = L, .allocator = allocator };

        return self;
    }

    pub fn deinit(self: *State, allocator: Allocator) void {
        lua_c.lua_close(self.L);
        allocator.destroy(self);
    }

    fn set_error(self: *State, msg: []const u8) !void {
        if (self.last_error) |le|
            self.allocator.free(le);

        self.last_error = try self.allocator.dupe(u8, msg);
    }

    pub fn load(self: *State, payload: []const u8) !void {
        if (lua_c.luaL_loadstring(self.L, payload.ptr) != 0)
            return error.FailToLoad;

        const status = lua_c.lua_pcallk(
            self.L,
            0,
            lua_c.LUA_MULTRET,
            0,
            0,
            null,
        );

        if (status == 0) return;

        var len: usize = undefined;
        const msg_ptr = lua_c.luaL_tolstring(self.L, -1, &len);
        lua_c.lua_pop(self.L, 1);
        try self.set_error(msg_ptr[0..len]);

        return error.LuaRuntimeError;
    }

    pub fn register(self: *State, comptime T: type, cfg: *T) !void {
        const storage = try self.allocator.create(api.ArrayStorage(T));
        self.storage = storage;

        api.register(self.L, T, cfg, storage, &self.allocator);
    }

    pub fn finalize(self: *State, comptime T: type, cfg: *T) !void {
        const storage: *api.ArrayStorage(T) = @ptrCast(@alignCast(self.storage.?));
        defer self.allocator.destroy(storage);
        defer self.storage = null;

        try api.finalize(T, cfg, storage, self.allocator);
    }
};
