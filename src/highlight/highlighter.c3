module yun::highlight;

import libc;
import raylib6::rl;
import std::collections::list;
import std::core::mem;
import std::core::mem::alloc;
import tree_sitter;
import yun::language;
import yun::text;
import yun::theme;

fn SyntaxRole role_for_name(String name)
{
	if (name.starts_with("keyword.import")) return SyntaxRole.IMPORT;
	if (name.starts_with("keyword.type")) return SyntaxRole.TYPE_KEYWORD;
	if (name.starts_with("keyword.operator")) return SyntaxRole.OPERATOR;
	if (name.starts_with("keyword")) return SyntaxRole.KEYWORD;
	if (name.starts_with("conditional")) return SyntaxRole.KEYWORD;
	if (name.starts_with("repeat")) return SyntaxRole.KEYWORD;
	if (name.starts_with("storageclass")) return SyntaxRole.KEYWORD;
	if (name.starts_with("comment.documentation")) return SyntaxRole.DOC_COMMENT;
	if (name.starts_with("comment")) return SyntaxRole.COMMENT;
	if (name.starts_with("string.escape")) return SyntaxRole.ESCAPE;
	if (name.starts_with("string.special")) return SyntaxRole.ESCAPE;
	if (name.starts_with("string")) return SyntaxRole.STRING;
	if (name.starts_with("character")) return SyntaxRole.CHARACTER;
	if (name.starts_with("number")) return SyntaxRole.NUMBER;
	if (name.starts_with("float")) return SyntaxRole.NUMBER;
	if (name.starts_with("boolean")) return SyntaxRole.BOOLEAN;
	if (name.starts_with("constant.builtin")) return SyntaxRole.BUILTIN;
	if (name.starts_with("constant")) return SyntaxRole.CONSTANT;
	if (name.starts_with("type.builtin")) return SyntaxRole.BUILTIN;
	if (name.starts_with("type")) return SyntaxRole.TYPE;
	if (name.starts_with("structure")) return SyntaxRole.TYPE;
	if (name.starts_with("constructor")) return SyntaxRole.TYPE;
	if (name.starts_with("function.macro")) return SyntaxRole.MACRO;
	if (name.starts_with("function")) return SyntaxRole.FUNCTION;
	if (name.starts_with("method")) return SyntaxRole.FUNCTION;
	if (name.starts_with("variable.parameter")) return SyntaxRole.PARAMETER;
	if (name.starts_with("variable.member")) return SyntaxRole.PROPERTY;
	if (name.starts_with("variable.builtin")) return SyntaxRole.BUILTIN;
	if (name.starts_with("variable")) return SyntaxRole.VARIABLE;
	if (name.starts_with("property")) return SyntaxRole.PROPERTY;
	if (name.starts_with("field")) return SyntaxRole.PROPERTY;
	if (name.starts_with("operator")) return SyntaxRole.OPERATOR;
	if (name.starts_with("punctuation")) return SyntaxRole.PUNCTUATION;
	if (name.starts_with("attribute")) return SyntaxRole.ATTRIBUTE;
	if (name.starts_with("module.builtin")) return SyntaxRole.BUILTIN;
	if (name.starts_with("module")) return SyntaxRole.MODULE;
	if (name.starts_with("namespace")) return SyntaxRole.MODULE;
	if (name.starts_with("label")) return SyntaxRole.LABEL;
	if (name.starts_with("tag")) return SyntaxRole.TYPE;
	if (name.starts_with("escape")) return SyntaxRole.ESCAPE;
	if (name.starts_with("text.title")) return SyntaxRole.TITLE;
	if (name.starts_with("text.literal")) return SyntaxRole.LITERAL;
	if (name.starts_with("text.uri")) return SyntaxRole.URI;
	if (name.starts_with("text.reference")) return SyntaxRole.REFERENCE;
	if (name.starts_with("text.strong")) return SyntaxRole.STRONG;
	if (name.starts_with("text.emphasis")) return SyntaxRole.EMPHASIS;
	if (name.starts_with("error")) return SyntaxRole.ERROR;
	return SyntaxRole.NONE;
}

fn SyntaxRole role_for_capture(TSQuery* query, uint index)
{
	String name = query_capture_name(query, index);
	if (name.len == 0) return SyntaxRole.NONE;
	return role_for_name(name);
}

