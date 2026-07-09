const std = @import("std");
const util = @import("util.zig");
const config = @import("config.zig");

pub fn writeStaticAssets(
    allocator: std.mem.Allocator,
    io: std.Io,
    cfg: config.Config,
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

pub fn ensureFileExists(
    allocator: std.mem.Allocator,
    io: std.Io,
    dir_path: []const u8,
    file_name: []const u8,
) !void {
    const full_path = try std.Io.Dir.path.join(
        allocator,
        &.{ dir_path, file_name },
    );
    defer allocator.free(full_path);

    const file = std.Io.Dir.cwd().openFile(
        io,
        full_path,
        .{},
    ) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    file.close(io);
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
        &.{ source_dir, file_name },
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
