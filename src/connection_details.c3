module yun::connection_details;

import std::collections::list;
import std::core::mem::alloc;
import std::io::file;
import yun::card;
import yun::project;
import yun::symbols;

const int MAX_SYMBOLS       = 32;
const int MAX_USAGES        = 20;
const int MAX_SCAN_BYTES    = 4u * 1024u * 1024u;
const int MAX_CLAUSE_NAMES  = 64;
const int PREVIEW_MAX       = 120;
const int MAX_ALIAS_SEGMENT = 160;

struct ClauseName
{
	String name;
	String local_name;
}

struct DetailUsage
{
	usz line;
	usz column;
	String preview;
	String source_path;
	usz token_offset;
	usz token_len;
}

struct DetailSymbol
{
	String name;
	String alias_name;
	String kind;
	String target_path;
	usz line;
	usz column;
	bool has_target;
	bool module_fallback;
	List{DetailUsage} usages;
}

enum DetailImportKind : int
{
	UNKNOWN,
	NAMED,
	MODULE,
	NAMESPACE,
	WILDCARD,
	FILE,
	ASSET,
	SIDEEFFECT,
}

struct Details
{
	List{DetailSymbol} symbols;
	int total_usages;
	int used_symbols;
	DetailImportKind import_kind;
	bool named;
	bool external;
	bool indexed;
}

fn String Details.scope_label(&self)
{
	switch (self.import_kind)
	{
		case DetailImportKind.NAMED:
			return "named imports";
		case DetailImportKind.MODULE:
			return "module exports";
		case DetailImportKind.NAMESPACE:
			return "namespace exports";
		case DetailImportKind.WILDCARD:
			return "wildcard imports";
		case DetailImportKind.FILE:
			return "file dependency";
		case DetailImportKind.ASSET:
			return "asset reference";
		case DetailImportKind.SIDEEFFECT:
			return "side-effect import";
		case DetailImportKind.UNKNOWN:
			return self.named ? "named imports" : "module exports";
	}
}

fn bool Details.is_file_dependency(&self)
{
	return self.import_kind == DetailImportKind.FILE || self.import_kind == DetailImportKind.ASSET
		|| self.import_kind == DetailImportKind.SIDEEFFECT;
}

fn bool is_ident_start(char c)
{
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_' || c == '$' || (c & 0x80) != 0;
}

fn bool is_ident_char(char c)
{
	return is_ident_start(c) || (c >= '0' && c <= '9');
}

fn char lower_ascii(char c)
{
	return c >= 'A' && c <= 'Z' ? (char)(c + 32) : c;
}

fn bool equals_ignore_case(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		if (lower_ascii(a[i]) != lower_ascii(b[i])) return false;
	}
	return true;
}

fn String trim_view(String text)
{
	usz start = 0;
	while (start < text.len
		&& (text[start] == ' ' || text[start] == '\t' || text[start] == '\r' || text[start] == '\n')) start++;
	usz end = text.len;
	while (end > start
		&& (text[end - 1] == ' ' || text[end - 1] == '\t' || text[end - 1] == '\r' || text[end - 1] == '\n')) end--;
	return text[start:end - start];
}

fn String ext_of(String path)
{
	usz cut = path.len;
	while (cut > 0)
	{
		cut--;
		if (path[cut] == '/' || path[cut] == '\\') return "";
		if (path[cut] == '.') return path[cut + 1:path.len - cut - 1];
	}
	return "";
}

fn bool ext_is(String path, String a, String b)
{
	String ext = ext_of(path);
	return equals_ignore_case(ext, a) || (b.len > 0 && equals_ignore_case(ext, b));
}

fn bool is_keyword(String token)
{
	String[] words = {
		"as", "from", "import", "use", "using", "static", "type", "pub", "self", "super", "crate",
		"extern", "default", "require", "export", "module", "package", "include", "fn", "let", "mut",
		"ref", "in", "of", "new", "class", "struct", "enum", "interface", "const", "var", "void", "int",
		"bool", "char", "float", "double", "string", "return", "true", "false", "null", "nil", "and",
		"not", "operator", "template", "typename", "where", "impl", "trait", "mod"
	};
	for (usz i = 0; i < words.len; i++)
	{
		if (token.compare_to(words[i]) == 0) return true;
	}
	return false;
}

fn String kind_label(symbols::SymbolKind kind)
{
	switch (kind)
	{
		case symbols::SymbolKind.FUNCTION:
			return "fn";
		case symbols::SymbolKind.METHOD:
			return "method";
		case symbols::SymbolKind.CLASS:
			return "class";
		case symbols::SymbolKind.TYPE:
			return "type";
		case symbols::SymbolKind.ENUM:
			return "enum";
		case symbols::SymbolKind.CONST:
			return "const";
		case symbols::SymbolKind.VARIABLE:
			return "var";
	}
}

fn void ClauseName.destroy(&self, Allocator allocator)
{
	if (self.name.len) self.name.free(allocator);
	if (self.local_name.len) self.local_name.free(allocator);
}

fn bool ClauseName.matches(&self, String symbol)
{
	return self.name.compare_to(symbol) == 0;
}

fn void DetailUsage.destroy(&self, Allocator allocator)
{
	if (self.preview.len) self.preview.free(allocator);
	if (self.source_path.len) self.source_path.free(allocator);
}

fn void DetailUsage.copy_into(&self, Allocator allocator, DetailUsage* out)
{
	out.line = self.line;
	out.column = self.column;
	out.preview = self.preview.len > 0 ? self.preview.copy(allocator) : "";
	out.source_path = self.source_path.len > 0 ? self.source_path.copy(allocator) : "";
	out.token_offset = self.token_offset;
	out.token_len = self.token_len;
}

fn void DetailSymbol.destroy(&self, Allocator allocator)
{
	if (self.name.len) self.name.free(allocator);
	if (self.alias_name.len) self.alias_name.free(allocator);
	if (self.kind.len) self.kind.free(allocator);
	if (self.target_path.len) self.target_path.free(allocator);
	for (sz i = 0; i < self.usages.len(); i++) self.usages.get_ref(i).destroy(allocator);
	self.usages.free();
}

