const std = @import("std");
const Buffer = @import("Buffer");
const Cursor = @import("Buffer").Cursor;

const helix = @import("tui").exports.mode.helix;
const Editor = @import("tui").exports.editor.Editor;

const a = std.testing.allocator;

fn metrics() Buffer.Metrics {
    return .{
        .ctx = undefined,
        .egc_length = struct {
            fn f(_: Buffer.Metrics, _: []const u8, colcount: *usize, _: usize) usize {
                colcount.* = 1;
                return 1;
            }
        }.f,
        .egc_chunk_width = struct {
            fn f(_: Buffer.Metrics, chunk_: []const u8, _: usize) usize {
                return chunk_.len;
            }
        }.f,
        .egc_last = struct {
            fn f(_: Buffer.Metrics, _: []const u8) []const u8 {
                @panic("not implemented");
            }
        }.f,
        .tab_width = 8,
    };
}
var eol_mode: Buffer.EolMode = .lf;
var sanitized: bool = false;

test "surround_add nudges other cursors by the inserted brackets only" {
    const now = std.Io.Clock.real.now(std.testing.io);
    const buffer = try Buffer.create(a, now);
    defer buffer.deinit();
    buffer.update(try buffer.load_from_string("foo bar baz\n", &eol_mode, &sanitized), now);

    const sel: Buffer.Selection = .{ .begin = .{ .row = 0, .col = 4 }, .end = .{ .row = 0, .col = 7 } };
    _, const enclosed, const nudges = try helix.test_internal.surround_add(buffer.root, sel, "(", ")", buffer.allocator, metrics());

    var inside: Cursor = .{ .row = 0, .col = 5 };
    for (nudges) |nudge| inside.nudge_insert(nudge);
    try std.testing.expectEqual(6, inside.col);

    var after: Cursor = .{ .row = 0, .col = 9 };
    for (nudges) |nudge| after.nudge_insert(nudge);
    try std.testing.expectEqual(11, after.col);

    try std.testing.expectEqual(4, enclosed.begin.col);
    try std.testing.expectEqual(9, enclosed.end.col);
}

const layer_doc = "hello world\nfoo\n";

fn pos(row: usize, col: usize) Cursor {
    return .{ .row = row, .col = col, .target = col };
}

fn range(begin: Cursor, end: Cursor) Buffer.Selection {
    return .{ .begin = begin, .end = end };
}

fn expect_range(expected: Buffer.Selection, actual: Buffer.Selection) !void {
    try std.testing.expect(expected.begin.eql(actual.begin));
    try std.testing.expect(expected.end.eql(actual.end));
}

fn layer_buffer() !*Buffer {
    const now = std.Io.Clock.real.now(std.testing.io);
    const buffer = try Buffer.create(a, now);
    buffer.update(try buffer.load_from_string(layer_doc, &eol_mode, &sanitized), now);
    return buffer;
}

test "helix range_of" {
    const buffer = try layer_buffer();
    defer buffer.deinit();
    const h = helix.test_internal;
    const root = buffer.root;
    try expect_range(range(pos(0, 4), pos(0, 5)), h.range_of(root, &.{ .cursor = pos(0, 4) }, metrics()));
    try expect_range(range(pos(0, 11), pos(1, 0)), h.range_of(root, &.{ .cursor = pos(0, 11) }, metrics()));
    try expect_range(range(pos(2, 0), pos(2, 0)), h.range_of(root, &.{ .cursor = pos(2, 0) }, metrics()));
    try expect_range(range(pos(0, 5), pos(0, 2)), h.range_of(root, &.{ .cursor = pos(0, 2), .selection = .{ .begin = pos(0, 5), .end = pos(0, 2) } }, metrics()));
    try expect_range(range(pos(0, 3), pos(0, 4)), h.range_of(root, &.{ .cursor = pos(0, 3), .selection = .{ .begin = pos(0, 3), .end = pos(0, 3) } }, metrics()));
}

