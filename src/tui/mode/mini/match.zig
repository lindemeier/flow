const std = @import("std");
const cbor = @import("cbor");
const command = @import("command");
const tp = @import("thespian");
const log = @import("log");
const keybind = @import("keybind");

const tui = @import("../../tui.zig");

pub const Type = @import("get_char.zig").Create(@This());
pub const create = Type.create;

pub const ValueType = struct {
    /// The count typed before the match command. Entering the mini mode
    /// clears it, so it is read here, before that.
    count: ?usize,
};

pub fn start(_: *Type) ValueType {
    return .{ .count = keybind.current_integer_argument() };
}

pub fn name(self: *Type) []const u8 {
    var suffix: []const u8 = "";
    if ((self.ctx.args.match(.{tp.extract(&suffix)}) catch false)) {
        return suffix;
    }
    return "󰅪 match";
}

pub fn process_egc(self: *Type, egc: []const u8) command.Result {
    var action: []const u8 = "";
    if ((self.ctx.args.match(.{tp.extract(&action)}) catch false)) {
        if (self.value.count) |count|
            try command.executeName(action, command.fmt(.{ egc, count }))
        else
            try command.executeName(action, command.fmt(.{egc}));
    }
    try command.executeName("exit_mini_mode", .empty());
}