fn RLColor role_color(SyntaxRole role)
{
	Theme* t = theme::current();
	switch (role)
	{
		case SyntaxRole.KEYWORD:
			return t.syn_keyword;
		case SyntaxRole.STRING:
			return t.syn_string;
		case SyntaxRole.COMMENT:
			return t.syn_comment;
		case SyntaxRole.NUMBER:
			return t.syn_number;
		case SyntaxRole.TYPE:
			return t.syn_type;
		case SyntaxRole.FUNCTION:
			return t.syn_function;
		case SyntaxRole.CONSTANT:
			return t.syn_constant;
		case SyntaxRole.OPERATOR:
			return t.syn_operator;
		case SyntaxRole.PUNCTUATION:
			return t.syn_punctuation;
		case SyntaxRole.ATTRIBUTE:
			return t.syn_attribute;
		case SyntaxRole.MODULE:
			return t.syn_module;
		case SyntaxRole.LABEL:
			return t.syn_label;
		case SyntaxRole.BOOLEAN:
			return t.syn_boolean;
		case SyntaxRole.CHARACTER:
			return t.syn_character;
		case SyntaxRole.ESCAPE:
			return t.syn_escape;
		case SyntaxRole.PARAMETER:
			return t.syn_parameter;
		case SyntaxRole.PROPERTY:
			return t.syn_property;
		case SyntaxRole.BUILTIN:
			return t.syn_builtin;
		case SyntaxRole.MACRO:
			return t.syn_macro;
		case SyntaxRole.IMPORT:
			return t.syn_import;
		case SyntaxRole.TYPE_KEYWORD:
			return t.syn_keyword_type;
		case SyntaxRole.DOC_COMMENT:
			return t.syn_doc_comment;
		case SyntaxRole.ERROR:
			return t.diag_error;
		case SyntaxRole.TITLE:
			return t.syn_keyword;
		case SyntaxRole.EMPHASIS:
			return t.syn_attribute;
		case SyntaxRole.STRONG:
			return t.syn_type;
		case SyntaxRole.LITERAL:
			return t.syn_string;
		case SyntaxRole.URI:
			return theme::ensure_contrast(t.link, theme::blend(t.card_body, t.window_bg), 4.5f);
		case SyntaxRole.REFERENCE:
			return t.syn_function;
		case SyntaxRole.VARIABLE:
			return t.editor_text;
		case SyntaxRole.TEXT:
			return t.editor_text;
		case SyntaxRole.NONE:
			return t.editor_text;
	}
}

fn void highlight_text(Allocator allocator, language::Language language, String text, List{Span}* out)
{
	out.clear();
	if (language == language::Language.NONE || text.len == 0) return;
	TSQuery* query = query_for(language);
	if (!query) return;
	TSParser* parser = tree_sitter::ts_parser_new();
	if (!parser) return;
	if (!tree_sitter::ts_parser_set_language(parser, language::grammar_language(language)))
	{
		tree_sitter::ts_parser_delete(parser);
		return;
	}
	TSTree* tree = tree_sitter::ts_parser_parse_string(parser, null, (char*)text.ptr, (uint)text.len);
	if (tree)
	{
		List{Span} raw;
		raw.init(allocator);
		collect_highlights(query, tree_sitter::ts_tree_root_node(tree), text, 0, &raw);
		if (raw.len() > 1)
		{
			libc::qsort(raw.entries, (usz)raw.size, Span::size, &span_compare);
		}
		for (usz pos = 0; pos < text.len;)
		{
			SyntaxRole role = SyntaxRole.TEXT;
			uint best_size  = 0xFFFFFFFF;
			for (sz i = 0; i < raw.len(); i++)
			{
				Span span = raw.get(i);
				if (span.start > pos) break;
				if (span.end <= pos) continue;
				uint size = span.end - span.start;
				if (size <= best_size)
				{
					best_size = size;
					role = span.role;
				}
			}
			usz next = pos + 1;
			for (sz i = 0; i < raw.len(); i++)
			{
				Span span = raw.get(i);
				if (span.start > pos && span.start < next) next = span.start;
				if (span.start <= pos && span.end > pos && span.end < next) next = span.end;
			}
			if (out.len() > 0 && out.get(out.len() - 1).role == role && out.get(out.len() - 1).end == pos)
			{
				out.get_ref(out.len() - 1).end = (uint)next;
			}
			else
			{
				out.push({ .start = (uint)pos, .end = (uint)next, .role = role });
			}
			pos = next;
		}
		raw.free();
		tree_sitter::ts_tree_delete(tree);
	}
	tree_sitter::ts_parser_delete(parser);
}