test "helix cursor_char" {
    const buffer = try layer_buffer();
    defer buffer.deinit();
    const h = helix.test_internal;
    const root = buffer.root;
    try std.testing.expect(pos(0, 4).eql(h.cursor_char(root, range(pos(0, 2), pos(0, 5)), metrics())));
    try std.testing.expect(pos(0, 2).eql(h.cursor_char(root, range(pos(0, 5), pos(0, 2)), metrics())));
    try std.testing.expect(pos(0, 11).eql(h.cursor_char(root, range(pos(0, 2), pos(1, 0)), metrics())));
}

test "helix set_range" {
    const buffer = try layer_buffer();
    defer buffer.deinit();
    const h = helix.test_internal;
    const root = buffer.root;
    var cursel: Buffer.CurSel = .{};
    h.set_range(root, &cursel, range(pos(0, 4), pos(0, 4)), metrics());
    try expect_range(range(pos(0, 4), pos(0, 5)), cursel.selection.?);
    try std.testing.expect(pos(0, 4).eql(cursel.cursor));
    h.set_range(root, &cursel, range(pos(0, 2), pos(1, 0)), metrics());
    try std.testing.expect(pos(0, 11).eql(cursel.cursor));
    h.set_range(root, &cursel, range(pos(0, 5), pos(0, 2)), metrics());
    try std.testing.expect(pos(0, 2).eql(cursel.cursor));
}

test "helix put_cursor" {
    const buffer = try layer_buffer();
    defer buffer.deinit();
    const h = helix.test_internal;
    const root = buffer.root;
    const forward = range(pos(0, 2), pos(0, 5));
    const reversed = range(pos(0, 5), pos(0, 2));
    try expect_range(range(pos(0, 8), pos(0, 8)), h.put_cursor(root, forward, pos(0, 8), .move, metrics()));
    try expect_range(range(pos(0, 2), pos(0, 9)), h.put_cursor(root, forward, pos(0, 8), .extend, metrics()));
    try expect_range(range(pos(0, 2), pos(0, 4)), h.put_cursor(root, forward, pos(0, 3), .extend, metrics()));
    try expect_range(range(pos(0, 3), pos(0, 0)), h.put_cursor(root, forward, pos(0, 0), .extend, metrics()));
    try expect_range(range(pos(0, 4), pos(0, 8)), h.put_cursor(root, reversed, pos(0, 7), .extend, metrics()));
    try expect_range(range(pos(0, 5), pos(0, 1)), h.put_cursor(root, reversed, pos(0, 1), .extend, metrics()));
    try expect_range(range(pos(0, 2), pos(1, 0)), h.put_cursor(root, forward, pos(0, 11), .extend, metrics()));
}

test "helix range transforms" {
    const buffer = try layer_buffer();
    defer buffer.deinit();
    const h = helix.test_internal;
    const root = buffer.root;
    const forward = range(pos(0, 2), pos(0, 5));
    const reversed = range(pos(0, 5), pos(0, 2));
    try expect_range(range(pos(0, 4), pos(0, 4)), h.collapse(root, forward, metrics()));
    try expect_range(range(pos(0, 2), pos(0, 2)), h.collapse(root, reversed, metrics()));
    try expect_range(reversed, h.to_insert_before(forward));
    try expect_range(reversed, h.to_insert_before(reversed));
    try expect_range(range(pos(0, 2), pos(0, 6)), h.to_insert_after(root, reversed, metrics()));
    try expect_range(forward, h.from_insert(root, h.to_insert_after(root, forward, metrics()), .append, metrics()));
    try expect_range(reversed, h.from_insert(root, reversed, .insert, metrics()));
}

test "helix match_arg reads the character and an optional count" {
    const command = @import("command");
    const match_arg = helix.test_internal.match_arg;

    const plain = match_arg(command.Context.fmt(.{"("})) orelse return error.TestExpectedMatchArg;
    try std.testing.expectEqualStrings("(", plain.egc);
    try std.testing.expectEqual(1, plain.count);

    const counted = match_arg(command.Context.fmt(.{ "'", 3 })) orelse return error.TestExpectedMatchArg;
    try std.testing.expectEqualStrings("'", counted.egc);
    try std.testing.expectEqual(3, counted.count);

    const zero = match_arg(command.Context.fmt(.{ "(", 0 })) orelse return error.TestExpectedMatchArg;
    try std.testing.expectEqual(1, zero.count);

    try std.testing.expect(match_arg(command.Context.fmt(.{})) == null);
}

