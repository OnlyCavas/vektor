const std = @import("std");
const cfg = @import("vektor-config");
const Writer = std.Io.Writer;

fn pad(w: *Writer, depth: usize) !void {
    for (0..depth) |_| try w.writeAll("  ");
}

fn writeString(s: []const u8, w: *Writer) !void {
    try w.writeByte('"');
    for (s) |c| switch (c) {
        '"' => try w.writeAll("\\\""),
        '\\' => try w.writeAll("\\\\"),
        '\n' => try w.writeAll("\\n"),
        '\t' => try w.writeAll("\\t"),
        else => try w.writeByte(c),
    };
    try w.writeByte('"');
}

fn isString(comptime T: type) bool {
    return switch (@typeInfo(T)) {
        .pointer => |p| p.size == .slice and p.child == u8,
        else => false,
    };
}

fn emitValue(comptime T: type, v: T, w: *Writer, depth: usize) anyerror!void {
    if (T == cfg.Partition) {
        try w.writeAll("(vektor/part ");
        try writeString(v.label, w);
        try w.print(" :{s} ", .{@tagName(v.fs)});
        switch (v.size) {
            .mib => |n| try w.print("(vektor/mib {d})", .{n}),
            .gib => |n| try w.print("(vektor/gib {d})", .{n}),
            .remaining => try w.writeAll("vektor/remaining"),
        }

        if (v.flags.len > 0) {
            try w.writeAll(" :flags [");
            for (v.flags, 0..) |fl, i| {
                if (i != 0) try w.writeByte(' ');
                try w.print(":{s}", .{@tagName(fl)});
            }
            try w.writeByte(']');
        }

        try w.writeByte(')');
        return;
    }

    if (T == cfg.Mount) {
        try w.writeAll("(vektor/mount ");
        try writeString(v.partition, w);
        try w.writeByte(' ');
        try writeString(v.target, w);
        try w.writeByte(')');
        return;
    }

    if (T == cfg.KernelEntry) {
        try w.writeAll("(vektor/kernel ");
        try writeString(v.label, w);
        try w.print(" :{s})", .{@tagName(v.package)});
        return;
    }

    switch (@typeInfo(T)) {
        .bool => try w.writeAll(if (v) "true" else "false"),
        .int, .comptime_int => try w.print("{d}", .{v}),
        .@"enum" => try w.print(":{s}", .{@tagName(v)}),
        .optional => |o| if (v) |x| try emitValue(o.child, x, w, depth) else try w.writeAll("nil"),
        .pointer => |p| {
            if (comptime isString(T)) return writeString(v, w);
            if (v.len == 0) return w.writeAll("[]");
            const multiline = comptime @typeInfo(p.child) == .@"struct";
            try w.writeByte('[');
            for (v, 0..) |item, i| {
                if (i != 0) {
                    if (multiline) {
                        try w.writeByte('\n');
                        try pad(w, depth + 1);
                    } else try w.writeByte(' ');
                }
                try emitValue(p.child, item, w, depth + 1);
            }
            try w.writeByte(']');
        },
        .@"struct" => {
            try w.writeByte('{');
            inline for (comptime std.meta.fieldNames(T)) |name| {
                if (comptime std.mem.startsWith(u8, name, "_")) continue;
                try w.writeByte('\n');
                try pad(w, depth + 1);
                try w.print(":{s} ", .{name});
                try emitValue(@FieldType(T, name), @field(v, name), w, depth + 1);
            }
            try w.writeByte('}');
        },
        .@"union" => switch (v) {
            inline else => |payload, tag| {
                const PT = @FieldType(T, @tagName(tag));
                if (PT == void) return w.print(":{s}", .{@tagName(tag)});
                try w.print("{{:{s} ", .{@tagName(tag)});
                try emitValue(PT, payload, w, depth + 1);
                try w.writeByte('}');
            },
        },
        .void => try w.writeAll("nil"),
        else => @compileError("unsupported type: " ++ @typeName(T)),
    }
}

fn optionsComment(comptime T: type, w: *Writer, depth: usize) !void {
    switch (@typeInfo(T)) {
        .optional => |o| return optionsComment(o.child, w, depth),
        .pointer => |p| if (!isString(T)) return optionsComment(p.child, w, depth),
        .@"enum", .@"union" => {
            try pad(w, depth);
            try w.writeAll("# options:");
            inline for (comptime std.meta.fieldNames(T)) |name| try w.print(" :{s}", .{name});
            try w.writeByte('\n');
        },
        else => {},
    }
}

fn fieldDefault(comptime T: type, comptime name: []const u8) ?@FieldType(T, name) {
    const info = std.meta.fieldInfo(T, @field(std.meta.FieldEnum(T), name));
    const ptr = info.attrs.default_value_ptr orelse return null;
    const typed: *const @FieldType(T, name) = @ptrCast(@alignCast(ptr));
    return typed.*;
}

pub fn writeJanet(comptime T: type, w: *Writer, depth: usize) anyerror!void {
    switch (@typeInfo(T)) {
        .bool => try w.writeAll("false"),
        .int => try w.writeAll("0"),
        .optional => try w.writeAll("nil"),
        .@"enum" => try w.print(":{s}", .{@tagName(std.enums.values(T)[0])}),
        .pointer => try if (comptime isString(T)) w.writeAll("\"\"") else w.writeAll("[]"),
        .@"struct" => {
            try w.writeByte('{');
            inline for (comptime std.meta.fieldNames(T)) |name| {
                if (comptime std.mem.startsWith(u8, name, "_")) continue;
                const FT = @FieldType(T, name);
                const default = comptime fieldDefault(T, name);

                try w.writeByte('\n');
                if (default == null) {
                    try pad(w, depth + 1);
                    try w.writeAll("# required\n");
                }
                try optionsComment(FT, w, depth + 1);
                try pad(w, depth + 1);
                try w.print(":{s} ", .{name});

                if (default) |d|
                    try emitValue(FT, d, w, depth + 1)
                else
                    try writeJanet(FT, w, depth + 1);
            }
            try w.writeByte('}');
        },
        .@"union" => {
            const name = comptime std.meta.fieldNames(T)[0];
            const PT = @FieldType(T, name);
            if (PT == void) return w.print(":{s}", .{name});
            try w.print("{{:{s} ", .{name});
            try writeJanet(PT, w, depth + 1);
            try w.writeByte('}');
        },
        else => @compileError("unsupported type: " ++ @typeName(T)),
    }
}