fn Highlighter* create(Allocator allocator, PieceTable* table, String path)
{
	language::Language language = language::language_for_path(path);
	if (language == language::Language.NONE) return null;

	TSQuery* query = query_for(language);
	if (!query) return null;

	Highlighter* highlighter = alloc::new(allocator, Highlighter);
	highlighter.language = language;
	highlighter.allocator = allocator;
	highlighter.table = table;
	highlighter.query = query;
	highlighter.source = "";
	highlighter.source_data = null;
	highlighter.source_capacity = 0;
	highlighter.tree = null;
	highlighter.has_tree = false;
	highlighter.dirty = true;
	highlighter.run_cursor = 0;
	highlighter.semantic_cursor = 0;
	highlighter.last_line_start = 0;
	highlighter.parsed_table_id = 0;
	highlighter.parsed_edit_count = 0;
	highlighter.spans.init(allocator);
	highlighter.semantic_spans.init(allocator);
	highlighter.main_stack.init(allocator);
	highlighter.semantic_stack.init(allocator);
	highlighter.parser = tree_sitter::ts_parser_new();
	if (!highlighter.parser)
	{
		highlighter.spans.free();
		alloc::free(allocator, highlighter);
		return null;
	}
	if (!tree_sitter::ts_parser_set_language(highlighter.parser, language::grammar_language(language)))
	{
		tree_sitter::ts_parser_delete(highlighter.parser);
		highlighter.spans.free();
		alloc::free(allocator, highlighter);
		return null;
	}
	return highlighter;
}

fn void destroy(Highlighter* highlighter, Allocator allocator)
{
	if (!highlighter) return;
	if (highlighter.tree) tree_sitter::ts_tree_delete(highlighter.tree);
	if (highlighter.parser) tree_sitter::ts_parser_delete(highlighter.parser);
	if (highlighter.source_data) alloc::free(allocator, highlighter.source_data);
	highlighter.spans.free();
	highlighter.semantic_spans.free();
	highlighter.main_stack.free();
	highlighter.semantic_stack.free();
	alloc::free(allocator, highlighter);
}

fn void shutdown()
{
	for (int i = 0; i < language::LANGUAGE_COUNT; i++)
	{
		if (query_cache[i])
		{
			tree_sitter::ts_query_delete(query_cache[i]);
			query_cache[i] = null;
		}
		if (injection_cache[i])
		{
			tree_sitter::ts_query_delete(injection_cache[i]);
			injection_cache[i] = null;
		}
		if (injection_parsers[i])
		{
			tree_sitter::ts_parser_delete(injection_parsers[i]);
			injection_parsers[i] = null;
		}
		query_loaded[i] = false;
		injection_loaded[i] = false;
	}
}

fn void Highlighter.mark_dirty(&self)
{
	self.dirty = true;
	self.semantic_spans.clear();
}

fn void Highlighter.rebuild_spans(&self)
{
	self.spans.clear();
	if (!self.has_tree || !self.query) return;

	collect_spans(self.allocator, self.language, self.tree, self.source, 0, &self.spans, 0);

	if (self.spans.len() > 1)
	{
		libc::qsort(self.spans.entries, (usz)self.spans.size, Span::size, &span_compare);
	}
}

fn SyntaxRole role_for_semantic_token(String name)
{
	if (name.compare_to("type") == 0) return SyntaxRole.TYPE;
	if (name.compare_to("struct") == 0) return SyntaxRole.TYPE;
	if (name.compare_to("interface") == 0) return SyntaxRole.TYPE;
	if (name.compare_to("enumMember") == 0) return SyntaxRole.CONSTANT;
	if (name.compare_to("function") == 0) return SyntaxRole.FUNCTION;
	if (name.compare_to("method") == 0) return SyntaxRole.FUNCTION;
	if (name.compare_to("macro") == 0) return SyntaxRole.MACRO;
	if (name.compare_to("decorator") == 0) return SyntaxRole.ATTRIBUTE;
	if (name.compare_to("namespace") == 0) return SyntaxRole.MODULE;
	if (name.compare_to("property") == 0) return SyntaxRole.PROPERTY;
	if (name.compare_to("parameter") == 0) return SyntaxRole.PARAMETER;
	return SyntaxRole.NONE;
}

