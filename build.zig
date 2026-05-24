const std = @import("std");

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const binder = try @import("binder").generate(b, .{
        .source_dir = "src_docs",
        .path_strategy = .preserve_structure,
    });

    const doc_files = b.createModule(.{
        .root_source_file = .{ .cwd_relative = binder },
    });

    const zaire = b.addExecutable(.{
        .name = "zaire",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    zaire.root_module.addImport("assets", doc_files);
    b.installArtifact(zaire);

    const run_step = b.step("run", "Run the Zaire executable");
    const run_cmd = b.addRunArtifact(zaire);
    run_step.dependOn(&run_cmd.step);
    run_cmd.step.dependOn(b.getInstallStep());

    if (b.args) |args| run_cmd.addArgs(args);
}