fn void Details.merge_from(&self, Allocator allocator, Details* other)
{
	if (!other) return;
	for (sz i = 0; i < other.symbols.len(); i++)
	{
		DetailSymbol* src      = &other.symbols[i];
		DetailSymbol* existing = null;
		for (sz e = 0; e < self.symbols.len(); e++)
		{
			DetailSymbol* candidate = self.symbols.get_ref(e);
			if (candidate.has_target != src.has_target) continue;
			if (candidate.name.compare_to(src.name) != 0) continue;
			if (candidate.kind.compare_to(src.kind) != 0) continue;
			if (candidate.target_path.compare_to(src.target_path) != 0) continue;
			existing = candidate;
			break;
		}
		if (existing)
		{
			existing.module_fallback = existing.module_fallback || src.module_fallback;
			for (sz u = 0; u < src.usages.len(); u++)
			{
				DetailUsage copy;
				src.usages.get(u).copy_into(allocator, &copy);
				existing.usages.push(copy);
			}
			continue;
		}
		DetailSymbol detail;
		detail.name = src.name.len > 0 ? src.name.copy(allocator) : "";
		detail.alias_name = src.alias_name.len > 0 ? src.alias_name.copy(allocator) : "";
		detail.kind = src.kind.len > 0 ? src.kind.copy(allocator) : "";
		detail.target_path = src.target_path.len > 0 ? src.target_path.copy(allocator) : "";
		detail.line = src.line;
		detail.column = src.column;
		detail.has_target = src.has_target;
		detail.module_fallback = src.module_fallback;
		detail.usages.init(allocator);
		for (sz u = 0; u < src.usages.len(); u++)
		{
			DetailUsage copy;
			src.usages.get(u).copy_into(allocator, &copy);
			detail.usages.push(copy);
		}
		self.symbols.push(detail);
	}
	if (self.import_kind == DetailImportKind.UNKNOWN) self.import_kind = other.import_kind;
	self.named = self.named || other.named;
	self.external = self.external || other.external;
	self.indexed = self.indexed || other.indexed;
	self.used_symbols = 0;
	self.total_usages = 0;
	for (sz i = 0; i < self.symbols.len(); i++)
	{
		DetailSymbol* detail = self.symbols.get_ref(i);
		self.total_usages += (int)detail.usages.len();
		if (detail.usages.len() > 0) self.used_symbols++;
	}
}

fn void Details.clear(&self, Allocator allocator)
{
	for (sz i = 0; i < self.symbols.len(); i++) self.symbols.get_ref(i).destroy(allocator);
	self.symbols.clear();
	self.total_usages = 0;
	self.used_symbols = 0;
	self.import_kind = DetailImportKind.UNKNOWN;
	self.named = false;
	self.external = false;
	self.indexed = false;
}

fn void Details.init(&self, Allocator allocator)
{
	self.symbols.init(allocator);
	self.total_usages = 0;
	self.used_symbols = 0;
	self.import_kind = DetailImportKind.UNKNOWN;
	self.named = false;
	self.external = false;
	self.indexed = false;
}

fn void Details.destroy(&self, Allocator allocator)
{
	self.clear(allocator);
	self.symbols.free();
}

fn String line_text(String source, usz line, Allocator allocator)
{
	usz current = 0;
	usz start   = 0;
	for (usz i = 0; i <= source.len; i++)
	{
		if (i == source.len || source[i] == '\n')
		{
			if (current == line)
			{
				usz end = i;
				if (end > start && source[end - 1] == '\r') end--;
				return source[start:end - start].copy(allocator);
			}
			current++;
			start = i + 1;
		}
	}
	return "";
}

fn bool contains_identifier(String line, String name)
{
	if (name.len == 0) return false;
	for (usz i = 0; i < line.len; i++)
	{
		if (line[i] != name[0]) continue;
		if (i > 0 && is_ident_char(line[i - 1])) continue;
		if (i + name.len > line.len) continue;
		if (line[i:name.len].compare_to(name) != 0) continue;
		if (i + name.len < line.len && is_ident_char(line[i + name.len])) continue;
		return true;
	}
	return false;
}

fn usz find_word(String text, String word, usz from)
{
	if (word.len == 0) return text.len;
	for (usz i = from; i + word.len <= text.len; i++)
	{
		if (i > 0 && is_ident_char(text[i - 1])) continue;
		if (text[i:word.len].compare_to(word) != 0) continue;
		if (i + word.len < text.len && is_ident_char(text[i + word.len])) continue;
		return i;
	}
	return text.len;
}

fn String first_identifier(String text, usz* offset)
{
	usz i = *offset;
	while (i < text.len && !is_ident_start(text[i])) i++;
	usz start = i;
	while (i < text.len && is_ident_char(text[i])) i++;
	*offset = i;
	if (i == start) return "";
	return text[start:i - start];
}

fn String last_identifier(String text)
{
	String result = "";
	usz i         = 0;
	while (i < text.len)
	{
		if (!is_ident_start(text[i]))
		{
			i++;
			continue;
		}
		usz start = i;
		while (i < text.len && is_ident_char(text[i])) i++;
		result = text[start:i - start];
	}
	return result;
}

fn void clause_push(Allocator allocator, List{ClauseName}* out, String name, String local_name)
{
	if (name.len == 0 || name.compare_to("*") == 0) return;
	if (is_keyword(name)) return;
	for (sz i = 0; i < out.len(); i++)
	{
		ClauseName existing = out.get(i);
		if (existing.name.compare_to(name) == 0) return;
	}
	ClauseName entry;
	entry.name = name.copy(allocator);
	entry.local_name = local_name.len > 0 && local_name.compare_to(name) != 0 ? local_name.copy(allocator) : "";
	out.push(entry);
}

