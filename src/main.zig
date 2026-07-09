const std = @import("std");
const execute = @import("run.zig");

pub fn main(init: std.process.Init) !void {
    const allocator = init.gpa;

    const release_mode = blk: {
        var args = init.minimal.args.iterate();
        _ = args.skip();

        while (args.next()) |arg| {
            if (std.mem.eql(u8, arg, "--release")) break :blk true;
        }
        break :blk false;
    };

    if (release_mode) {
        try execute.release(allocator, init.io);
    } else {
        try execute.normal(allocator, init.io);
    }
}
