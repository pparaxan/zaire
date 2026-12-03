const Autodoc = @import("autodoc_main");
const Walk = @import("Walk");

pub const std_options = Autodoc.std_options;
pub const panic = Autodoc.panic;

comptime {
    // Keep the compiler's Autodoc exports without copying its implementation.
    _ = Autodoc;
}

/// Select the project's entry point before resolving documentation links.
export fn set_module_root(module_index: u32, root_decl: Walk.Decl.Index) void {
    Walk.modules.values()[module_index] = root_decl.get().file;
}
