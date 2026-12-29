module yun::editor;

import std::core::dstring;
import yun::language;
import yun::text;

fn CommentSyntax comment_syntax(Language lang)
{
	switch (lang)
	{
		case Language.C3:
		case Language.C:
		case Language.CPP:
		case Language.JAVASCRIPT:
		case Language.TYPESCRIPT:
		case Language.TSX:
		case Language.JAVA:
		case Language.KOTLIN:
		case Language.SCALA:
		case Language.C_SHARP:
		case Language.GO:
		case Language.RUST:
		case Language.ODIN:
		case Language.V:
		case Language.SOL:
		case Language.DART:
		case Language.PHP:
		case Language.GLEAM:
		case Language.GLSL:
		case Language.HLSL:
		case Language.WGSL:
		case Language.SLANG:
		case Language.METAL:
		case Language.SCSS:
		case Language.SASS:
		case Language.LESS:
		case Language.HCL:
			return { .line = "//", .block_open = "/*", .block_close = "*/" };
		case Language.ZIG:
			return { .line = "//", .block_open = "", .block_close = "" };
		case Language.PYTHON:
		case Language.YAML:
		case Language.TOML:
		case Language.BASH:
		case Language.RUBY:
		case Language.R:
		case Language.ELIXIR:
		case Language.NIX:
		case Language.GRAPHQL:
		case Language.DOCKERFILE:
		case Language.INI:
			return { .line = "#", .block_open = "", .block_close = "" };
		case Language.NIM:
			return { .line = "#", .block_open = "#[", .block_close = "]#" };
		case Language.JULIA:
			return { .line = "#", .block_open = "#=", .block_close = "=#" };
		case Language.LUA:
			return { .line = "--", .block_open = "--[[", .block_close = "]]" };
		case Language.SQL:
			return { .line = "--", .block_open = "/*", .block_close = "*/" };
		case Language.HASKELL:
			return { .line = "--", .block_open = "{-", .block_close = "-}" };
		case Language.ERLANG:
			return { .line = "%", .block_open = "", .block_close = "" };
		case Language.LATEX:
			return { .line = "%", .block_open = "", .block_close = "" };
		case Language.CSS:
			return { .line = "", .block_open = "/*", .block_close = "*/" };
		case Language.HTML:
		case Language.XML:
		case Language.MARKDOWN:
		case Language.MARKDOWN_INLINE:
		case Language.VUE:
		case Language.HEEX:
			return { .line = "", .block_open = "<!--", .block_close = "-->" };
		default:
			return { };
	}
}

fn bool toggle_block_comment(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	Language lang,
	Allocator allocator,
	double now
)
{
	CommentSyntax syn = comment_syntax(lang);
	if (syn.block_open.len == 0 || syn.block_close.len == 0) return false;
	if (table.length() == 0) return false;
	usz start = 0;
	usz end   = 0;
	selection_range(*anchor, *cursor, &start, &end);
	bool had_selection = start < end;
	if (!had_selection)
	{
		usz line = table.line_of(*cursor);
		start = table.line_start(line);
		end = start + line_length_bytes(table, line);
		if (start == end) return false;
	}
	usz replace_start = start;
	usz replace_end   = end;
	usz content_start = start;
	usz inner_len     = end - start;
	bool wrapped      = false;
	if (end - start >= syn.block_open.len + syn.block_close.len && bytes_match(
		table,
		start,
		syn.block_open
	) && bytes_match(table, end - syn.block_close.len, syn.block_close))
	{
		wrapped = true;
		content_start = start + syn.block_open.len;
		inner_len = end - start - syn.block_open.len - syn.block_close.len;
	}
	else if (start >= syn.block_open.len && end + syn.block_close.len <= table.length() && bytes_match(
		table,
		start - syn.block_open.len,
		syn.block_open
	) && bytes_match(table, end, syn.block_close))
	{
		wrapped = true;
		replace_start = start - syn.block_open.len;
		replace_end = end + syn.block_close.len;
		content_start = start;
		inner_len = end - start;
	}
	DString out;
	out.init(allocator, (sz)((replace_end - replace_start) + syn.block_open.len + syn.block_close.len + 2));
	if (wrapped)
	{
		append_table_bytes(table, content_start, content_start + inner_len, &out);
	}
	else
	{
		out.append_bytes(syn.block_open.ptr[0:syn.block_open.len]);
		append_table_bytes(table, start, end, &out);
		out.append_bytes(syn.block_close.ptr[0:syn.block_close.len]);
	}
	history.break_coalescing();
	(void)history.replace(table, replace_start, replace_end - replace_start, out.str_view(), now);
	history.break_coalescing();
	usz inner_start = wrapped ? replace_start : replace_start + syn.block_open.len;
	if (had_selection)
	{
		*anchor = inner_start;
		*cursor = inner_start + inner_len;
	}
	else
	{
		*cursor = inner_start + inner_len;
		*anchor = *cursor;
	}
	out.free();
	return true;
}