fn void parse_segment(Allocator allocator, List{ClauseName}* out, String segment, bool assignment_form)
{
	String text = trim_view(segment);
	if (text.len == 0 || text.len > MAX_ALIAS_SEGMENT) return;
	usz semicolon = text.len;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == ';')
		{
			semicolon = i;
			break;
		}
	}
	text = trim_view(text[0:semicolon]);

	String name       = "";
	String local_name = "";

	usz as_pos = find_word(text, "as", 0);
	usz arrow  = text.len;
	for (usz i = 0; i + 2 <= text.len; i++)
	{
		if (text[i] == '=' && text[i + 1] == '>')
		{
			arrow = i;
			break;
		}
	}
	usz eq = text.len;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '=')
		{
			eq = i;
			break;
		}
	}

	if (as_pos < text.len)
	{
		name = last_identifier(text[0:as_pos]);
		usz at = as_pos + 2;
		local_name = first_identifier(text, &at);
	}
	else if (arrow < text.len)
	{
		name = last_identifier(text[0:arrow]);
		usz at = arrow + 2;
		local_name = first_identifier(text, &at);
	}
	else if (assignment_form && eq < text.len)
	{
		usz at = 0;
		local_name = first_identifier(text, &at);
		name = last_identifier(text[eq + 1:text.len - eq - 1]);
	}
	else
	{
		name = last_identifier(text);
	}
	clause_push(allocator, out, name, local_name);
}

fn void split_segments(Allocator allocator, List{ClauseName}* out, String text, bool assignment_form)
{
	usz start = 0;
	for (usz i = 0; i <= text.len; i++)
	{
		if (i == text.len || text[i] == ',')
		{
			parse_segment(allocator, out, text[start:i - start], assignment_form);
			start = i + 1;
		}
	}
}

fn void parse_braces(Allocator allocator, List{ClauseName}* out, String text)
{
	usz open = text.len;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '{')
		{
			open = i;
			break;
		}
	}
	if (open == text.len) return;
	usz close = text.len;
	for (usz i = open + 1; i < text.len; i++)
	{
		if (text[i] == '}')
		{
			close = i;
			break;
		}
	}
	if (close == text.len) return;
	split_segments(allocator, out, text[open + 1:close - open - 1], false);
}

fn void parse_from_clause(Allocator allocator, List{ClauseName}* out, String text)
{
	usz at = find_word(text, "from", 0);
	if (at == text.len) return;
	usz import_at = find_word(text, "import", at + 4);
	if (import_at == text.len) return;
	String rest = trim_view(text[import_at + 6:text.len - import_at - 6]);
	if (rest.len > 0 && rest[0] == '(')
	{
		rest = rest[1:rest.len - 1];
		usz close = rest.len;
		for (usz i = 0; i < rest.len; i++)
		{
			if (rest[i] == ')')
			{
				close = i;
				break;
			}
		}
		rest = rest[0:close];
	}
	split_segments(allocator, out, rest, false);
}

fn void parse_import_default(Allocator allocator, List{ClauseName}* out, List{ClauseName}* aliases, String text)
{
	if (!text.starts_with("import")) return;
	usz from = find_word(text, "from", 0);
	if (from == text.len) return;
	String head = trim_view(text[7:from - 7]);
	if (head.len == 0) return;
	usz brace = head.len;
	for (usz i = 0; i < head.len; i++)
	{
		if (head[i] == '{' || head[i] == ',')
		{
			brace = i;
			break;
		}
	}
	head = trim_view(head[0:brace]);
	if (head.len == 0) return;
	if (head[0] == '*')
	{
		usz as_pos = find_word(head, "as", 0);
		if (as_pos < head.len)
		{
			usz at         = as_pos + 2;
			String ns_name = first_identifier(head, &at);
			clause_push(allocator, aliases, ns_name, "");
		}
		return;
	}
	usz at      = 0;
	String name = first_identifier(head, &at);
	if (name.len == 0) return;
	if (name.compare_to("type") == 0)
	{
		name = first_identifier(head, &at);
	}
	clause_push(allocator, out, name, "");
}

fn void parse_python_module_alias(Allocator allocator, List{ClauseName}* aliases, String text)
{
	if (!text.starts_with("import")) return;
	usz from = find_word(text, "from", 0);
	if (from < text.len) return;
	String rest = trim_view(text[6:text.len - 6]);
	usz as_pos  = find_word(rest, "as", 0);
	if (as_pos == rest.len) return;
	usz at         = as_pos + 2;
	String ns_name = first_identifier(rest, &at);
	clause_push(allocator, aliases, ns_name, "");
}

fn void parse_go_module_alias(Allocator allocator, List{ClauseName}* aliases, String text)
{
	if (!text.starts_with("import")) return;
	String rest = trim_view(text[6:text.len - 6]);
	if (rest.len > 0 && rest[0] == '(') return;
	usz quote = rest.len;
	for (usz i = 0; i < rest.len; i++)
	{
		if (rest[i] == '"' || rest[i] == '`')
		{
			quote = i;
			break;
		}
	}
	if (quote == rest.len) return;
	String head = trim_view(rest[0:quote]);
	if (head.len == 0) return;
	usz at         = 0;
	String ns_name = first_identifier(head, &at);
	if (ns_name.len == 0 || ns_name.compare_to("_") == 0 || ns_name.compare_to(".") == 0) return;
	clause_push(allocator, aliases, ns_name, "");
}

fn void parse_rust_clause(Allocator allocator, List{ClauseName}* out, String text)
{
	usz use_pos = find_word(text, "use", 0);
	if (use_pos == text.len) return;
	String rest = trim_view(text[use_pos + 3:text.len - use_pos - 3]);
	if (rest.len == 0 || rest[0] == '{') return;
	for (usz i = 0; i < rest.len; i++)
	{
		if (rest[i] == '*') return;
	}
	if (contains_identifier(rest, "self") && !contains_identifier(rest, "{")) return;
	parse_segment(allocator, out, rest, false);
}

fn void parse_dotted_clause(Allocator allocator, List{ClauseName}* out, String text, bool assignment_form)
{
	if (assignment_form)
	{
		parse_segment(allocator, out, text, true);
		return;
	}
	usz at      = find_word(text, "as", 0);
	String head = at < text.len ? text[0:at] : text;
	String name = last_identifier(head);
	if (name.len == 0 || name.compare_to("_") == 0) return;
	String local_name = "";
	if (at < text.len)
	{
		usz offset = at + 2;
		local_name = first_identifier(text, &offset);
	}
	clause_push(allocator, out, name, local_name);
}


fn bool source_line_bounds(String source, usz line, usz* out_start, usz* out_end, usz* out_next)
{
	usz current = 0;
	usz start   = 0;
	for (usz i = 0; i <= source.len; i++)
	{
		if (i == source.len || source[i] == '\n')
		{
			if (current == line)
			{
				usz end = i;
				if (end > start && source[end - 1] == '\r') end--;
				*out_start = start;
				*out_end = end;
				*out_next = i;
				return true;
			}
			current++;
			start = i + 1;
		}
	}
	return false;
}

