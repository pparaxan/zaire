const std = @import("std");
const config = @import("config.zig");

pub fn updateVersionDatabase(
    allocator: std.mem.Allocator,
    io: std.Io,
    deploy_root: []const u8,
    version: []const u8,
) !void {
    const path = try std.Io.Dir.path.join(
        allocator,
        &.{ deploy_root, "versions.json" },
    );
    defer allocator.free(path);

    var db: config.VersionsDatabase = undefined;

    const raw_content = std.Io.Dir.cwd().readFileAlloc(
        io,
        path,
        allocator,
        .unlimited,
    ) catch |err| switch (err) {
        error.FileNotFound => null,
        else => return err,
    };

    if (raw_content) |content| {
        var versions = std.ArrayList([]const u8).empty;
        defer allocator.free(content);

        var parsed = try std.json.parseFromSlice(
            config.VersionsDatabase,
            allocator,
            content,
            .{ .ignore_unknown_fields = true },
        );
        defer parsed.deinit();

        errdefer {
            for (versions.items) |v| allocator.free(v);
            versions.deinit(allocator);
        }

        for (parsed.value.versions) |v| {
            try versions.append(
                allocator,
                try allocator.dupe(u8, v),
            );
        }

        if (!hasVersion(parsed.value.versions, version)) {
            try versions.append(
                allocator,
                try allocator.dupe(u8, version),
            );
        }

        db = .{
            .latest = try allocator.dupe(u8, version),
            .versions = try versions.toOwnedSlice(allocator),
        };
    } else {
        db = .{
            .latest = try allocator.dupe(u8, version),
            .versions = try allocator.dupe([]const u8, &.{
                try allocator.dupe(u8, version),
            }),
        };
    }

    var buf = std.Io.Writer.Allocating.init(allocator);
    defer buf.deinit();

    var writer = &buf.writer;

    var stringifier: std.json.Stringify = .{
        .writer = writer,
        .options = .{
            .whitespace = .indent_2,
        },
    };

    try stringifier.write(db);
    try writer.writeByte('\n');

    try writer.flush();

    try std.Io.Dir.cwd().writeFile(io, .{
        .sub_path = path,
        .data = buf.written(),
    });

    allocator.free(db.latest);
    for (db.versions) |v| allocator.free(v);
    allocator.free(db.versions);
}

fn hasVersion(versions: []const []const u8, needle: []const u8) bool {
    for (versions) |v| if (std.mem.eql(u8, v, needle)) return true;
    return false;
}
