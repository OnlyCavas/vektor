const lua_c = @import("lua_c");
const std = @import("std");
const state = @import("state.zig");

const LuaState = state.LuaState;
const Allocator = std.mem.Allocator;

pub fn decode(comptime T: type, L: ?*LuaState, allocator: Allocator, idx: c_int) !T {
    return switch (@typeInfo(T)) {
        .@"struct" => try decodeStruct(T, L, allocator, idx),
        .@"enum" => try decodeEnum(T, L, idx),
        .@"union" => try decodeUnion(T, L, allocator, idx),
        .optional => |o| if (lua_c.lua_isnil(L, idx))
            null
        else
            try decode(o.child, L, allocator, idx),
        .pointer => |p| if (p.size == .slice and p.child == u8)
            try decodeString(L, allocator, idx)
        else if (p.size == .slice)
            try decodeSlice(p.child, L, allocator, idx),
        .int => @intCast(lua_c.luaL_checkinteger(L, idx)),
        .bool => lua_c.lua_toboolean(LuaState, idx) != 0,
        else => @compileError("unsupported type: " ++ @typeName(T)),
    };
}

fn decodeString(L: ?*LuaState, allocator: Allocator, idx: c_int) ![]const u8 {
    var len: usize = undefined;
    var strPtr = lua_c.luaL_checklstring(L, idx, &len);

    return allocator.dupe(u8, strPtr[0..len]);
}

fn decodeSlice(comptime Child: type, L: ?*LuaState, allocator: Allocator, idx: c_int) ![]const Child {
    lua_c.luaL_checktype(L, idx, lua_c.LUA_TTABLE);

    const len = lua_c.lua_rawlen(L, idx);
    var items: std.ArrayList(Child) = .empty;
    defer items.deinit(allocator);

    var i: lua_c.lua_Integer = 1;

    while (i <= len) : (i += 1) {
        _ = lua_c.lua_rawgeti(L, idx, i);
        defer lua_c.lua_pop(L, 1);
        try items.append(allocator, try decode(Child, L, allocator, -1));
    }

    return try items.toOwnedSlice(allocator);
}

fn decodeStruct(comptime T: type, L: ?*LuaState, allocator: Allocator, idx: c_int) !T {
    lua_c.luaL_checktype(L, idx, lua_c.LUA_TTABLE);

    var result: T = undefined;

    inline for (@typeInfo(T).@"struct".fields) |field| {
        _ = lua_c.lua_getfield(L, idx, field.name);
        defer lua_c.lua_pop(L, 1);

        if (!lua_c.lua_isnil(L, -1)) {
            @field(result, field.name) = try decode(field.type, L, allocator, -1);
        } else if (field.defaultValue()) |default| {
            @field(result, field.name) = default;
        } else {
            return error.MissingValue;
        }
    }

    return result;
}

fn decodeEnum(comptime T: type, L: ?*LuaState, idx: c_int) !T {
    var len: usize = undefined;
    var strPtr = lua_c.luaL_checklstring(L, idx, &len);
    return std.meta.stringToEnum(T, strPtr[0..len]) orelse return error.InvalidEnum;
}

fn decodeUnion(comptime T: type, L: ?*LuaState, allocator: Allocator, idx: c_int) !T {
    lua_c.luaL_checktype(L, idx, lua_c.LUA_TTABLE);

    inline for (@typeInfo(T).@"union".fields) |field| {
        _ = lua_c.lua_getfield(L, idx, field.name);
        defer lua_c.lua_pop(L, 1);

        if (!lua_c.lua_isnil(L, -1)) {
            if (field.type == void) {
                return @unionInit(T, field.name, {});
            }
            return @unionInit(T, field.name, try decode(field.type, L, allocator, -1));
        }
    }

    return error.NoMatchingUnionVariant;
}
