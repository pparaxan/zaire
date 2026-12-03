const std = @import("std");
const util = @import("util.zig");
const Config = @import("Config.zig");

pub fn build(
    allocator: std.mem.Allocator,
    title: []const u8,
    version: []const u8,
    deploy_url: []const u8,
    branch: []const u8,
    source_files: []const u8,
    built_at: i64,
    root_file: []const u8,
) ![]u8 {
    const escaped_title = try escape(allocator, title);
    defer allocator.free(escaped_title);

    const result = try replaceAll(
        allocator,
        util.embeddedFile("index.html"),
        Config.placeholder_title,
        escaped_title,
    );
    defer allocator.free(result);

    const versioned = try replaceAll(
        allocator,
        result,
        Config.placeholder_version,
        version,
    );
    defer allocator.free(versioned);

    const deployed = try replaceAll(
        allocator,
        versioned,
        Config.placeholder_deploy_url,
        deploy_url,
    );
    defer allocator.free(deployed);

    const defacto_branch = try replaceAll(
        allocator,
        deployed,
        Config.placeholder_branch,
        branch,
    );
    defer allocator.free(defacto_branch);

    const escaped_files = try replaceAll(allocator, source_files, "<", "\\u003c");
    const with_files = try replaceAll(
        allocator,
        defacto_branch,
        Config.placeholder_source_files,
        escaped_files,
    );
    const timestamp = try std.fmt.allocPrint(allocator, "{d}", .{built_at});
    defer allocator.free(escaped_files);
    defer allocator.free(with_files);
    defer allocator.free(timestamp);

    const dated = try replaceAll(allocator, with_files, Config.placeholder_built_at, timestamp);
    defer allocator.free(dated);
    const escaped_root = try escape(allocator, root_file);
    defer allocator.free(escaped_root);

    return replaceAll(allocator, dated, Config.placeholder_root_file, escaped_root);
}

pub fn escape(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
    var list: std.ArrayList(u8) = .empty;
    errdefer list.deinit(allocator);

    for (input) |char| {
        switch (char) {
            '&' => try list.appendSlice(allocator, "&amp;"),
            '<' => try list.appendSlice(allocator, "&lt;"),
            '>' => try list.appendSlice(allocator, "&gt;"),
            '"' => try list.appendSlice(allocator, "&quot;"),
            '\'' => try list.appendSlice(allocator, "&#39;"),
            else => try list.append(allocator, char),
        }
    }

    return try list.toOwnedSlice(allocator);
}

pub fn replaceAll(
    allocator: std.mem.Allocator,
    input: []const u8,
    needle: []const u8,
    replacement: []const u8,
) ![]u8 {
    var list: std.ArrayList(u8) = .empty;
    errdefer list.deinit(allocator);

    var iter = std.mem.splitSequence(u8, input, needle);
    var first = true;
    while (iter.next()) |part| {
        if (!first) try list.appendSlice(allocator, replacement);
        first = false;
        try list.appendSlice(allocator, part);
    }

    return try list.toOwnedSlice(allocator);
}
