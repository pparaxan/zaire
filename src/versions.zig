const std = @import("std");
const util = @import("util.zig");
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
        defer allocator.free(content);

        const parsed = try std.json.parseFromSlice(
            config.VersionsDatabase,
            allocator,
            content,
            .{ .ignore_unknown_fields = true },
        );
        if (@hasField(@TypeOf(parsed), "value")) {
            db = parsed.value;
            if (!hasVersion(db.versions, version)) {
                var versions = try std.ArrayList([]const u8).initCapacity(
                    allocator,
                    db.versions.len + 1,
                );
                for (db.versions) |v| try versions.append(allocator, v);
                try versions.append(allocator, version);
                db.versions = try versions.toOwnedSlice(allocator);
            }
            db.latest = version;
        }
    } else {
        db = config.VersionsDatabase{
            .latest = version,
            .versions = &.{version},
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
}

fn hasVersion(versions: []const []const u8, needle: []const u8) bool {
    for (versions) |v| if (std.mem.eql(u8, v, needle)) return true;
    return false;
}
