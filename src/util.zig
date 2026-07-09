const std = @import("std");
const assets = @import("assets");

pub fn embeddedFile(name: []const u8) []const u8 {
    return assets.get(name) orelse
        @panic("A file for Zaire is missing from Binder.");
}