fn bool toggle_line_comment(
	PieceTable* table,
	History* history,
	usz* cursor,
	usz* anchor,
	Language lang,
	Allocator allocator,
	double now
)
{
	CommentSyntax syn = comment_syntax(lang);
	if (syn.line.len == 0) return toggle_block_comment(table, history, cursor, anchor, lang, allocator, now);
	if (table.length() == 0) return false;
	LineSelection sel  = selected_lines(table, *anchor, *cursor);
	bool all_commented = true;
	bool any_nonempty  = false;
	for (usz line = sel.first_line; line <= sel.last_line; line++)
	{
		usz lstart = table.line_start(line);
		usz len    = line_length_bytes(table, line);
		if (len == 0) continue;
		any_nonempty = true;
		usz indent_end = 0;
		while (indent_end < len)
		{
			char c = table.byte_at(lstart + indent_end);
			if (c != ' ' && c != '\t') break;
			indent_end++;
		}
		if (!bytes_match(table, lstart + indent_end, syn.line))
		{
			all_commented = false;
			break;
		}
	}
	bool removing         = any_nonempty && all_commented;
	usz cursor_line       = table.line_of(*cursor);
	usz anchor_line       = table.line_of(*anchor);
	usz cursor_col        = line_byte_column(table, cursor_line, *cursor);
	usz anchor_col        = line_byte_column(table, anchor_line, *anchor);
	usz mapped_cursor_col = cursor_col;
	usz mapped_anchor_col = anchor_col;
	DString out;
	out.init(allocator, (sz)((sel.end - sel.start) + 16));
	bool changed = false;
	for (usz line = sel.first_line; line <= sel.last_line; line++)
	{
		usz lstart     = table.line_start(line);
		usz len        = line_length_bytes(table, line);
		bool has_nl    = line + 1 < table.line_count();
		usz indent_end = 0;
		while (indent_end < len)
		{
			char c = table.byte_at(lstart + indent_end);
			if (c != ' ' && c != '\t') break;
			indent_end++;
		}
		if (removing)
		{
			if (len > 0 && bytes_match(table, lstart + indent_end, syn.line))
			{
				usz after_prefix  = indent_end + syn.line.len;
				bool remove_space = after_prefix < len && table.byte_at(lstart + after_prefix) == ' ';
				usz remove_len    = syn.line.len + (remove_space ? 1 : 0);
				append_table_bytes(table, lstart, lstart + indent_end, &out);
				append_table_bytes(table, lstart + indent_end + remove_len, lstart + len, &out);
				changed = true;
				if (line == cursor_line)
				{
					if (cursor_col <= indent_end)
					{
						mapped_cursor_col = cursor_col;
					}
					else if (cursor_col < indent_end + remove_len)
					{
						mapped_cursor_col = indent_end;
					}
					else
					{
						mapped_cursor_col = cursor_col - remove_len;
					}
				}
				if (line == anchor_line)
				{
					if (anchor_col <= indent_end)
					{
						mapped_anchor_col = anchor_col;
					}
					else if (anchor_col < indent_end + remove_len)
					{
						mapped_anchor_col = indent_end;
					}
					else
					{
						mapped_anchor_col = anchor_col - remove_len;
					}
				}
			}
			else
			{
				append_table_bytes(table, lstart, lstart + len, &out);
			}
		}
		else
		{
			append_table_bytes(table, lstart, lstart + indent_end, &out);
			out.append_bytes(syn.line.ptr[0:syn.line.len]);
			out.append_char(' ');
			append_table_bytes(table, lstart + indent_end, lstart + len, &out);
			changed = true;
			if (line == cursor_line)
			{
				mapped_cursor_col = cursor_col < indent_end ? cursor_col : cursor_col + syn.line.len + 1;
			}
			if (line == anchor_line)
			{
				mapped_anchor_col = anchor_col < indent_end ? anchor_col : anchor_col + syn.line.len + 1;
			}
		}
		if (has_nl) out.append_char('\n');
	}
	if (!changed)
	{
		out.free();
		return false;
	}
	usz old_block_len = sel.end - sel.start;
	history.break_coalescing();
	usz new_end = history.replace(table, sel.start, old_block_len, out.str_view(), now);
	history.break_coalescing();
	*cursor = remap_block_offset(*cursor, sel.start, sel.end, new_end, table, cursor_line, mapped_cursor_col);
	*anchor = remap_block_offset(*anchor, sel.start, sel.end, new_end, table, anchor_line, mapped_anchor_col);
	out.free();
	return true;
}