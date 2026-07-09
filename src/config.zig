pub const placeholder_title = "__ZAIRE_TITLE__";
pub const placeholder_version = "__ZAIRE_VERSION__";
pub const placeholder_deploy_url = "__ZAIRE_DEPLOY_URL__";
pub const placeholder_branch = "__ZAIRE_BRANCH__";

pub const Config = struct {
    docs_dir: []const u8 = "src_docs",
    out_dir: ?[]const u8 = null,
    title: []const u8 = "Zaire Documentation",
    logo_path: ?[]const u8 = null,
    deploy_url: ?[]const u8 = null,
    branch: ?[]const u8 = null,
};

pub const VersionsDatabase = struct {
    latest: []const u8,
    versions: []const []const u8,
};