// The primary selection notation of the helix test suite, ASCII only:
// `#[foo|]#` covers "foo" with the head at the end, `#[|foo]#` with the head
// at the start. Selection.begin is the anchor and Selection.end the head.
const Notated = struct { text: []const u8, sel: Buffer.Selection };

fn offset_pos(text: []const u8, offset: usize) Cursor {
    var p: Cursor = .{};
    for (text[0..offset]) |c| {
        if (c == '\n') {
            p.row += 1;
            p.col = 0;
        } else p.col += 1;
    }
    p.target = p.col;
    return p;
}

fn pos_offset(text: []const u8, p: Cursor) usize {
    var row: usize = 0;
    var offset: usize = 0;
    while (row < p.row) : (offset += 1) {
        if (text[offset] == '\n') row += 1;
    }
    return offset + p.col;
}

fn parse_notation(buf: []u8, notated: []const u8) !Notated {
    const open = std.mem.indexOf(u8, notated, "#[") orelse return error.TestNotationWithoutSelection;
    const close = std.mem.indexOfPos(u8, notated, open, "]#") orelse return error.TestNotationWithoutSelection;
    const inner = notated[open + 2 .. close];
    const bar = std.mem.indexOfScalar(u8, inner, '|') orelse return error.TestNotationWithoutHead;
    const covered = inner.len - 1;
    var len: usize = 0;
    for ([_][]const u8{ notated[0..open], inner[0..bar], inner[bar + 1 ..], notated[close + 2 ..] }) |part| {
        @memcpy(buf[len..][0..part.len], part);
        len += part.len;
    }
    const text = buf[0..len];
    const start = offset_pos(text, open);
    const end = offset_pos(text, open + covered);
    return .{ .text = text, .sel = if (bar == 0) .{ .begin = end, .end = start } else .{ .begin = start, .end = end } };
}

fn format_notation(buf: []u8, text: []const u8, sel: Buffer.Selection) []const u8 {
    const anchor = pos_offset(text, sel.begin);
    const head = pos_offset(text, sel.end);
    const start = @min(anchor, head);
    const end = @max(anchor, head);
    return std.fmt.bufPrint(buf, "{s}#[{s}{s}{s}]#{s}", .{
        text[0..start],
        if (head < anchor) "|" else "",
        text[start..end],
        if (head < anchor) "" else "|",
        text[end..],
    }) catch unreachable;
}

const PairTarget = helix.test_internal.PairTarget;

fn expect_pair_textobject(before: []const u8, target: PairTarget, count: usize, scope: helix.test_internal.TextobjectScope, after: []const u8) !void {
    var before_buf: [256]u8 = undefined;
    const parsed = try parse_notation(&before_buf, before);
    const now = std.Io.Clock.real.now(std.testing.io);
    const buffer = try Buffer.create(a, now);
    defer buffer.deinit();
    buffer.update(try buffer.load_from_string(parsed.text, &eol_mode, &sanitized), now);
    const result = helix.test_internal.pair_textobject(buffer.root, parsed.sel, target, count, scope, metrics()) orelse parsed.sel;
    var result_buf: [256]u8 = undefined;
    try std.testing.expectEqualStrings(after, format_notation(&result_buf, parsed.text, result));
}

test "helix test notation round trip" {
    var buf: [64]u8 = undefined;
    var out: [64]u8 = undefined;
    inline for (.{ "a #[bc|]# d\n", "a #[|bc]# d\n", "a\n#[b\nc|]#\n" }) |notated| {
        const parsed = try parse_notation(&buf, notated);
        try std.testing.expectEqualStrings(notated, format_notation(&out, parsed.text, parsed.sel));
    }
}