fn bool line_starts_import(String line)
{
	String[] tokens = {
		"import", "from", "use", "using", "require", "require_relative", "include", "#include",
		"#import", "source", "load", "@import", "@use", "@forward", "part", "extern", "export",
		"package", "mod", "alias_name", "open", "loadfile", "dofile", "<script", "<link", "src=", "href="
	};
	for (usz i = 0; i < tokens.len; i++)
	{
		if (line.starts_with(tokens[i])) return true;
	}
	return false;
}

fn bool line_ends_backslash(String line)
{
	return line.len > 0 && line[line.len - 1] == '\\';
}

fn void scan_line_delimiters(String line, int* depth, bool* saw_semi)
{
	bool single   = false;
	bool double_q = false;
	bool tick     = false;
	for (usz i = 0; i < line.len; i++)
	{
		char c = line[i];
		if (single)
		{
			if (c == '\\')
			{
				i++;
			}
			else if (c == '\'')
			{
				single = false;
			}
			continue;
		}
		if (double_q)
		{
			if (c == '\\')
			{
				i++;
			}
			else if (c == '"')
			{
				double_q = false;
			}
			continue;
		}
		if (tick)
		{
			if (c == '\\')
			{
				i++;
			}
			else if (c == '`')
			{
				tick = false;
			}
			continue;
		}
		if (c == '/' && i + 1 < line.len && line[i + 1] == '/') break;
		if (c == '\'')
		{
			single = true;
		}
		else if (c == '"')
		{
			double_q = true;
		}
		else if (c == '`')
		{
			tick = true;
		}
		else if (c == '(' || c == '[' || c == '{')
		{
			(*depth)++;
		}
		else if (c == ')' || c == ']' || c == '}')
		{
			(*depth)--;
		}
		else if (c == ';')
		{
			*saw_semi = true;
		}
	}
}

fn String statement_text(Allocator allocator, String source, usz import_line, usz* out_start_line, usz* out_end_line)
{
	usz start_line  = import_line;
	usz line_count  = 0;
	usz probe_start = 0;
	usz probe_end   = 0;
	usz probe_next  = 0;
	while (source_line_bounds(source, line_count, &probe_start, &probe_end, &probe_next)) line_count++;
	if (line_count == 0) return "";
	if (import_line >= line_count) import_line = line_count - 1;
	start_line = import_line;
	for (int guard = 0; guard < 64 && start_line > 0; guard++)
	{
		usz start = 0;
		usz end   = 0;
		usz next  = 0;
		if (!source_line_bounds(source, start_line, &start, &end, &next)) break;
		String line = trim_view(source[start:end - start]);
		if (line_starts_import(line)) break;
		usz pstart = 0;
		usz pend   = 0;
		usz pnext  = 0;
		if (!source_line_bounds(source, start_line - 1, &pstart, &pend, &pnext)) break;
		String prev = trim_view(source[pstart:pend - pstart]);
		if (prev.len == 0) break;
		if (prev[prev.len - 1] == ';' || prev[prev.len - 1] == '}') break;
		start_line--;
	}

	usz end_line   = start_line;
	int depth      = 0;
	bool saw_semi  = false;
	usz last_start = 0;
	usz last_end   = 0;
	usz last_next  = 0;
	for (int guard = 0; guard < 64 && start_line + (usz)guard < line_count; guard++)
	{
		usz line   = start_line + (usz)guard;
		usz lstart = 0;
		usz lend   = 0;
		usz lnext  = 0;
		if (!source_line_bounds(source, line, &lstart, &lend, &lnext)) break;
		String raw = source[lstart:lend - lstart];
		scan_line_delimiters(raw, &depth, &saw_semi);
		String trimmed = trim_view(raw);
		end_line = line;
		last_start = lstart;
		last_end = lend;
		last_next = lnext;
		if (depth <= 0)
		{
			bool ends_close = trimmed.len > 0
				&& (trimmed[trimmed.len - 1] == ')' || trimmed[trimmed.len - 1] == '}'
					|| trimmed[trimmed.len - 1] == ']');
			if (saw_semi || ends_close || !line_ends_backslash(trimmed)) break;
		}
	}
	usz start = 0;
	usz end   = 0;
	usz next  = 0;
	if (!source_line_bounds(source, start_line, &start, &end, &next)) return "";
	if (!source_line_bounds(source, end_line, &last_start, &last_end, &last_next)) return "";
	*out_start_line = start_line;
	*out_end_line = end_line;
	return source[start:last_end - start].copy(allocator);
}

fn void qualifier_push(Allocator allocator, List{String}* out, String value)
{
	String value_trimmed = trim_view(value);
	if (value_trimmed.len == 0 || value_trimmed.len > MAX_ALIAS_SEGMENT) return;
	for (sz i = 0; i < out.len(); i++)
	{
		if (out.get(i).compare_to(value_trimmed) == 0) return;
	}
	out.push(value_trimmed.copy(allocator));
}

fn void qualifiers_clear(Allocator allocator, List{String}* qualifiers)
{
	for (sz i = 0; i < qualifiers.len(); i++)
	{
		String value = qualifiers.get(i);
		if (value.len) value.free(allocator);
	}
	qualifiers.clear();
}

fn void clause_list_clear(Allocator allocator, List{ClauseName}* clauses)
{
	for (sz i = 0; i < clauses.len(); i++) clauses.get_ref(i).destroy(allocator);
	clauses.clear();
}

fn String stem_of_path(String path)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	usz end = path.len;
	for (usz i = path.len; i > start; i--)
	{
		if (path[i - 1] == '.')
		{
			end = i - 1;
			break;
		}
	}
	return path[start:end - start];
}

fn String first_segment(String value, char sep)
{
	for (usz i = 0; i < value.len; i++)
	{
		if (value[i] == sep) return value[0:i];
	}
	return value;
}