fn void Highlighter.set_semantic_spans(&self, List{Span}* spans)
{
	self.semantic_spans.free();
	self.semantic_spans = *spans;
	if (self.semantic_spans.len() > 1)
	{
		libc::qsort(self.semantic_spans.entries, (usz)self.semantic_spans.size, Span::size, &span_compare);
	}
	self.run_cursor = 0;
	self.semantic_cursor = 0;
}

fn void Highlighter.ensure_source_capacity(&self, usz len)
{
	usz required = len + 1;
	if (required <= self.source_capacity) return;
	usz capacity = self.source_capacity > 0 ? self.source_capacity : 256;
	while (capacity < required) capacity *= 2;
	char* data = (char*)alloc::realloc(self.allocator, self.source_data, (sz)capacity);
	self.source_data = data;
	self.source_capacity = capacity;
}

fn bool Highlighter.source_matches(&self, PieceTable* table)
{
	if (!table || !self.source_data) return false;
	return self.parsed_table_id == table.identity && self.parsed_edit_count == table.edit_count
		&& self.source.len == table.length();
}

fn void Highlighter.ensure_parsed(&self)
{
	if (!self.dirty && self.has_tree) return;
	if (!self.table)
	{
		self.dirty = false;
		return;
	}
	usz table_id = self.table.identity;
	usz edits    = self.table.edit_count;
	if (self.has_tree && self.parsed_table_id == table_id && self.parsed_edit_count == edits)
	{
		self.dirty = false;
		return;
	}

	bool incremental        = self.has_tree && self.parsed_table_id == table_id && self.parsed_edit_count + 1 == edits
		&& self.source_data != null;
	bool parsed_incremental = false;
	if (incremental)
	{
		TextEditInfo edit = self.table.last_edit;
		usz old_total     = self.source.len;
		usz start         = edit.start_byte;
		usz old_end       = edit.old_end_byte;
		usz new_end       = edit.new_end_byte;
		bool valid        = start <= old_end && old_end <= old_total && new_end >= start
			&& self.table.length() == old_total - (old_end - start) + (new_end - start);
		if (valid)
		{
			usz new_total = self.table.length();
			self.ensure_source_capacity(new_total);
			if (old_end < old_total || new_end != old_end)
			{
				mem::move(self.source_data + new_end, self.source_data + old_end, (sz)(old_total - old_end));
			}
			usz inserted_len = new_end - start;
			if (inserted_len > 0) self.table.copy_into(start, inserted_len, self.source_data + start);
			self.source_data[new_total] = 0;
			self.source = (String)self.source_data[:new_total];
			TSInputEdit tree_edit = {
				.start_byte = (uint)start,
				.old_end_byte = (uint)old_end,
				.new_end_byte = (uint)new_end,
				.start_point = { .row = edit.start_row, .column = edit.start_column },
				.old_end_point = { .row = edit.old_end_row, .column = edit.old_end_column },
				.new_end_point = { .row = edit.new_end_row, .column = edit.new_end_column },
			};
			tree_sitter::ts_tree_edit(self.tree, &tree_edit);
			TSTree* old_tree = self.tree;
			TSTree* parsed = tree_sitter::ts_parser_parse_string(
				self.parser,
				old_tree,
				self.source_data,
				(uint)new_total
			);
			if (old_tree && parsed != old_tree) tree_sitter::ts_tree_delete(old_tree);
			self.tree = parsed;
			self.has_tree = parsed != null;
			parsed_incremental = true;
		}
	}

	if (!parsed_incremental)
	{
		usz len = self.table.length();
		self.ensure_source_capacity(len);
		if (len > 0)
		{
			self.table.copy_into(0, len, self.source_data);
			self.source_data[len] = 0;
			self.source = (String)self.source_data[:len];
		}
		else
		{
			self.source_data[0] = 0;
			self.source = "";
		}
		if (self.tree)
		{
			tree_sitter::ts_tree_delete(self.tree);
			self.tree = null;
		}
		self.tree = tree_sitter::ts_parser_parse_string(self.parser, null, self.source_data, (uint)self.source.len);
		self.has_tree = self.tree != null;
	}

	self.rebuild_spans();
	self.dirty = false;
	self.parsed_table_id = table_id;
	self.parsed_edit_count = edits;
}

fn TSTree* Highlighter.tree_for_folding(&self)
{
	bool was_dirty = self.dirty;
	self.ensure_parsed();
	self.dirty = was_dirty;
	return self.has_tree ? self.tree : null;
}