// helix-term/tests/test/movement.rs surround_by_character
test "helix mi with a character selects the count-th pair of that character" {
    const text = "(so [many {go#[o|]#d} text] here)\n";
    try expect_pair_textobject(text, .{ .char = "{" }, 1, .inside, "(so [many {#[good|]#} text] here)\n");
    try expect_pair_textobject(text, .{ .char = "[" }, 1, .inside, "(so [#[many {good} text|]#] here)\n");
    try expect_pair_textobject(text, .{ .char = "(" }, 1, .inside, "(#[so [many {good} text] here|]#)\n");
    try expect_pair_textobject(text, .{ .char = ")" }, 1, .inside, "(#[so [many {good} text] here|]#)\n");
    const quoted = "'so 'many 'go#[o|]#d' text' here'\n";
    try expect_pair_textobject(quoted, .{ .char = "'" }, 1, .inside, "'so 'many '#[good|]#' text' here'\n");
    try expect_pair_textobject(quoted, .{ .char = "'" }, 2, .inside, "'so '#[many 'good' text|]#' here'\n");
    try expect_pair_textobject("'so \"many 'go#[o|]#d' text\" here'\n", .{ .char = "\"" }, 1, .inside, "'so \"#[many 'good' text|]#\" here'\n");
}

test "helix mi and ma with a character keep the direction of the selection" {
    try expect_pair_textobject("(so [many {go#[|od]#} text] here)\n", .{ .char = "{" }, 1, .inside, "(so [many {#[|good]#} text] here)\n");
    try expect_pair_textobject("(so [many {go#[|od]#} text] here)\n", .{ .char = "{" }, 1, .around, "(so [many #[|{good}]# text] here)\n");
    try expect_pair_textobject("(so [many {go#[od|]#} text] here)\n", .{ .char = "{" }, 1, .around, "(so [many #[{good}|]# text] here)\n");
}

test "helix mi and ma with a character on a delimiter, across lines and without a pair" {
    // on the opening or closing delimiter, that delimiter is the first pair
    try expect_pair_textobject("a #[(|]#b (c)) d\n", .{ .char = "(" }, 1, .inside, "a (#[b (c)|]#) d\n");
    try expect_pair_textobject("a (b (c)#[)|]# d\n", .{ .char = "(" }, 1, .around, "a #[(b (c))|]# d\n");
    try expect_pair_textobject("a #[(|]#b (c)) d\n", .{ .char = "(" }, 2, .inside, "a #[(|]#b (c)) d\n");
    try expect_pair_textobject("f(\n  #[x|]#,\n)\n", .{ .char = "(" }, 1, .inside, "f(#[\n  x,\n|]#)\n");
    // no pair around the cursor, and pairs after it do not count
    try expect_pair_textobject("#[a|]#b (c)\n", .{ .char = "(" }, 1, .inside, "#[a|]#b (c)\n");
    // a cursor on a quote is ambiguous without a syntax tree, as in helix
    try expect_pair_textobject("'a #['|]#b' c'\n", .{ .char = "'" }, 1, .inside, "'a #['|]#b' c'\n");
}

