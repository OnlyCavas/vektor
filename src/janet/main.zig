const std = @import("std");
const c = @import("janet");
const zig_codegen = @import("../codegen.zig");

const fmt_src = @embedFile("fmt_janet");
const vektor_janet = @embedFile("include/vektor.janet");

const Allocator = std.mem.Allocator;
const ZigValue = zig_codegen.ZigValue;
const Field = std.meta.Child(@FieldType(ZigValue, "strct"));

pub const codegen = @import("codegen.zig");

pub const Error = error{
    JanetEval,
    UnsupportedType,
    NotAnInteger,
    KeyNotKeyword,
    OutOfMemory,
};

pub const Runtime = struct {
    env: *c.JanetTable,

    pub fn init() Error!Runtime {
        _ = c.janet_init();
        errdefer c.janet_deinit();

        c.janet_sandbox(c.JANET_SANDBOX_ALL);
        const env = c.janet_core_env(null);
        c.janet_gcroot(c.janet_wrap_table(env));

        var runtime: Runtime = .{ .env = env };
        _ = try runtime.eval(vektor_janet, "vektor.janet");

        return runtime;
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

    pub fn format(self: *Runtime, gpa: Allocator, source: []const u8) Error![]const u8 {
        _ = try self.eval(fmt_src, "spork/fmt.janet");
        var fun: c.Janet = undefined;

        const kind = c.janet_resolve(self.env, c.janet_csymbol("format"), &fun);

        if (kind == c.JANET_BINDING_NONE or c.janet_checktype(fun, c.JANET_FUNCTION) == 0)
            return error.JanetEval;

        var args = [_]c.Janet{c.janet_stringv(source.ptr, @as(i32, @intCast(source.len)))};
        var out: c.Janet = undefined;

        const sig = c.janet_pcall(c.janet_unwrap_function(fun), 1, &args, &out, null);

        if (sig != c.JANET_SIGNAL_OK) {
            std.log.err("format: {s}", .{cstr(c.janet_to_string(out))});
            return error.JanetEval;
        }

        return switch (c.janet_type(out)) {
            c.JANET_BUFFER => blk: {
                const buf = c.janet_unwrap_buffer(out);
                break :blk try gpa.dupe(u8, buf.*.data[0..@intCast(buf.*.count)]);
            },
            c.JANET_STRING => try gpa.dupe(u8, cstr(c.janet_unwrap_string(out))),
            else => error.UnsupportedType,
        };
    }
};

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

fn cstr(s: [*c]const u8) []const u8 {
    return std.mem.span(@as([*:0]const u8, @ptrCast(s)));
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
        if (c.janet_type(kv.key) == c.JANET_NIL) continue;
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
