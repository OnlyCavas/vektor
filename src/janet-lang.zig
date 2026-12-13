const std = @import("std");
const c = @import("janet");
const ziggen = @import("ziggen.zig");

const Allocator = std.mem.Allocator;
const ZigValue = ziggen.ZigValue;
const Field = std.meta.Child(@FieldType(ZigValue, "strct"));

pub const Error = error{
    JanetEval,
    UnsupportedType,
    NotAnInteger,
    KeyNotKeyword,
    OutOfMemory,
};

pub const Runtime = struct {
    env: *c.JanetTable,

    pub fn init() Runtime {
        _ = c.janet_init();
        c.janet_sandbox(c.JANET_SANDBOX_ALL);
        return .{ .env = c.janet_core_env(null) };
    }

    pub fn deinit(_: *Runtime) void {
        c.janet_deinit();
    }

    pub fn eval(self: *Runtime, source: []const u8, name: [:0]const u8) Error!c.Janet {
        var out: c.Janet = undefined;

        const rc = c.janet_dobytes(
            self.env,
            source.ptr,
            @intCast(source.len),
            name.ptr,
            &out,
        );

        if (rc != 0) {
            std.log.err("{s}:{s}", .{ name, cstr(c.janet_to_string(out)) });
        }

        return out;
    }
};

fn cstr(s: [*c]const u8) []const u8 {
    return std.mem.span(@as([*:0]const u8, @ptrCast(s)));
}

pub fn toZig(arena: Allocator, v: c.Janet) Error!ZigValue {
    return switch (c.janet_type(v)) {
        c.JANET_NUMBER => blk: {
            const n = c.janet_unwrap_number(v);
            if (n != @floor(n)) return error.NotAnInteger;
            break :blk .{ .integer = @intFromFloat(n) };
        },
        c.JANET_STRING => .{ .string = try arena.dupe(u8, cstr(c.janet_unwrap_string(v))) },
        c.JANET_KEYWORD => .{ .enum_literal = try arena.dupe(u8, cstr(c.janet_unwrap_keyword(v))) },
        c.JANET_BOOLEAN => .{ .boolean = c.janet_unwrap_boolean(v) != 0 },
        c.JANET_NIL => .{ .nil = {} },
        c.JANET_TUPLE, c.JANET_ARRAY => try array(arena, v),
        c.JANET_STRUCT, c.JANET_TABLE => try strct(arena, v),
        else => error.UnsupportedType,
    };
}

fn array(arena: Allocator, v: c.Janet) Error!ZigValue {
    var data: [*c]const c.Janet = undefined;
    var len: i32 = 0;
    _ = c.janet_indexed_view(v, &data, &len);

    const out = try arena.alloc(ZigValue, @intCast(len));
    for (out, 0..) |*slot, i| slot.* = try toZig(arena, data[i]);
    return .{ .array = out };
}

fn strct(arena: Allocator, v: c.Janet) Error!ZigValue {
    var kvs: [*c]const c.JanetKV = undefined;
    var len: i32 = 0;
    var cap: i32 = 0;
    _ = c.janet_dictionary_view(v, &kvs, &len, &cap);

    var fields: std.ArrayList(Field) = .empty;
    var i: usize = 0;
    while (i < cap) : (i += 1) {
        const kv = kvs[i];
        if (c.janet_type(kv.key) == c.JANET_NIL) continue; // empty hash slot
        if (c.janet_type(kv.key) != c.JANET_KEYWORD) return error.KeyNotKeyword;

        try fields.append(arena, .{
            .key = try arena.dupe(u8, cstr(c.janet_unwrap_keyword(kv.key))),
            .value = try toZig(arena, kv.value),
        });
    }

    std.mem.sort(Field, fields.items, {}, struct {
        fn lt(_: void, a: Field, b: Field) bool {
            return std.mem.lessThan(u8, a.key, b.key);
        }
    }.lt);

    return .{ .strct = try fields.toOwnedSlice(arena) };
}