// helix-term/tests/test/movement.rs surround_inside_pair and surround_around_pair
test "helix mim and mam select the count-th closest pair around the selection" {
    const cases = [_]struct { []const u8, usize, []const u8, []const u8 }{
        .{ "some (#[t|]#ext) here\n", 1, "some (#[text|]#) here\n", "some #[(text)|]# here\n" },
        .{ "some (text#[)|]# here\n", 1, "some (#[text|]#) here\n", "some #[(text)|]# here\n" },
        .{ "so#[m|]#e (text) here\n", 1, "so#[m|]#e (text) here\n", "so#[m|]#e (text) here\n" },
        .{ "(so (many (go#[o|]#d) text) here)\n", 1, "(so (many (#[good|]#) text) here)\n", "(so (many #[(good)|]# text) here)\n" },
        .{ "(so (many (go#[o|]#d) text) here)\n", 2, "(so (#[many (good) text|]#) here)\n", "(so #[(many (good) text)|]# here)\n" },
        .{ "(so (many (go#[o|]#d) text) here)\n", 3, "(#[so (many (good) text) here|]#)\n", "#[(so (many (good) text) here)|]#\n" },
        .{ "((so)((many) go#[o|]#d (text))(here))\n", 1, "((so)(#[(many) good (text)|]#)(here))\n", "((so)#[((many) good (text))|]#(here))\n" },
        .{ "((so)((many) go#[o|]#d (text))(here))\n", 2, "(#[(so)((many) good (text))(here)|]#)\n", "#[((so)((many) good (text))(here))|]#\n" },
        .{ "(so [many {go#[o|]#d} text] here)\n", 1, "(so [many {#[good|]#} text] here)\n", "(so [many #[{good}|]# text] here)\n" },
        .{ "(so [many {go#[o|]#d} text] here)\n", 2, "(so [#[many {good} text|]#] here)\n", "(so #[[many {good} text]|]# here)\n" },
        .{ "(so [many {go#[o|]#d} text] here)\n", 3, "(#[so [many {good} text] here|]#)\n", "#[(so [many {good} text] here)|]#\n" },
        .{ "(so [many {go#[|od]#} text] here)\n", 1, "(so [many {#[|good]#} text] here)\n", "(so [many #[|{good}]# text] here)\n" },
        .{ "(so [many {go#[|od]#} text] here)\n", 2, "(so [#[|many {good} text]#] here)\n", "(so #[|[many {good} text]]# here)\n" },
        .{ "(so [many {go#[|od]#} text] here)\n", 3, "(#[|so [many {good} text] here]#)\n", "#[|(so [many {good} text] here)]#\n" },
        // the pair must enclose the whole selection, not just the cursor
        .{ "(so (many (go#[od) |]#text) here)\n", 1, "(so (#[many (good) text|]#) here)\n", "(so #[(many (good) text)|]# here)\n" },
        .{ "(so (many#[ (go|]#od) text) here)\n", 1, "(so (#[many (good) text|]#) here)\n", "(so #[(many (good) text)|]# here)\n" },
        .{ "(so#[ (many (go|]#od) text) here)\n", 1, "(#[so (many (good) text) here|]#)\n", "#[(so (many (good) text) here)|]#\n" },
        .{ "(so (many (go#[od) text) |]#here)\n", 1, "(#[so (many (good) text) here|]#)\n", "#[(so (many (good) text) here)|]#\n" },
    };
    for (cases) |case| {
        const before, const count, const inside, const around = case;
        try expect_pair_textobject(before, .closest, count, .inside, inside);
        try expect_pair_textobject(before, .closest, count, .around, around);
    }
}

test "helix mam on a selected pair selects the pair around it" {
    try expect_pair_textobject("(so (many #[(good)|]# text) here)\n", .closest, 1, .around, "(so #[(many (good) text)|]# here)\n");
}

test "helix mim and mam on an opening bracket select its pair" {
    // helix leaves these unchanged: its scan steps over the pair that starts
    // at the cursor (the TODO in surround_inside_pair of movement.rs,
    // reported as helix-editor/helix#16572)
    try expect_pair_textobject("#[(|]#something)\n", .closest, 1, .inside, "(#[something|]#)\n");
    try expect_pair_textobject("#[(|]#something)\n", .closest, 1, .around, "#[(something)|]#\n");
    try expect_pair_textobject("some #[(|]#text) here\n", .closest, 1, .inside, "some (#[text|]#) here\n");
    try expect_pair_textobject("(a #[(|]#b) c)\n", .closest, 2, .inside, "(#[a (b) c|]#)\n");
}

test "helix mim ignores quotes without a syntax tree" {
    try expect_pair_textobject("f(\"x #[y|]#\", z)\n", .closest, 1, .inside, "f(#[\"x y\", z|]#)\n");
}

const syntax = @import("syntax");
const ParameterDirection = @import("tui").exports.editor.ParameterDirection;
const find_parameter_node = @import("tui").exports.editor.find_parameter_node;

