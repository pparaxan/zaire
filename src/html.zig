const std = @import("std");
const util = @import("util.zig");
const config = @import("config.zig");

pub fn build(
    allocator: std.mem.Allocator,
    title: []const u8,
    version: []const u8,
    deploy_url: []const u8,
    branch: []const u8,
) ![]u8 {
    const escaped_title = try escape(allocator, title);
    defer allocator.free(escaped_title);

    const result = try replaceAll(
        allocator,
        util.embeddedFile("index.html"),
        config.placeholder_title,
        escaped_title,
    );
    defer allocator.free(result);

    const versioned = try replaceAll(
        allocator,
        result,
        config.placeholder_version,
        version,
    );
    defer allocator.free(versioned);

    const deployed = try replaceAll(
        allocator,
        versioned,
        config.placeholder_deploy_url,
        deploy_url,
    );
    defer allocator.free(deployed);

    const defacto_branch = try replaceAll(
        allocator,
        deployed,
        config.placeholder_branch,
        branch,
    );

    return defacto_branch;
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
