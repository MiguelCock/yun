module yun::editor;

import std::collections::list;
import tree_sitter;
import yun::card;

struct FoldByteRange
{
	uint start;
	uint end;
}

fn String fold_node_type(TSNode node)
{
	char* raw = tree_sitter::ts_node_type(node);
	if (!raw) return "";
	usz len = 0;
	while (raw[len] != 0) len++;
	return (String)raw[0:len];
}

fn bool fold_skip_node(String type)
{
	return type.contains(
		"comment"
	) || type.contains(
		"string"
	) || type.contains("char_literal") || type.contains("character_literal") || type.contains("regex");
}

fn bool fold_block_node(String type)
{
	if (type.compare_to("block") == 0) return true;
	if (type.ends_with("_block")) return true;
	if (type.ends_with("_body")) return true;
	if (type.ends_with("_list") && (type.contains("declaration") || type.contains("statement")))
	{
		return true;
	}
	return false;
}

fn void fold_walk_tree(
	TSNode node,
	uint parent_start_row,
	bool has_parent,
	String text,
	List{FoldByteRange}* skips,
	List{FoldRange}* out
)
{
	if (tree_sitter::ts_node_is_null(node)) return;
	String type      = fold_node_type(node);
	uint start_byte  = tree_sitter::ts_node_start_byte(node);
	uint end_byte    = tree_sitter::ts_node_end_byte(node);
	TSPoint start_pt = tree_sitter::ts_node_start_point(node);
	TSPoint end_pt   = tree_sitter::ts_node_end_point(node);
	if (fold_skip_node(type))
	{
		if (end_byte > start_byte && start_byte < text.len && end_byte <= text.len)
		{
			skips.push({ .start = start_byte, .end = end_byte });
		}
		return;
	}
	if (fold_block_node(type) && end_byte > start_byte && start_byte < text.len && end_byte <= text.len)
	{
		char first           = text[start_byte];
		bool delimiter_block = first == '{' || first == '[' || first == '(';
		if (!delimiter_block)
		{
			usz start_line = has_parent && parent_start_row < start_pt.row ? (usz)parent_start_row : (usz)start_pt.row;
			usz end_line   = (usz)end_pt.row;
			if (end_pt.column == 0 && end_line > start_line) end_line--;
			if (end_line > start_line) out.push({ .start_line = start_line, .end_line = end_line });
		}
	}
	uint count = tree_sitter::ts_node_named_child_count(node);
	for (uint i = 0; i < count; i++)
	{
		TSNode child = tree_sitter::ts_node_named_child(node, i);
		fold_walk_tree(child, start_pt.row, true, text, skips, out);
	}
}

fn void fold_push_delimiter(List{FoldRange}* out, usz start_line, usz end_line)
{
	if (end_line > start_line) out.push({ .start_line = start_line, .end_line = end_line });
}

fn void fold_scan_delimiters(String text, List{FoldByteRange}* skips, List{FoldRange}* out)
{
	char[512] stack_char;
	usz[512] stack_line;
	usz depth = 0;
	usz line  = 0;
	usz si    = 0;
	for (usz i = 0; i < text.len; i++)
	{
		char c       = text[i];
		bool skipped = false;
		while (si < (usz)skips.len() && skips.entries[si].end <= (uint)i) si++;
		if (si < (usz)skips.len() && skips.entries[si].start <= (uint)i
			&& (uint)i < skips.entries[si].end) skipped = true;
		if (c == '\n')
		{
			line++;
			continue;
		}
		if (skipped) continue;
		if (c == '{' || c == '[' || c == '(')
		{
			if (depth < stack_char.len)
			{
				stack_char[depth] = c;
				stack_line[depth] = line;
				depth++;
			}
			continue;
		}
		if (c == '}' || c == ']' || c == ')')
		{
			if (depth == 0) continue;
			char open    = stack_char[depth - 1];
			bool matches = (open == '{' && c == '}') || (open == '[' && c == ']') || (open == '(' && c == ')');
			if (!matches) continue;
			depth--;
			fold_push_delimiter(out, stack_line[depth], line);
		}
	}
}

fn void fold_sort_ranges(List{FoldRange}* list)
{
	for (sz i = 1; i < list.len(); i++)
	{
		FoldRange cur = list.entries[i];
		sz j          = i - 1;
		while (j >= 0)
		{
			FoldRange prev = list.entries[j];
			bool after     = prev.start_line > cur.start_line
				|| (prev.start_line == cur.start_line && prev.end_line < cur.end_line);
			if (!after) break;
			list.entries[j + 1] = prev;
			j--;
		}
		list.entries[j + 1] = cur;
	}
}

fn void fold_dedupe_candidates(List{FoldRange}* list)
{
	sz write = 0;
	for (sz i = 0; i < list.len(); i++)
	{
		if (write > 0)
		{
			FoldRange prev = list.entries[write - 1];
			FoldRange cur  = list.entries[i];
			if (prev.start_line == cur.start_line && prev.end_line == cur.end_line) continue;
		}
		list.entries[write] = list.entries[i];
		write++;
	}
	list.size = write;
}