/// returns the text of the parameter found from byte column `col` on row 0
fn expect_parameter(lang: []const u8, text: [:0]const u8, col: u32, dir: ParameterDirection, expected: ?[]const u8) !void {
    const query_cache = try syntax.QueryCache.create(std.testing.io, a, .{});
    defer query_cache.deinit();
    const syn = try syntax.create_file_type_static(a, lang, query_cache);
    defer syn.destroy();
    try syn.refresh_full(text);
    const root_node = syn.tree.?.getRootNode();
    const found = find_parameter_node(root_node, .{ .row = 0, .column = col }, dir);
    if (expected) |exp| {
        const node = found orelse return error.TestParameterNotFound;
        try std.testing.expectEqualStrings(exp, text[node.getStartByte()..node.getEndByte()]);
    } else try std.testing.expect(found == null);
}

test "find_parameter_node zig parameters and arguments" {
    const text = "fn f(a: u8, b: u16) void { g(x, h(y, z)); }\n";
    try expect_parameter("zig", text, 0, .next, "a: u8");
    try expect_parameter("zig", text, 5, .next, "b: u16");
    try expect_parameter("zig", text, 12, .next, "x");
    try expect_parameter("zig", text, 29, .next, "h(y, z)");
    try expect_parameter("zig", text, 32, .next, "y");
    try expect_parameter("zig", text, 35, .next, "z");
    try expect_parameter("zig", text, 36, .next, "z");
    try expect_parameter("zig", text, 37, .next, null);
    try expect_parameter("zig", text, 12, .prev, "a: u8");
    try expect_parameter("zig", text, 35, .prev, "y");
    try expect_parameter("zig", text, 32, .prev, "x");
    try expect_parameter("zig", text, 33, .prev, "h(y, z)");
    try expect_parameter("zig", text, 5, .prev, null);
}

test "find_parameter_node other grammars" {
    try expect_parameter("c", "int f(int a, char *b) { return g(a, 1); }\n", 6, .next, "char *b");
    try expect_parameter("c", "int f(int a, char *b) { return g(a, 1); }\n", 34, .next, "1");
    try expect_parameter("python", "def f(a, b=1):\n", 6, .next, "b=1");
    try expect_parameter("rust", "fn f(a: u8, b: u16) {}\n", 5, .next, "b: u16");
}

const parameter_textobject_range = @import("tui").exports.editor.parameter_textobject_range;

fn expect_parameter_textobject(lang: []const u8, text: [:0]const u8, col: u32, scope: Editor.TextobjectScope, expected: ?[]const u8) !void {
    const query_cache = try syntax.QueryCache.create(std.testing.io, a, .{});
    defer query_cache.deinit();
    const syn = try syntax.create_file_type_static(a, lang, query_cache);
    defer syn.destroy();
    try syn.refresh_full(text);
    const found = parameter_textobject_range(syn.tree.?.getRootNode(), .{ .row = 0, .column = col }, scope);
    if (expected) |exp| {
        const found_range = found orelse return error.TestParameterNotFound;
        try std.testing.expectEqualStrings(exp, text[found_range.start_byte..found_range.end_byte]);
    } else try std.testing.expect(found == null);
}

test "parameter_textobject_range inside and around" {
    const text = "fn f(a: u8, b: u16) void { g(x, h(y, z)); }\n";
    try expect_parameter_textobject("zig", text, 8, .inside, "a: u8");
    try expect_parameter_textobject("zig", text, 8, .around, "a: u8, ");
    try expect_parameter_textobject("zig", text, 15, .inside, "b: u16");
    // the last parameter takes the separator before it
    try expect_parameter_textobject("zig", text, 15, .around, ", b: u16");
    try expect_parameter_textobject("zig", text, 34, .inside, "y");
    try expect_parameter_textobject("zig", text, 32, .inside, "h(y, z)");
    try expect_parameter_textobject("zig", text, 32, .around, ", h(y, z)");
    try expect_parameter_textobject("zig", text, 0, .inside, null);
}
