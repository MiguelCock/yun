module yun::connection_details;

import std::collections::list;
import std::core::mem::alloc;
import std::io::file;
import yun::card;
import yun::project;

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