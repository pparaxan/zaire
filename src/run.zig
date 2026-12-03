const std = @import("std");
const zonfig = @import("zonfig");
const Config = @import("Config.zig");
const html = @import("html.zig");
const fs = @import("fs.zig");
const tar = @import("tar.zig");

pub fn normal(
    allocator: std.mem.Allocator,
    io: std.Io,
    environ_map: *const std.process.Environ.Map,
    out_dir_override: ?[]const u8,
) !void {
    var result = try zonfig.Config.load(allocator, Config, .{
        .name = "zaire",
        .io = io,
        .environ_map = environ_map,
    });
    defer result.deinit();

    const cfg = result.value;
    const out_dir = out_dir_override orelse cfg.out_dir orelse cfg.docs_dir;

    try std.Io.Dir.cwd().createDirPath(io, out_dir);

    const module_name = cfg.module_name orelse std.fs.path.basename(cfg.src_dir);
    try tar.writeSources(allocator, io, cfg.src_dir, out_dir, module_name, cfg.root_file);
    try writeSite(allocator, io, cfg, out_dir, cfg.branch orelse "master");

    std.log.info("Zaire has successfully substituted.", .{});
}

pub fn release(
    allocator: std.mem.Allocator,
    io: std.Io,
    environ_map: *const std.process.Environ.Map,
    out_dir_override: ?[]const u8,
) !void {
    var result = try zonfig.Config.load(allocator, Config, .{
        .name = "zaire",
        .io = io,
        .environ_map = environ_map,
    });
    defer result.deinit();

    const cfg = result.value;

    const version = try fetchProjectVersion(allocator, io);
    defer allocator.free(version);

    const deploy_root = out_dir_override orelse cfg.out_dir orelse cfg.docs_dir;
    const version_dir = try std.Io.Dir.path.join(
        allocator,
        &.{
            deploy_root,
            version,
        },
    );
    defer allocator.free(version_dir);

    try std.Io.Dir.cwd().createDirPath(io, version_dir);

    const module_name = cfg.module_name orelse std.fs.path.basename(cfg.src_dir);
    try tar.writeSources(allocator, io, cfg.src_dir, version_dir, module_name, cfg.root_file);
    try writeSite(allocator, io, cfg, version_dir, version);

    try @import("versions.zig").updateVersionDatabase(allocator, io, deploy_root, version);

    std.log.info("Zaire has successfully substituted version {s}.", .{version});
}

pub fn refreshVersion(
    allocator: std.mem.Allocator,
    io: std.Io,
    environ_map: *const std.process.Environ.Map,
    out_dir_override: ?[]const u8,
    version: []const u8,
) !void {
    var result = try zonfig.Config.load(allocator, Config, .{
        .name = "zaire",
        .io = io,
        .environ_map = environ_map,
    });
    defer result.deinit();

    const cfg = result.value;

    const version_dir = try std.fs.path.join(allocator, &.{
        out_dir_override orelse cfg.out_dir orelse cfg.docs_dir,
        version,
    });
    defer allocator.free(version_dir);

    try writeSite(allocator, io, cfg, version_dir, version);
    std.log.info("Rebuilt documentation for {s}.", .{version});
}

fn writeSite(
    allocator: std.mem.Allocator,
    io: std.Io,
    cfg: Config,
    out_dir: []const u8,
    version: []const u8,
) !void {
    const source_files = try fs.sourceFilesJson(allocator, io, out_dir);
    defer allocator.free(source_files);

    try fs.writeNamedFile(
        allocator,
        io,
        out_dir,
        "main.wasm",
        @import("util.zig").embeddedFile("main.wasm"),
    );

    const index = try html.build(
        allocator,
        cfg.title,
        version,
        cfg.deploy_url orelse "",
        cfg.branch orelse "master",
        source_files,
        std.Io.Timestamp.now(io, .real).toMilliseconds(),
        cfg.root_file orelse "",
    );
    defer allocator.free(index);

    try fs.writeNamedFile(allocator, io, out_dir, "index.html", index);
    try fs.writeStaticAssets(allocator, io, cfg, out_dir);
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

    const content_z = try allocator.dupeSentinel(u8, content, 0);
    defer allocator.free(content_z);

    var arena = std.heap.ArenaAllocator.init(allocator);
    defer arena.deinit();

    var diag: std.zon.parse.Diagnostics = undefined;

    const meta = std.zon.parse.fromSlice(BuildZon, .{
        .gpa = allocator,
        .arena = arena.allocator(),
        .source = content_z,
        .diagnostics = &diag,
        .ignore_unknown_fields = true,
    }) catch |err| switch (err) {
        error.OutOfMemory => return error.OutOfMemory,
        error.ParseZon => {
            diag.log("Failed to parse build.zig.zon. Make sure it has a valid `.version` field?");
            return error.ParseZon;
        },
    };

    const version = try std.fmt.allocPrint(allocator, "v{s}", .{meta.version});
    return version;
}
