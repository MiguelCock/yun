module yun::connection_details;

import std::collections::list;
import std::core::mem::alloc;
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