fn void Highlighter.begin_runs(&self)
{
	self.run_cursor = 0;
	self.semantic_cursor = 0;
	self.last_line_start = 0;
}

fn void Highlighter.runs_for_line(&self, usz line_start, usz line_end, List{Span}* out)
{
	out.clear();
	if (line_end <= line_start) return;
	if (!self.main_stack.is_initialized())
	{
		if (self.allocator)
		{
			self.main_stack.init(self.allocator);
		}
		else
		{
			self.main_stack.init(tmem);
		}
	}
	if (!self.semantic_stack.is_initialized())
	{
		if (self.allocator)
		{
			self.semantic_stack.init(self.allocator);
		}
		else
		{
			self.semantic_stack.init(tmem);
		}
	}

	if (self.run_cursor < 0 || (usz)self.run_cursor > (usz)self.spans.len() || line_start < self.last_line_start)
	{
		self.run_cursor = 0;
		self.semantic_cursor = 0;
	}
	self.last_line_start = line_start;

	while (self.run_cursor < self.spans.len() && (usz)self.spans[self.run_cursor].end <= line_start)
	{
		self.run_cursor++;
	}

	sz first = self.run_cursor;
	sz last  = first;
	while (last < self.spans.len() && (usz)self.spans[last].start < line_end) last++;

	if (self.semantic_cursor < 0 || (usz)self.semantic_cursor > (usz)self.semantic_spans.len())
	{
		self.semantic_cursor = 0;
	}
	while (self.semantic_cursor < self.semantic_spans.len()
		&& (usz)self.semantic_spans[self.semantic_cursor].end <= line_start)
	{
		self.semantic_cursor++;
	}
	sz semantic_first = self.semantic_cursor;
	sz semantic_last  = semantic_first;
	while (semantic_last < self.semantic_spans.len()
		&& (usz)self.semantic_spans[semantic_last].start < line_end) semantic_last++;

	self.main_stack.clear();
	self.semantic_stack.clear();
	sz mi   = first;
	sz si   = semantic_first;
	usz pos = line_start;
	while (pos < line_end)
	{
		while (mi < last && (usz)self.spans[mi].start <= pos)
		{
			if ((usz)self.spans[mi].end > pos) self.main_stack.push(mi);
			mi++;
		}
		while (self.main_stack.len() > 0 && (usz)self.spans[self.main_stack[self.main_stack.len() - 1]].end <= pos)
		{
			(void)self.main_stack.pop();
		}
		while (si < semantic_last && (usz)self.semantic_spans[si].start <= pos)
		{
			if ((usz)self.semantic_spans[si].end > pos) self.semantic_stack.push(si);
			si++;
		}
		while (self.semantic_stack.len() > 0
			&& (usz)self.semantic_spans[self.semantic_stack[self.semantic_stack.len() - 1]].end <= pos)
		{
			(void)self.semantic_stack.pop();
		}

		SyntaxRole role = SyntaxRole.TEXT;
		if (self.main_stack.len() > 0)
		{
			role = self.spans[self.main_stack[self.main_stack.len() - 1]].role;
		}
		if (self.semantic_stack.len() > 0)
		{
			role = self.semantic_spans[self.semantic_stack[self.semantic_stack.len() - 1]].role;
		}

		usz next = line_end;
		if (mi < last)
		{
			usz s = (usz)self.spans[mi].start;
			if (s > pos && s < next) next = s;
		}
		if (self.main_stack.len() > 0)
		{
			usz e = (usz)self.spans[self.main_stack[self.main_stack.len() - 1]].end;
			if (e > pos && e < next) next = e;
		}
		if (si < semantic_last)
		{
			usz s = (usz)self.semantic_spans[si].start;
			if (s > pos && s < next) next = s;
		}
		if (self.semantic_stack.len() > 0)
		{
			usz e = (usz)self.semantic_spans[self.semantic_stack[self.semantic_stack.len() - 1]].end;
			if (e > pos && e < next) next = e;
		}
		if (next <= pos) next = pos + 1;
		if (out.len() > 0 && (*out)[out.len() - 1].role == role)
		{
			(*out)[out.len() - 1].end = (uint)next;
		}
		else
		{
			out.push({ .start = (uint)pos, .end = (uint)next, .role = role });
		}
		pos = next;
	}
}