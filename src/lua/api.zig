const std = @import("std");
const lua_c = @import("lua_c");
const schema = @import("schema");
const state = @import("state.zig");
const decode = @import("decode.zig");

const Allocator = std.mem.Allocator;

const LuaState = state.LuaState;
const SystemConfig = schema.SystemConfig;

fn ApiContext(comptime T: type) type {
    return struct {
        allocator: Allocator,
        config: T,
        gp_mem: std.StaticStringMap(T),
    };
}

fn isSliceOfStruct(comptime Field: type) bool {
    return switch (@typeInfo(Field)) {
        .pointer => |p| p.size == .slice and @typeInfo(p.child) == .@"struct",
        else => false,
    };
}

fn singularName(comptime name: [:0]const u8) [:0]const u8 {
    if (name.len > 1 and name[name.len - 1] == 's') {
        return std.fmt.comptimePrint("{s}", .{name[0 .. name.len - 1]});
    }

    return name;
}

pub fn ArrayStorage(comptime T: type) type {
    const fields = @typeInfo(T).@"struct".fields;

    var names: [fields.len][]const u8 = undefined;
    var types: [fields.len]type = undefined;
    var attrs: [fields.len]std.builtin.Type.StructField.Attributes = undefined;
    var count: usize = 0;

    for (fields) |field| {
        if (!isSliceOfStruct(field.type)) continue;

        const Child = @typeInfo(field.type).pointer.child;

        names[count] = field.name;
        types[count] = std.ArrayList(Child);
        attrs[count] = .{};
        count += 1;
    }

    return @Struct(
        .auto,
        null,
        names[0..count],
        @ptrCast(&types),
        @ptrCast(&attrs),
    );
}

// TODO It needs to support depth, root struct equals the module, child equals the functions
pub fn register(L: ?*LuaState, comptime T: type, cfg: *T, storage: *ArrayStorage(T), allocator: *const Allocator) void {
    inline for (@typeInfo(T).@"struct".fields) |field| {
        const symbol = if (comptime isSliceOfStruct(field.type)) blk: {
            const Child = @typeInfo(field.type).pointer.child;
            const global_name = comptime singularName(field.name);

            @field(storage.*, field.name) = .empty;

            lua_c.lua_pushlightuserdata(L, &@field(storage.*, field.name));
            lua_c.lua_pushlightuserdata(L, @constCast(allocator));
            lua_c.lua_pushcclosure(L, arraySection(Child, field.name), 2);

            break :blk global_name;
        } else blk: {
            lua_c.lua_pushlightuserdata(L, cfg);
            lua_c.lua_pushlightuserdata(L, @constCast(allocator));
            lua_c.lua_pushcclosure(L, section(T, field.name, field.type), 2);

            break :blk field.name;
        };

        lua_c.lua_setglobal(L, symbol);
        std.debug.print("module {s} \n", .{field.name});
    }
}

fn section(comptime Outer: type, comptime name: [:0]const u8, comptime Field: type) lua_c.lua_CFunction {
    return struct {
        fn f(L: ?*LuaState) callconv(.c) c_int {
            const cfg: *Outer = @ptrCast(@alignCast(lua_c.lua_touserdata(L, lua_c.lua_upvalueindex(1))));
            const alloc_ptr: *Allocator = @ptrCast(@alignCast(lua_c.lua_touserdata(L, lua_c.lua_upvalueindex(2))));

            const value = decode.decode(Field, L, alloc_ptr.*, 1) catch |err| {
                return lua_c.luaL_error(L, "error parsing '%s' : %s", name.ptr, @errorName(err).ptr);
            };

            @field(cfg.*, name) = value;

            return 0;
        }
    }.f;
}

fn arraySection(comptime Child: type, comptime name: [:0]const u8) lua_c.lua_CFunction {
    return struct {
        fn f(L: ?*LuaState) callconv(.c) c_int {
            const list: *std.ArrayList(Child) = @ptrCast(@alignCast(lua_c.lua_touserdata(L, lua_c.lua_upvalueindex(1))));
            const alloc_ptr: *Allocator = @ptrCast(@alignCast(lua_c.lua_touserdata(L, lua_c.lua_upvalueindex(2))));

            const value = decode.decode(Child, L, alloc_ptr.*, 1) catch |err| {
                return lua_c.luaL_error(L, "error parsing '%s' : %s", name.ptr, @errorName(err).ptr);
            };

            list.append(alloc_ptr.*, value) catch |err| {
                return lua_c.luaL_error(L, "error appending '%s' : %s", name.ptr, @errorName(err).ptr);
            };

            return 0;
        }
    }.f;
}

pub fn finalize(comptime T: type, cfg: *T, storage: *ArrayStorage(T), allocator: Allocator) !void {
    inline for (@typeInfo(T).@"struct".fields) |field| {
        if (comptime isSliceOfStruct(field.type)) {
            @field(cfg.*, field.name) = try @field(storage.*, field.name).toOwnedSlice(allocator);
        }
    }
}