fn void python_import_qualifiers(Allocator allocator, String statement, List{String}* qualifiers)
{
	String text = trim_view(statement);
	if (!text.starts_with("import")) return;
	String rest = trim_view(text[6:text.len - 6]);
	usz start   = 0;
	for (usz i = 0; i <= rest.len; i++)
	{
		if (i != rest.len && rest[i] != ',') continue;
		String segment = trim_view(rest[start:i - start]);
		start = i + 1;
		if (segment.len == 0) continue;
		usz semicolon = segment.len;
		for (usz j = 0; j < segment.len; j++)
		{
			if (segment[j] == ';' || segment[j] == '\n')
			{
				semicolon = j;
				break;
			}
		}
		segment = trim_view(segment[0:semicolon]);
		if (segment.len == 0) continue;
		usz as_pos = find_word(segment, "as", 0);
		if (as_pos < segment.len)
		{
			usz at            = as_pos + 2;
			String alias_name = first_identifier(segment, &at);
			qualifier_push(allocator, qualifiers, alias_name);
		}
		else
		{
			String first = first_segment(segment, '.');
			qualifier_push(allocator, qualifiers, first);
		}
	}
}

fn void go_import_qualifier(Allocator allocator, String statement, String specifier, List{String}* qualifiers)
{
	String path_part = specifier;
	usz slash        = 0;
	bool has_slash   = false;
	for (usz i = specifier.len; i > 0; i--)
	{
		if (specifier[i - 1] == '/')
		{
			slash = i;
			has_slash = true;
			break;
		}
	}
	if (has_slash) path_part = specifier[slash:specifier.len - slash];

	usz hit = statement.len;
	for (usz i = 0; i + specifier.len <= statement.len; i++)
	{
		if (statement[i:specifier.len].compare_to(specifier) == 0)
		{
			hit = i;
			break;
		}
	}
	if (hit < statement.len)
	{
		usz before = hit;
		while (before > 0 && statement[before - 1] != '\n' && statement[before - 1] != '('
			&& statement[before - 1] != ';') before--;
		String prefix = trim_view(statement[before:hit - before]);
		while (prefix.len > 0
			&& (prefix[prefix.len - 1] == '"' || prefix[prefix.len - 1] == '`' || prefix[prefix.len - 1] == ' '
				|| prefix[prefix.len - 1] == '\t')) prefix = prefix[0:prefix.len - 1];
		String alias_name = last_identifier(prefix);
		if (alias_name.len > 0 && alias_name.compare_to(
			"import"
		) != 0 && alias_name.compare_to("_") != 0 && alias_name.compare_to(".") != 0)
		{
			qualifier_push(allocator, qualifiers, alias_name);
			return;
		}
	}
	qualifier_push(allocator, qualifiers, path_part);
}

fn void php_use_names(Allocator allocator, List{ClauseName}* out, String text)
{
	String rest = trim_view(text);
	if (!rest.starts_with("use")) return;
	rest = trim_view(rest[3:rest.len - 3]);
	if (rest.starts_with("function "))
	{
		rest = trim_view(rest[9:rest.len - 9]);
	}
	else if (rest.starts_with("const "))
	{
		rest = trim_view(rest[6:rest.len - 6]);
	}
	if (out.len() == 0) parse_segment(allocator, out, rest, false);
}

fn void dart_import_names(Allocator allocator, List{ClauseName}* out, List{ClauseName}* aliases, String text)
{
	usz as_pos = find_word(text, "as", 0);
	if (as_pos < text.len)
	{
		usz at            = as_pos + 2;
		String alias_name = first_identifier(text, &at);
		if (alias_name.len > 0) clause_push(allocator, aliases, alias_name, "");
	}
	usz show_pos = find_word(text, "show", 0);
	if (show_pos == text.len) return;
	String rest = trim_view(text[show_pos + 4:text.len - show_pos - 4]);
	usz end     = rest.len;
	for (usz i = 0; i < rest.len; i++)
	{
		if (rest[i] == ';')
		{
			end = i;
			break;
		}
	}
	rest = trim_view(rest[0:end]);
	usz hide_pos = find_word(rest, "hide", 0);
	if (hide_pos < rest.len) rest = trim_view(rest[0:hide_pos]);
	split_segments(allocator, out, rest, false);
}

