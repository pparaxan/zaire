const std = @import("std");
const assets = @import("assets");

pub fn embeddedFile(name: []const u8) []const u8 {
    if (std.mem.eql(u8, name, "main.wasm")) return @import("autodoc").bytes;
    return assets.get(name) orelse @panic("A file for Zaire is missing from Binder.");
}
