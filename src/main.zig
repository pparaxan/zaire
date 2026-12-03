const std = @import("std");
const execute = @import("run.zig");

pub fn main(init: std.process.Init) !void {
    var arena = std.heap.ArenaAllocator.init(
        init.gpa,
    );
    defer arena.deinit();

    const allocator = arena.allocator();

    var release_mode = false;
    var out_dir: ?[]const u8 = null;
    var refresh_version: ?[]const u8 = null;
    var args = init.minimal.args.iterate();
    _ = args.skip();

    while (args.next()) |arg| {
        if (std.mem.eql(u8, arg, "--release")) {
            release_mode = true;
        } else if (std.mem.eql(u8, arg, "--refresh-version")) {
            refresh_version = args.next() orelse return error.MissingVersion;
        } else if (std.mem.eql(u8, arg, "--out-dir")) {
            out_dir = args.next() orelse {
                std.log.err("--out-dir requires a directory.", .{});
                return error.MissingOutputDirectory;
            };
        } else {
            std.log.err("Unknown argument: {s}.", .{arg});
            return error.InvalidArgument;
        }
    }

    if (refresh_version) |version| {
        if (release_mode) return error.ConflictingModes;
        if (version.len == 0 or !std.ascii.isAlphanumeric(version[0])) return error.InvalidVersion;
        // Remove this later.
        for (version) |char| {
            if (!std.ascii.isAlphanumeric(char) and char != '.' and char != '-' and char != '+' and char != '_')
                return error.InvalidVersion;
        }
        try execute.refreshVersion(allocator, init.io, init.environ_map, out_dir, version);
    } else if (release_mode) {
        try execute.release(allocator, init.io, init.environ_map, out_dir);
    } else {
        try execute.normal(allocator, init.io, init.environ_map, out_dir);
    }
}