fn DetailImportKind infer_import_kind(
	Allocator allocator,
	String statement,
	String source_path,
	String specifier,
	String kind,
	String target_path,
	List{ClauseName}* names,
	List{ClauseName}* aliases,
	List{String}* qualifiers
)
{
	String ext  = ext_of(source_path);
	String text = trim_view(statement);

	if (ext_is(source_path, "c3", "c3i"))
	{
		qualifier_push(allocator, qualifiers, last_identifier(specifier));
		qualifier_push(allocator, qualifiers, specifier);
		return DetailImportKind.MODULE;
	}
	if (ext_is(source_path, "py", "pyi"))
	{
		if (find_word(text, "from", 0) < text.len)
		{
			if (text.contains("*")) return DetailImportKind.WILDCARD;
			return names.len() > 0 ? DetailImportKind.NAMED : DetailImportKind.MODULE;
		}
		python_import_qualifiers(allocator, text, qualifiers);
		for (sz i = 0; i < aliases.len(); i++) qualifier_push(allocator, qualifiers, aliases.get(i).name);
		return DetailImportKind.MODULE;
	}
	if (ext_is(source_path, "go", ""))
	{
		go_import_qualifier(allocator, text, specifier, qualifiers);
		for (sz i = 0; i < aliases.len(); i++) qualifier_push(allocator, qualifiers, aliases.get(i).name);
		return DetailImportKind.MODULE;
	}
	if (ext_is(source_path, "rs", ""))
	{
		if (text.contains("*")) return DetailImportKind.WILDCARD;
		String last = last_identifier(specifier);
		String stem = stem_of_path(target_path);
		if (last.len > 0 && stem.len > 0 && last.compare_to(stem) == 0)
		{
			clause_list_clear(allocator, names);
			qualifier_push(allocator, qualifiers, last);
			return DetailImportKind.MODULE;
		}
		if (names.len() > 0) return DetailImportKind.NAMED;
		if (last.len > 0) qualifier_push(allocator, qualifiers, last);
		return DetailImportKind.MODULE;
	}
	if (ext_is(source_path, "java", "kt") || ext_is(source_path, "kts", "scala"))
	{
		if (kind.compare_to(
			"*"
		) == 0 || text.contains(
			".*"
		) || text.contains("{") && text.contains("=>") || text.contains(".*")) return DetailImportKind.WILDCARD;
		return names.len() > 0 ? DetailImportKind.NAMED : DetailImportKind.WILDCARD;
	}
	if (ext_is(source_path, "cs", ""))
	{
		if (text.starts_with("using static")) return DetailImportKind.WILDCARD;
		if (names.len() > 0) return DetailImportKind.NAMED;
		return text.starts_with("using") ? DetailImportKind.MODULE : DetailImportKind.NAMED;
	}
	if (ext_is(source_path, "js", "jsx") || ext_is(source_path, "ts", "tsx") || ext_is(source_path, "mjs", "cjs"))
	{
		for (sz i = 0; i < aliases.len(); i++) qualifier_push(allocator, qualifiers, aliases.get(i).name);
		if (aliases.len() > 0 && text.contains("*")) return DetailImportKind.NAMESPACE;
		if (names.len() > 0) return DetailImportKind.NAMED;
		if (text.contains("from")) return DetailImportKind.NAMED;
		return DetailImportKind.SIDEEFFECT;
	}
	if (ext_is(source_path, "php", ""))
	{
		if (text.contains("require") || text.contains("include")) return DetailImportKind.FILE;
		if (names.len() > 0) return DetailImportKind.NAMED;
		return DetailImportKind.MODULE;
	}
	if (ext_is(source_path, "dart", ""))
	{
		for (sz i = 0; i < aliases.len(); i++) qualifier_push(allocator, qualifiers, aliases.get(i).name);
		if (names.len() > 0) return DetailImportKind.NAMED;
		if (aliases.len() > 0) return DetailImportKind.NAMESPACE;
		return text.contains("part") ? DetailImportKind.FILE : DetailImportKind.MODULE;
	}
	if (ext_is(source_path, "html", "htm") || ext_is(source_path, "vue", "") || ext_is(source_path, "heex", ""))
	{
		return DetailImportKind.ASSET;
	}
	if (ext_is(source_path, "css", "") || ext_is(source_path, "scss", "sass") || ext_is(source_path, "less", ""))
	{
		return DetailImportKind.ASSET;
	}
	if (ext_is(
		source_path,
		"c",
		"h"
	) || ext_is(
		source_path,
		"cpp",
		"cc"
	) || ext_is(
		source_path,
		"cxx",
		"hpp"
	) || ext_is(
		source_path,
		"hxx",
		"hh"
	) || ext_is(source_path, "glsl", "hlsl") || ext_is(source_path, "metal", "") || ext_is(source_path, "slang", ""))
	{
		if (text.contains("#include") || kind.compare_to("import") != 0) return DetailImportKind.FILE;
		return DetailImportKind.MODULE;
	}
	if (ext_is(
		source_path,
		"lua",
		""
	) || ext_is(
		source_path,
		"rb",
		""
	) || ext_is(source_path, "r", "") || ext_is(source_path, "sh", "bash") || ext_is(source_path, "jl", ""))
	{
		if (names.len() > 0) return DetailImportKind.NAMED;
		return DetailImportKind.FILE;
	}
	if (ext_is(
		source_path,
		"ex",
		"exs"
	) || ext_is(
		source_path,
		"erl",
		"hrl"
	) || ext_is(source_path, "hs", "") || ext_is(source_path, "gleam", "") || ext_is(source_path, "sol", ""))
	{
		if (ext_is(source_path, "erl", "hrl")) return DetailImportKind.FILE;
		return names.len() > 0 ? DetailImportKind.NAMED : DetailImportKind.MODULE;
	}
	if (kind.compare_to("src") == 0 || kind.compare_to("href") == 0) return DetailImportKind.ASSET;
	if (kind.compare_to(
		"require"
	) == 0 || kind.compare_to(
		"include"
	) == 0 || kind.compare_to(
		"source"
	) == 0 || kind.compare_to(
		"dofile"
	) == 0 || kind.compare_to("loadfile") == 0 || kind.compare_to("require_relative") == 0)
	{
		return DetailImportKind.FILE;
	}
	if (names.len() > 0) return DetailImportKind.NAMED;
	return DetailImportKind.MODULE;
}

fn void extract_clause_names(
	Allocator allocator,
	String import_text,
	String source_path,
	List{ClauseName}* out,
	List{ClauseName}* aliases
)
{
	String text = trim_view(import_text);
	if (text.len == 0) return;
	if (text.starts_with("#include") || text.starts_with("require") || text.starts_with("//")) return;

	parse_braces(allocator, out, text);

	String ext = ext_of(source_path);
	if (equals_ignore_case(ext, "py") || equals_ignore_case(ext, "pyi"))
	{
		if (find_word(text, "from", 0) < text.len)
		{
			parse_from_clause(allocator, out, text);
		}
		else
		{
			parse_python_module_alias(allocator, aliases, text);
		}
		return;
	}
	if (equals_ignore_case(ext, "go"))
	{
		parse_go_module_alias(allocator, aliases, text);
		return;
	}
	if (equals_ignore_case(ext, "rs"))
	{
		if (out.len() == 0) parse_rust_clause(allocator, out, text);
		return;
	}
	if (equals_ignore_case(
		ext,
		"java"
	) || equals_ignore_case(ext, "kt") || equals_ignore_case(ext, "kts") || equals_ignore_case(ext, "scala"))
	{
		if (out.len() == 0 && text.starts_with("import") && !text.contains("*"))
		{
			parse_dotted_clause(allocator, out, text[6:text.len - 6], false);
		}
		return;
	}
	if (equals_ignore_case(ext, "cs"))
	{
		if (text.starts_with("using") && !text.starts_with("using static"))
		{
			if (out.len() == 0 && text.contains("="))
			{
				parse_dotted_clause(allocator, out, text[5:text.len - 5], true);
			}
		}
		return;
	}
	if (equals_ignore_case(ext, "php"))
	{
		if (text.starts_with("use"))
		{
			php_use_names(allocator, out, text);
		}
		return;
	}
	if (equals_ignore_case(ext, "dart"))
	{
		dart_import_names(allocator, out, aliases, text);
		return;
	}
	if (equals_ignore_case(
		ext,
		"js"
	) || equals_ignore_case(
		ext,
		"jsx"
	) || equals_ignore_case(
		ext,
		"ts"
	) || equals_ignore_case(ext, "tsx") || equals_ignore_case(ext, "mjs") || equals_ignore_case(ext, "cjs"))
	{
		if (out.len() < MAX_CLAUSE_NAMES) parse_import_default(allocator, out, aliases, text);
		return;
	}

	if (text.starts_with("import") && find_word(text, "from", 0) < text.len)
	{
		parse_import_default(allocator, out, aliases, text);
	}
}

