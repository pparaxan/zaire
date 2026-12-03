const std = @import("std");

/// Walk `src_dir_path` recursively and write all `.zig` files (excluding
/// `*test.zig`) into a tar archive at `<out_dir>/sources.tar`.
///
/// Every file is stored in the tar under the prefix `module_name`, so the
/// WASM walker sees e.g. `mylib/foo.zig`.
pub fn writeSources(
    allocator: std.mem.Allocator,
    io: std.Io,
    src_dir_path: []const u8,
    out_dir_path: []const u8,
    module_name: []const u8,
    root_file: ?[]const u8,
) !void {
    const out_path = try std.fs.path.join(allocator, &.{ out_dir_path, "sources.tar" });
    defer allocator.free(out_path);

    var out_file = try std.Io.Dir.cwd().createFile(io, out_path, .{});
    defer out_file.close(io);

    var buf: [0x8000]u8 = undefined;
    var buf_writer = out_file.writer(io, &buf);

    var archiver: std.tar.Writer = .{ .underlying_writer = &buf_writer.interface };
    archiver.prefix = module_name;

    var src_dir = try std.Io.Dir.cwd().openDir(io, src_dir_path, .{ .iterate = true });
    defer src_dir.close(io);

    var walker = try src_dir.walk(allocator);
    defer walker.deinit();

    var paths: std.ArrayList([]const u8) = .empty;
    defer {
        for (paths.items) |path| allocator.free(path);
        paths.deinit(allocator);
    }

    while (try walker.next(io)) |entry| {
        if (entry.kind != .file) continue;
        if (!std.mem.endsWith(u8, entry.basename, ".zig")) continue;
        if (std.mem.endsWith(u8, entry.basename, "test.zig")) continue;
        const path = try allocator.dupe(u8, entry.path);
        errdefer allocator.free(path);
        try paths.append(allocator, path);
    }

    if (root_file) |requested_root| {
        const native_root = try allocator.dupe(u8, requested_root);
        defer allocator.free(native_root);

        if (comptime std.fs.path.sep != '/') std.mem.replaceScalar(
            u8,
            native_root,
            '/',
            std.fs.path.sep,
        );
        var root: []const u8 = native_root;

        while (std.mem.startsWith(u8, root, "." ++ std.fs.path.sep_str)) root = root[2..];

        var found = false;
        for (paths.items) |path| {
            if (std.mem.eql(u8, root, path)) {
                found = true;
                break;
            }
        }
        if (!found) {
            std.log.err("The root file ({s}) isn't an included Zig source under '{s}'.", .{
                requested_root,
                src_dir_path,
            });
            return error.RootFileNotFound;
        }
    }

    std.mem.sort([]const u8, paths.items, {}, lessThanPath);

    var path_buf: std.ArrayList(u8) = .empty;
    defer path_buf.deinit(allocator);
    for (paths.items) |path| {
        var file = try src_dir.openFile(io, path, .{});
        defer file.close(io);
        const stat = try file.stat(io);

        var file_reader: std.Io.File.Reader = .{
            .io = io,
            .file = file,
            .interface = std.Io.File.Reader.initInterface(&.{}),
            .size = stat.size,
        };

        // Normalise path separator to '/' on non-POSIX hosts.
        const posix_path = if (comptime std.fs.path.sep == std.fs.path.sep_posix)
            path
        else blk: {
            path_buf.clearRetainingCapacity();
            try path_buf.appendSlice(allocator, path);
            std.mem.replaceScalar(u8, path_buf.items, std.fs.path.sep, std.fs.path.sep_posix);
            break :blk path_buf.items;
        };

        try archiver.writeFileTimestamp(posix_path, &file_reader, stat.mtime);
    }

    try archiver.finishPedantically();

    // Flush the buffered writer before the file is closed.
    try buf_writer.flush();
}

fn lessThanPath(_: void, a: []const u8, b: []const u8) bool {
    return std.mem.lessThan(u8, a, b);
}
