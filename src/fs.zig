const std = @import("std");
const util = @import("util.zig");
const Config = @import("Config.zig");

pub fn writeStaticAssets(
    allocator: std.mem.Allocator,
    io: std.Io,
    cfg: Config,
    out_dir: []const u8,
) !void {
    const cwd = std.Io.Dir.cwd();
    try writeNamedFile(
        allocator,
        io,
        out_dir,
        "main.js",
        util.embeddedFile("main.js"),
    );
    try writeNamedFile(
        allocator,
        io,
        out_dir,
        "main.css",
        util.embeddedFile("main.css"),
    );
    try writeNamedFile(
        allocator,
        io,
        out_dir,
        "Lexend.woff2",
        util.embeddedFile("Lexend.woff2"),
    );

    if (cfg.logo_path) |logo_path| {
        const custom_logo = try cwd.readFileAlloc(
            io,
            logo_path,
            allocator,
            .unlimited,
        );
        defer allocator.free(custom_logo);
        try writeNamedFile(
            allocator,
            io,
            out_dir,
            "icon.svg",
            custom_logo,
        );
    } else {
        try writeNamedFile(
            allocator,
            io,
            out_dir,
            "icon.svg",
            util.embeddedFile("icon.svg"),
        );
    }
}

pub fn copyNamedFile(
    allocator: std.mem.Allocator,
    io: std.Io,
    source_dir: []const u8,
    dest_dir: []const u8,
    file_name: []const u8,
) !void {
    const source_path = try std.Io.Dir.path.join(
        allocator,
        &.{
            source_dir,
            file_name,
        },
    );
    defer allocator.free(source_path);

    const data = try std.Io.Dir.cwd().readFileAlloc(
        io,
        source_path,
        allocator,
        .unlimited,
    );
    defer allocator.free(data);

    try writeNamedFile(allocator, io, dest_dir, file_name, data);
}

pub fn writeNamedFile(
    allocator: std.mem.Allocator,
    io: std.Io,
    dir_path: []const u8,
    file_name: []const u8,
    data: []const u8,
) !void {
    const output_path = try std.Io.Dir.path.join(
        allocator,
        &.{ dir_path, file_name },
    );
    defer allocator.free(output_path);

    try std.Io.Dir.cwd().writeFile(io, .{
        .sub_path = output_path,
        .data = data,
    });
}

pub fn sourceFilesJson(
    allocator: std.mem.Allocator,
    io: std.Io,
    out_dir: []const u8,
) ![]u8 {
    const source_path = try std.fs.path.join(allocator, &.{ out_dir, "sources.tar" });
    const sources = try std.Io.Dir.cwd().readFileAlloc(io, source_path, allocator, .unlimited);

    defer allocator.free(source_path);
    defer allocator.free(sources);

    var names: std.ArrayList([]const u8) = .empty;
    defer {
        for (names.items) |name| allocator.free(name);
        names.deinit(allocator);
    }

    var reader: std.Io.Reader = .fixed(sources);
    var name_buffer: [4096]u8 = undefined;
    var link_buffer: [4096]u8 = undefined;
    var iterator: std.tar.Iterator = .init(&reader, .{
        .file_name_buffer = &name_buffer,
        .link_name_buffer = &link_buffer,
    });

    while (try iterator.next()) |entry| {
        if (entry.kind == .file and std.mem.endsWith(u8, entry.name, ".zig")) {
            const name = try allocator.dupe(u8, entry.name);
            errdefer allocator.free(name);
            try names.append(allocator, name);
        }
    }

    var json: std.Io.Writer.Allocating = .init(allocator);
    defer json.deinit();

    try std.json.Stringify.value(names.items, .{}, &json.writer);
    return allocator.dupe(u8, json.written());
}
