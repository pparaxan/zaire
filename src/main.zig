const std = @import("std");
const assets = @import("assets");

const placeholder_title = "__ZAIRE_TITLE__";

const Options = struct {
    docs_dir: ?[]const u8 = null,
    out_dir: ?[]const u8 = null,
    title: []const u8 = "Zaire Documentation",
    logo_path: ?[]const u8 = null,
    help: bool = false,
};

pub fn main(init: std.process.Init) !void {
    var gpa: std.heap.DebugAllocator(.{}) = .init;
    defer _ = gpa.deinit();

    const allocator = gpa.allocator();

    try run(allocator, init.io, init.minimal.args);
}

fn run(allocator: std.mem.Allocator, io: std.Io, args_source: std.process.Args) !void {
    const options = try parseArgs(allocator, args_source);
    if (options.help) {
        printUsage();
        return;
    }

    const docs_dir = options.docs_dir orelse return;
    const out_dir = options.out_dir orelse docs_dir;
    const in_place = std.mem.eql(u8, docs_dir, out_dir);
    const cwd = std.Io.Dir.cwd();

    try ensureFileExists(allocator, io, docs_dir, "main.wasm");
    try ensureFileExists(allocator, io, docs_dir, "sources.tar");

    try cwd.createDirPath(io, out_dir);

    if (!in_place) {
        try copyNamedFile(allocator, io, docs_dir, out_dir, "main.wasm");
        try copyNamedFile(allocator, io, docs_dir, out_dir, "sources.tar");
    }

    const title = try escapeHtml(allocator, options.title);
    defer allocator.free(title);

    const index = try replaceAll(allocator, embeddedFile("index.html"), placeholder_title, title);
    defer allocator.free(index);

    try writeNamedFile(allocator, io, out_dir, "index.html", index);
    try writeNamedFile(allocator, io, out_dir, "main.js", embeddedFile("main.js"));
    try writeNamedFile(allocator, io, out_dir, "main.css", embeddedFile("main.css"));
    try writeNamedFile(allocator, io, out_dir, "Lexend.woff2", embeddedFile("Lexend.woff2"));

    if (options.logo_path) |logo_path| {
        const custom_logo = try cwd.readFileAlloc(io, logo_path, allocator, .unlimited);
        defer allocator.free(custom_logo);
        try writeNamedFile(allocator, io, out_dir, "icon.svg", custom_logo);
    } else {
        try writeNamedFile(allocator, io, out_dir, "icon.svg", embeddedFile("icon.svg"));
    }

    std.debug.print("Zaire has successfully substituted.\n", .{});
}

fn embeddedFile(name: []const u8) []const u8 {
    return assets.get(name) orelse
        @panic("A file from Zaire's is missing from Binder.");
}

fn parseArgs(allocator: std.mem.Allocator, args_source: std.process.Args) !Options {
    var args = try std.process.Args.Iterator.initAllocator(args_source, allocator);
    defer args.deinit();

    _ = args.skip();
    var options: Options = .{};
    while (args.next()) |arg_z| {
        const arg = arg_z[0..arg_z.len];

        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            options.help = true;
            continue;
        }

        if (try optionValue(&args, arg, "--out")) |value| {
            options.out_dir = value;
            continue;
        }

        if (try optionValue(&args, arg, "--title")) |value| {
            options.title = value;
            continue;
        }

        if (try optionValue(&args, arg, "--logo")) |value| {
            options.logo_path = value;
            continue;
        }

        options.docs_dir = arg;
    }

    return options;
}

fn optionValue(args: *std.process.Args.Iterator, arg: []const u8, name: []const u8) !?[]const u8 {

    if (std.mem.eql(u8, arg, name)) {
        const value_z = args.next().?;
        const value = value_z[0..value_z.len];
        return value;
    }

    if (std.mem.startsWith(u8, arg, name) and arg.len > name.len and arg[name.len] == '=') {
        const value = arg[name.len + 1 ..];
        return value;
    }

    return null;
}

fn ensureFileExists(
    allocator: std.mem.Allocator,
    io: std.Io,
    dir_path: []const u8,
    file_name: []const u8,
) !void {
    const full_path = try std.fs.path.join(allocator, &.{ dir_path, file_name });
    defer allocator.free(full_path);

    const file = std.Io.Dir.cwd().openFile(io, full_path, .{}) catch |err| switch (err) {
        error.FileNotFound => return,
        else => return err,
    };
    defer file.close(io);
}

fn copyNamedFile(
    allocator: std.mem.Allocator,
    io: std.Io,
    source_dir: []const u8,
    dest_dir: []const u8,
    file_name: []const u8,
) !void {
    const source_path = try std.fs.path.join(allocator, &.{ source_dir, file_name });
    defer allocator.free(source_path);

    const data = try std.Io.Dir.cwd().readFileAlloc(io, source_path, allocator, .unlimited);
    defer allocator.free(data);

    try writeNamedFile(allocator, io, dest_dir, file_name, data);
}

fn writeNamedFile(
    allocator: std.mem.Allocator,
    io: std.Io,
    dir_path: []const u8,
    file_name: []const u8,
    data: []const u8,
) !void {
    const output_path = try std.fs.path.join(allocator, &.{ dir_path, file_name });
    defer allocator.free(output_path);

    try std.Io.Dir.cwd().writeFile(io, .{
        .sub_path = output_path,
        .data = data,
    });
}

fn replaceAll(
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
        if (!first) {
            try list.appendSlice(allocator, replacement);
        }
        first = false;
        try list.appendSlice(allocator, part);
    }

    return try list.toOwnedSlice(allocator);
}

fn escapeHtml(allocator: std.mem.Allocator, input: []const u8) ![]u8 {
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

// idk.
fn printUsage() void {
    std.debug.print(
        \\Usage: zaire [options] [optional]
        \\
        \\Options:
        \\
        \\  --docs          Point to the directory of the generated Zig documentation
        \\
        \\Optional Options:
        \\
        \\  --title          What to put as the website's <title>
        \\  --out            Output directory of where Zaire should save it's documentation website
        \\  --logo           What to set as the logo of the website
        \\
    , .{});
}
