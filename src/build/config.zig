const Self = @This();

const std = @import("std");

optimize: std.builtin.OptimizeMode,
target: std.Build.ResolvedTarget,