fn String preview_at(String source, usz start, Allocator allocator)
{
	usz line_start = start;
	while (line_start > 0 && source[line_start - 1] != '\n') line_start--;
	usz line_end = start;
	while (line_end < source.len && source[line_end] != '\n') line_end++;
	usz length = line_end - line_start;
	if (length > PREVIEW_MAX)
	{
		length = PREVIEW_MAX;
		while (length > 0 && ((int)source[line_start + length] & 0xC0) == 0x80) length--;
	}
	String text = source[line_start:length];
	while (text.len > 0 && (text[0] == ' ' || text[0] == '\t')) text = text[1:text.len - 1];
	return text.copy(allocator);
}

fn bool qualified_before(String source, usz token_start, List{String}* qualifiers)
{
	usz pos = token_start;
	for (int depth = 0; depth < 8 && pos > 0; depth++)
	{
		usz sep_len = 0;
		if (pos >= 2 && source[pos - 2] == ':' && source[pos - 1] == ':')
		{
			sep_len = 2;
		}
		else if (pos >= 2 && source[pos - 2] == '-' && source[pos - 1] == '>')
		{
			sep_len = 2;
		}
		else if (source[pos - 1] == '.' || source[pos - 1] == '\\')
		{
			sep_len = 1;
		}
		else
		{
			return false;
		}
		usz end   = pos - sep_len;
		usz start = end;
		while (start > 0 && is_ident_char(source[start - 1])) start--;
		if (start == end) return false;
		String part = source[start:end - start];
		for (sz q = 0; q < qualifiers.len(); q++)
		{
			if (part.compare_to(qualifiers.get(q)) == 0) return true;
		}
		pos = start;
	}
	return false;
}

fn bool qualified_after(String source, usz token_end, String source_path)
{
	if (token_end >= source.len) return false;
	char c = source[token_end];
	if (c == ':' && token_end + 1 < source.len && source[token_end + 1] == ':') return true;
	if (ext_is(source_path, "c3", "c3i") || ext_is(source_path, "rs", "") || ext_is(source_path, "sol", ""))
	{
		return false;
	}
	if (c == '.' || c == '\\') return true;
	if (c == '-' && token_end + 1 < source.len && source[token_end + 1] == '>') return true;
	return false;
}

fn void scan_usages(
	Allocator allocator,
	String source,
	String source_path,
	String local,
	usz import_start,
	usz import_end,
	List{String}* qualifiers,
	bool require_qualifier,
	List{DetailUsage}* out,
	bool require_member_after = false
)
{
	if (local.len == 0 || source.len == 0) return;
	usz limit = source.len > MAX_SCAN_BYTES ? MAX_SCAN_BYTES : source.len;
	usz line  = 0;
	usz col   = 0;
	for (usz i = 0; i < limit && out.len() < MAX_USAGES;)
	{
		char c = source[i];
		if (c == '\n')
		{
			line++;
			col = 0;
			i++;
			continue;
		}
		if (!is_ident_start(c))
		{
			col++;
			i++;
			continue;
		}
		usz start     = i;
		usz token_col = col;
		while (i < limit && is_ident_char(source[i]))
		{
			i++;
			col++;
		}
		if (line >= import_start && line <= import_end) continue;
		if (i - start != local.len || source[start:i - start].compare_to(local) != 0) continue;
		if (require_qualifier && qualifiers.len() > 0 && !qualified_before(source, start, qualifiers)) continue;
		if (require_member_after && !qualified_after(source, i, source_path)) continue;
		String preview = preview_at(source, start, allocator);
		usz line_start = start;
		while (line_start > 0 && source[line_start - 1] != '\n') line_start--;
		usz lead = line_start;
		while (lead < start && (source[lead] == ' ' || source[lead] == '\t')) lead++;
		usz token_offset = start - lead;
		usz token_len    = local.len;
		if (token_offset >= preview.len)
		{
			token_offset = 0;
			token_len = 0;
		}
		out.push(
			{
				.line = line,
				.column = token_col,
				.preview = preview,
				.source_path = source_path.len > 0 ? source_path.copy(allocator) : "",
				.token_offset = token_offset,
				.token_len = token_len,
			}
		);
	}
}

fn String load_source(Allocator allocator, project::Project* project, String path, char[]* storage)
{
	int card = project.find_card(path);
	if (card >= 0 && project.cards[card].buffer)
	{
		usz length = project.cards[card].buffer.length();
		if (length > MAX_SCAN_BYTES) length = MAX_SCAN_BYTES;
		*storage = project.cards[card].buffer.slice(0, length, allocator);
		return (String)(*storage);
	}
	File? opened = file::open(path, "r");
	if (catch err = opened) return "";
	File handle = opened;
	*storage = alloc::new_array(allocator, char, MAX_SCAN_BYTES);
	sz? read = handle.read(*storage);
	handle.close();
	if (catch err = read) return "";
	return (String)((*storage)[0:(usz)read]);
}

fn int clause_index(List{ClauseName}* names, String symbol)
{
	for (sz i = 0; i < names.len(); i++)
	{
		ClauseName entry = names.get(i);
		if (entry.matches(symbol)) return (int)i;
	}
	return -1;
}

fn bool clause_used(List{bool}* used, int index)
{
	return index >= 0 && index < (int)used.len() && used.get(index);
}

