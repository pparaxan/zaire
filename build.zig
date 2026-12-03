const std = @import("std");

pub fn build(b: *std.Build) !void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});
    const wasm_target = b.resolveTargetQuery(.{
        .cpu_arch = .wasm32,
        .os_tag = .freestanding,
        .cpu_model = .{
            .explicit = &std.Target.wasm.cpu.mvp,
        },
        .cpu_features_add = std.Target.wasm.featureSet(&.{
            .atomics,
            .bulk_memory,
            .multivalue,
            .mutable_globals,
            .nontrapping_fptoint,
            .reference_types,
            .sign_ext,
        }),
    });

    const libzonfig = b.dependency("zonfig", .{});

    const modwalk = b.createModule(.{
        .root_source_file = std.Build.LazyPath.zig_lib.path(b, "docs/wasm/Walk.zig"),
        .target = wasm_target,
        .optimize = .small,
    });

    const autodoc_main = b.createModule(.{
        .root_source_file = std.Build.LazyPath.zig_lib.path(b, "docs/wasm/main.zig"),
        .target = wasm_target,
        .optimize = .small,
    });
    autodoc_main.addImport("Walk", modwalk);

    const wasm = b.addExecutable(.{
        .name = "main",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/autodoc.zig"),
            .target = wasm_target,
            .optimize = .small,
        }),
    });

    wasm.entry = .disabled;
    wasm.rdynamic = true;
    wasm.root_module.addImport("Walk", modwalk);
    wasm.root_module.addImport("autodoc_main", autodoc_main);

    const wasm_write = b.addWriteFiles();
    _ = wasm_write.addCopyFile(wasm.getEmittedBin(), "main.wasm");
    const autodoc = b.createModule(.{
        .root_source_file = wasm_write.add(
            "autodoc.zig",
            "pub const bytes = @embedFile(\"main.wasm\");\n",
        ),
    });

    b.graph.poisonCache();
    const binder = try @import("binder").generate(b, .{
        .source_dir = "src_docs",
        .path_strategy = .flatten,
    });

    const doc_files = b.createModule(.{
        .root_source_file = b.path(binder),
    });

    const zaire = b.addExecutable(.{
        .name = "zaire",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });

    zaire.root_module.addImport("autodoc", autodoc);
    zaire.root_module.addImport("assets", doc_files);
    zaire.root_module.addImport("zonfig", libzonfig.module("zonfig"));
    b.installArtifact(zaire);

    const run_step = b.step("run", "Run the Zaire executable");
    const run_cmd = b.addRunArtifact(zaire);
    run_step.dependOn(&run_cmd.step);
    run_cmd.step.dependOn(b.getInstallStep());
}
