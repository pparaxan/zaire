pub const placeholder_title = "__ZAIRE_TITLE__";
pub const placeholder_version = "__ZAIRE_VERSION__";
pub const placeholder_deploy_url = "__ZAIRE_DEPLOY_URL__";
pub const placeholder_branch = "__ZAIRE_BRANCH__";
pub const placeholder_source_files = "__ZAIRE_SOURCE_FILES__";
pub const placeholder_built_at = "__ZAIRE_BUILT_AT__";
pub const placeholder_root_file = "__ZAIRE_ROOT_FILE__";

/// The default output directory for the generated documentation. Releases are written into
/// versioned subdirectories here.
docs_dir: []const u8 = "src_docs",
/// Override `docs_dir` as the documentation output root. Though, falls back to `docs_dir` when
/// it's `null`; `--out-dir` takes precedence.
out_dir: ?[]const u8 = null,
/// Project title displayed in the site header and browser tab.
title: []const u8 = "Zaire Documentation",
/// Path to a custom SVG logo, relative to the working directory. Copied to `icon.svg`; uses the
/// Zaire logo when `null`.
logo_path: ?[]const u8 = null,
/// Base URL of the published site, including any project subpath. Used for version links and
/// `versions.json`; uses relative URLs when `null`.
deploy_url: ?[]const u8 = null,
/// Branch name displayed for unversioned documentation. Defaults to "master" when `null`.
branch: ?[]const u8 = null,
/// Root directory of the project's Zig source files. These are walked recursively to produce
/// `sources.tar`.
src_dir: []const u8 = "src",
/// Entry-point Zig file, relative to `src_dir` (for example—root.zig).
/// When `null`, it'll prefer `root.zig`, `<module_name>.zig`, then main.zig.
root_file: ?[]const u8 = null,
/// The module name embedded as the tar prefix (and shown in the Autodoc UI as the top-level
/// package name). It'll default to the basename of `src_dir` when `null`.
module_name: ?[]const u8 = null,

pub const VersionsDatabase = struct {
    latest: []const u8,
    versions: []const []const u8,
};