fn void Details.build(
	&self,
	Allocator allocator,
	project::Project* project,
	symbols::Symbols* index,
	String source_path,
	String target_path,
	usz import_line,
	String specifier = "",
	String kind = ""
)
{
	self.clear(allocator);
	if (source_path.len == 0) return;
	self.external = target_path.len == 0;

	char[] source_storage = { };
	String source         = load_source(allocator, project, source_path, &source_storage);
	if (source.len == 0)
	{
		if (source_storage.len) alloc::free(allocator, source_storage);
		return;
	}

	usz import_start   = import_line;
	usz import_end     = import_line;
	String import_text = statement_text(allocator, source, import_line, &import_start, &import_end);
	if (import_text.len == 0)
	{
		import_text = line_text(source, import_line, allocator);
		import_start = import_line;
		import_end = import_line;
	}
	List{ClauseName} names;
	List{ClauseName} aliases;
	List{String} qualifiers;
	names.init(allocator);
	aliases.init(allocator);
	qualifiers.init(allocator);
	extract_clause_names(allocator, import_text, source_path, &names, &aliases);
	self.import_kind = infer_import_kind(
		allocator,
		import_text,
		source_path,
		specifier,
		kind,
		target_path,
		&names,
		&aliases,
		&qualifiers
	);
	self.named = names.len() > 0;

	symbols::CardSymbols* target = target_path.len > 0 ? index.file_for_path(target_path) : null;
	self.indexed = target != null;
	List{bool} used;
	used.init(allocator);
	for (sz i = 0; i < names.len(); i++) used.push(false);
	bool qualified_required = (self.import_kind == DetailImportKind.MODULE
		|| self.import_kind == DetailImportKind.NAMESPACE)
		&& qualifiers.len() > 0;

	if (target)
	{
		for (sz i = 0; i < target.symbols.len() && self.symbols.len() < MAX_SYMBOLS; i++)
		{
			symbols::Symbol* source_symbol = &target.symbols[i];
			if (source_symbol.name.len == 0) continue;
			int match = -1;
			if (names.len() > 0)
			{
				match = clause_index(&names, source_symbol.name);
				if (match < 0) continue;
				used.set((sz)match, true);
			}

			DetailSymbol detail;
			detail.name = source_symbol.name.copy(allocator);
			detail.kind = kind_label(source_symbol.kind).copy(allocator);
			detail.target_path = target_path.len > 0 ? target_path.copy(allocator) : "";
			detail.line = source_symbol.line;
			detail.column = source_symbol.column;
			detail.has_target = true;
			detail.module_fallback = false;
			detail.usages.init(allocator);
			if (match >= 0)
			{
				ClauseName clause = names.get(match);
				if (clause.local_name.len > 0) detail.alias_name = clause.local_name.copy(allocator);
			}
			String local = detail.alias_name.len > 0 ? detail.alias_name : detail.name;
			scan_usages(
				allocator,
				source,
				source_path,
				local,
				import_start,
				import_end,
				&qualifiers,
				qualified_required && match < 0,
				&detail.usages
			);
			if (detail.usages.len() == 0)
			{
				detail.destroy(allocator);
				continue;
			}
			self.used_symbols++;
			self.total_usages += (int)detail.usages.len();
			self.symbols.push(detail);
		}
	}

	if (target == null || self.symbols.len() == 0)
	{
		for (sz i = 0; i < aliases.len() && self.symbols.len() < MAX_SYMBOLS; i++)
		{
			ClauseName alias_name = aliases.get(i);
			DetailSymbol detail;
			detail.name = alias_name.name.copy(allocator);
			detail.alias_name = "";
			detail.kind = "module".copy(allocator);
			detail.target_path = "";
			detail.line = 0;
			detail.column = 0;
			detail.has_target = false;
			detail.module_fallback = false;
			detail.usages.init(allocator);
			scan_usages(
				allocator,
				source,
				source_path,
				detail.name,
				import_start,
				import_end,
				null,
				false,
				&detail.usages,
				true
			);
			if (detail.usages.len() == 0)
			{
				detail.destroy(allocator);
				continue;
			}
			self.used_symbols++;
			self.total_usages += (int)detail.usages.len();
			self.symbols.push(detail);
		}
	}

	if (self.symbols.len() == 0 && names.len() == 0 && aliases.len() == 0 && target_path.len == 0
		&& (self.import_kind == DetailImportKind.MODULE || self.import_kind == DetailImportKind.NAMESPACE
			|| self.import_kind == DetailImportKind.WILDCARD))
	{
		String qualifier = last_identifier(specifier);
		if (qualifier.len == 0) qualifier = last_identifier(import_text);
		if (qualifier.len > 0 && !is_keyword(qualifier))
		{
			DetailSymbol detail;
			detail.name = qualifier.copy(allocator);
			detail.alias_name = "";
			detail.kind = (self.import_kind == DetailImportKind.NAMESPACE ? "namespace" : "module").copy(allocator);
			detail.target_path = "";
			detail.line = 0;
			detail.column = 0;
			detail.has_target = false;
			detail.module_fallback = true;
			detail.usages.init(allocator);
			scan_usages(
				allocator,
				source,
				source_path,
				qualifier,
				import_start,
				import_end,
				null,
				false,
				&detail.usages,
				true
			);
			if (detail.usages.len() == 0)
			{
				detail.destroy(allocator);
			}
			else
			{
				self.used_symbols++;
				self.total_usages += (int)detail.usages.len();
				self.symbols.push(detail);
			}
		}
	}

	if (names.len() > 0)
	{
		for (sz i = 0; i < names.len() && self.symbols.len() < MAX_SYMBOLS; i++)
		{
			if (clause_used(&used, (int)i)) continue;
			ClauseName name = names.get(i);
			DetailSymbol detail;
			detail.name = name.name.copy(allocator);
			detail.alias_name = name.local_name.len > 0 ? name.local_name.copy(allocator) : "";
			detail.kind = "import".copy(allocator);
			detail.target_path = "";
			detail.line = 0;
			detail.column = 0;
			detail.has_target = false;
			detail.module_fallback = false;
			detail.usages.init(allocator);
			String local = detail.alias_name.len > 0 ? detail.alias_name : detail.name;
			scan_usages(allocator, source, source_path, local, import_start, import_end, null, false, &detail.usages);
			if (detail.usages.len() == 0)
			{
				detail.destroy(allocator);
				continue;
			}
			self.used_symbols++;
			self.total_usages += (int)detail.usages.len();
			self.symbols.push(detail);
		}
	}

	for (sz i = 0; i < names.len(); i++) names.get_ref(i).destroy(allocator);
	for (sz i = 0; i < aliases.len(); i++) aliases.get_ref(i).destroy(allocator);
	qualifiers_clear(allocator, &qualifiers);
	names.free();
	aliases.free();
	qualifiers.free();
	used.free();
	if (import_text.len) import_text.free(allocator);
	alloc::free(allocator, source_storage);
}