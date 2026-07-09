const std = @import("std");
const zonfig = @import("zonfig");
const config = @import("config.zig");
const html = @import("html.zig");
const fs = @import("fs.zig");
const versions = @import("versions.zig");

pub fn normal(allocator: std.mem.Allocator, io: std.Io) !void {
    var result = try zonfig.loadConfig(config.Config, allocator, .{
        .name = "zaire",
    });
    defer result.deinit();

    const cfg = result.value;
    const docs_dir = cfg.docs_dir;
    const out_dir = cfg.out_dir orelse docs_dir;
    const cwd = std.Io.Dir.cwd();

    try fs.ensureFileExists(allocator, io, docs_dir, "main.wasm");
    try fs.ensureFileExists(allocator, io, docs_dir, "sources.tar");

    try cwd.createDirPath(io, out_dir);

    if (!std.mem.eql(u8, docs_dir, out_dir)) {
        try fs.copyNamedFile(allocator, io, docs_dir, out_dir, "main.wasm");
        try fs.copyNamedFile(allocator, io, docs_dir, out_dir, "sources.tar");
    }

    const version = cfg.branch orelse "master";
    const deploy_url = cfg.deploy_url orelse "";
    const branch = cfg.branch orelse "master";

    const index = try html.build(
        allocator,
        cfg.title,
        version,
        deploy_url,
        branch,
    );
    defer allocator.free(index);

    try fs.writeNamedFile(allocator, io, out_dir, "index.html", index);
    try fs.writeStaticAssets(allocator, io, cfg, out_dir);

    std.log.info("Zaire has successfully substituted.", .{});
}

pub fn release(allocator: std.mem.Allocator, io: std.Io) !void {
    var result = try zonfig.loadConfig(config.Config, allocator, .{
        .name = "zaire",
    });
    defer result.deinit();

    const cfg = result.value;
    const cwd = std.Io.Dir.cwd();

    const version = try fetchProjectVersion(allocator, io);
    defer allocator.free(version);

    const deploy_root = cfg.out_dir orelse cfg.docs_dir;
    const version_dir = try std.Io.Dir.path.join(
        allocator,
        &.{ deploy_root, version },
    );
    defer allocator.free(version_dir);

    try fs.ensureFileExists(
        allocator,
        io,
        deploy_root,
        "main.wasm",
    );
    try fs.ensureFileExists(
        allocator,
        io,
        deploy_root,
        "sources.tar",
    );

    try cwd.createDirPath(io, version_dir);

    try fs.copyNamedFile(
        allocator,
        io,
        deploy_root,
        version_dir,
        "main.wasm",
    );
    try fs.copyNamedFile(
        allocator,
        io,
        deploy_root,
        version_dir,
        "sources.tar",
    );

    const deploy_url = cfg.deploy_url orelse "";
    const branch = cfg.branch orelse "master";

    const index = try html.build(
        allocator,
        cfg.title,
        version,
        deploy_url,
        branch,
    );
    defer allocator.free(index);

    try fs.writeNamedFile(allocator, io, version_dir, "index.html", index);
    try fs.writeStaticAssets(allocator, io, cfg, version_dir);

    try versions.updateVersionDatabase(allocator, io, deploy_root, version);

    std.log.info("Zaire has successfully substituted version {s}.", .{version});
}

fn fetchProjectVersion(allocator: std.mem.Allocator, io: std.Io) ![]u8 {
    const BuildZon = struct {
        version: []const u8,
    };

    const content = std.Io.Dir.cwd().readFileAlloc(
        io,
        "build.zig.zon",
        allocator,
        .unlimited,
    ) catch |err| switch (err) {
        error.FileNotFound => {
            // wtf are you doing?
            std.log.err("No build.zig.zon found — initialize a Zig project first with `zig init`.", .{});
            return error.FileNotFound;
        },
        else => return err,
    };
    defer allocator.free(content);

    const content_z = try allocator.dupeZ(u8, content);
    defer allocator.free(content_z);

    var diag: std.zon.parse.Diagnostics = .{};
    defer diag.deinit(allocator);

    const meta = std.zon.parse.fromSliceAlloc(
        BuildZon,
        allocator,
        content_z,
        &diag,
        .{ .ignore_unknown_fields = true },
    ) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.ParseZon => {
            std.log.err("Failed to parse build.zig.zon. Make sure it has a valid `.version` field.", .{});
            return error.ParseZon;
        },
    };

    defer std.zon.parse.free(allocator, meta);

    const version = try std.fmt.allocPrint(allocator, "v{s}", .{meta.version});
    return version;
}
