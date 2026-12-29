module yun::connections;

import std::core::dstring;
import std::core::mem::alloc;
import yun::imports;
import yun::language;
import yun::project;

fn String file_name_view(String path)
{
	usz cut = path.len;
	while (cut > 0)
	{
		cut--;
		if (path[cut] == '/' || path[cut] == '\\') return path[cut + 1:path.len - cut - 1];
	}
	return path;
}

fn String relative_path_label(Allocator allocator, project::Project* project, String path)
{
	if (project && project.root.len > 0 && path.len > project.root.len && project::path_is_inside(
		(String)project.root,
		path
	))
	{
		usz start = project.root.len;
		if (start < path.len && (path[start] == '/' || path[start] == '\\')) start++;
		if (start < path.len) return path[start:path.len - start].copy(allocator);
	}
	return file_name_view(path).copy(allocator);
}

fn String index_module_name(imports::ImportIndex* index, String path)
{
	int*? entry = index.file_index.get_ref(path);
	if (catch err = entry) return "";
	if (*entry < 0 || *entry >= (int)index.files.len()) return "";
	return index.files.get((sz)*entry).module_name;
}

fn String strip_prefix_view(String text, String prefix)
{
	if (prefix.len == 0 || text.len < prefix.len || !text.starts_with(prefix)) return text;
	return text[prefix.len:text.len - prefix.len];
}

fn String without_extension_view(String text)
{
	usz last_slash = 0;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '/' || text[i] == '\\') last_slash = i + 1;
	}
	usz dot = text.len;
	for (usz i = last_slash; i < text.len; i++)
	{
		if (text[i] == '.' && i > last_slash) dot = i;
	}
	return dot < text.len ? text[0:dot] : text;
}

fn String parent_path_view(String text)
{
	usz cut = text.len;
	while (cut > 0)
	{
		cut--;
		if (text[cut] == '/' || text[cut] == '\\') return text[0:cut];
	}
	return "";
}

fn String file_stem_view(String text)
{
	usz cut = text.len;
	while (cut > 0)
	{
		cut--;
		if (text[cut] == '/' || text[cut] == '\\') return without_extension_view(text[cut + 1:text.len - cut - 1]);
	}
	return without_extension_view(text);
}

fn String normalize_module_path(Allocator allocator, String text)
{
	DString out;
	out.init(allocator, text.len + 4);
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		out.append_char(c == '\\' ? '/' : c);
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String replace_module_separator(Allocator allocator, String text, String separator)
{
	bool has_slash = false;
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '/')
		{
			has_slash = true;
			break;
		}
	}
	if (!has_slash) return text.copy(allocator);
	DString out;
	out.init(allocator, text.len + 8);
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '/')
		{
			out.append_string(separator);
		}
		else
		{
			out.append_char(text[i]);
		}
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn bool file_identity_language(language::Language lang)
{
	switch (lang)
	{
		case language::Language.C:
		case language::Language.CPP:
		case language::Language.CSS:
		case language::Language.HTML:
		case language::Language.SCSS:
		case language::Language.SASS:
		case language::Language.LESS:
		case language::Language.JSON:
		case language::Language.YAML:
		case language::Language.TOML:
		case language::Language.XML:
		case language::Language.SQL:
		case language::Language.BASH:
		case language::Language.R:
		case language::Language.MARKDOWN:
		case language::Language.HEEX:
		case language::Language.VUE:
		case language::Language.GLSL:
		case language::Language.HLSL:
		case language::Language.WGSL:
		case language::Language.SLANG:
		case language::Language.METAL:
		case language::Language.INI:
		case language::Language.CSV:
		case language::Language.DOCKERFILE:
		case language::Language.HCL:
		case language::Language.NIX:
		case language::Language.GRAPHQL:
		case language::Language.LATEX:
			return true;
		default:
			return false;
	}
}

fn String dotted_or_parent_identity(Allocator allocator, String normalized, language::Language lang)
{
	String stripped = normalized;
	switch (lang)
	{
		case language::Language.JAVA:
			stripped = strip_prefix_view(stripped, "src/main/java/");
		case language::Language.KOTLIN:
			stripped = strip_prefix_view(stripped, "src/main/kotlin/");
		case language::Language.SCALA:
			stripped = strip_prefix_view(stripped, "src/main/scala/");
		case language::Language.C_SHARP:
			stripped = strip_prefix_view(stripped, "src/main/csharp/");
		default:
	}
	stripped = strip_prefix_view(stripped, "src/");
	String parent = parent_path_view(stripped);
	if (parent.len > 0) return replace_module_separator(allocator, parent, ".");
	return without_extension_view(stripped).copy(allocator);
}

fn String rust_module_identity(Allocator allocator, String normalized)
{
	String rel   = strip_prefix_view(normalized, "src/");
	String noext = without_extension_view(rel);
	if (noext.ends_with("/mod")) noext = noext[0:noext.len - 4];
	if (noext.compare_to("lib") == 0 || noext.compare_to("main") == 0 || noext.compare_to("mod") == 0)
	{
		return "crate".copy(allocator);
	}
	if (noext.ends_with("/lib"))
	{
		noext = noext[0:noext.len - 4];
	}
	else if (noext.ends_with("/main"))
	{
		noext = noext[0:noext.len - 5];
	}
	return replace_module_separator(allocator, noext, "::");
}

fn String module_identity_for_path(
	Allocator allocator,
	project::Project* project,
	imports::ImportIndex* index,
	String path
)
{
	if (path.len == 0) return "";
	String known = index_module_name(index, path);
	if (known.len > 0) return known.copy(allocator);
	language::Language lang = language::language_for_path(path);
	String rel_label        = relative_path_label(allocator, project, path);
	if (rel_label.len == 0) return "";
	String normalized = normalize_module_path(allocator, rel_label);
	rel_label.free(allocator);
	String result = "";
	if (file_identity_language(lang))
	{
		result = normalized.copy(allocator);
	}
	else
	{
		switch (lang)
		{
			case language::Language.PYTHON:
				{
					String noext = without_extension_view(normalized);
					if (noext.ends_with("/__init__")) noext = noext[0:noext.len - 9];
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.LUA:
				{
					String noext = without_extension_view(normalized);
					if (noext.ends_with("/init")) noext = noext[0:noext.len - 5];
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.NIM:
				result = replace_module_separator(allocator, without_extension_view(normalized), ".");
			case language::Language.JAVA:
			case language::Language.KOTLIN:
			case language::Language.SCALA:
			case language::Language.C_SHARP:
				result = dotted_or_parent_identity(allocator, normalized, lang);
			case language::Language.GO:
			case language::Language.ODIN:
				{
					String parent = parent_path_view(normalized);
					result = parent.len > 0 ? parent.copy(allocator) : file_stem_view(normalized).copy(allocator);
				}
			case language::Language.RUST:
				result = rust_module_identity(allocator, normalized);
			case language::Language.JAVASCRIPT:
			case language::Language.TYPESCRIPT:
			case language::Language.TSX:
				{
					String noext = without_extension_view(normalized);
					if (noext.ends_with("/index")) noext = noext[0:noext.len - 6];
					result = noext.copy(allocator);
				}
			case language::Language.PHP:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "src/");
					result = replace_module_separator(allocator, noext, "\\");
				}
			case language::Language.RUBY:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "lib/");
					result = replace_module_separator(allocator, noext, "::");
				}
			case language::Language.ELIXIR:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "lib/");
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.JULIA:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "src/");
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.HASKELL:
				{
					String noext = strip_prefix_view(without_extension_view(normalized), "src/");
					result = replace_module_separator(allocator, noext, ".");
				}
			case language::Language.GLEAM:
				result = strip_prefix_view(without_extension_view(normalized), "src/").copy(allocator);
			case language::Language.DART:
				result = strip_prefix_view(without_extension_view(normalized), "lib/").copy(allocator);
			case language::Language.V:
				result = replace_module_separator(allocator, without_extension_view(normalized), ".");
			case language::Language.SOL:
				result = replace_module_separator(allocator, without_extension_view(normalized), "::");
			case language::Language.ZIG:
			case language::Language.C3:
			case language::Language.ERLANG:
				result = without_extension_view(normalized).copy(allocator);
			default:
				result = without_extension_view(normalized).copy(allocator);
		}
	}
	normalized.free(allocator);
	return result;
}

fn String module_title_for(
	Allocator allocator,
	project::Project* project,
	imports::ImportIndex* index,
	String source_path,
	String target_path,
	String specifier,
	bool incoming
)
{
	if (incoming)
	{
		String source_module = index_module_name(index, source_path);
		if (source_module.len > 0) return source_module.copy(allocator);
		String source_identity = module_identity_for_path(allocator, project, index, source_path);
		if (source_identity.len > 0) return source_identity;
		return relative_path_label(allocator, project, source_path);
	}
	if (target_path.len > 0)
	{
		String target_module = index_module_name(index, target_path);
		if (target_module.len > 0) return target_module.copy(allocator);
		String target_identity = module_identity_for_path(allocator, project, index, target_path);
		if (target_identity.len > 0) return target_identity;
	}
	if (specifier.len > 0)
	{
		language::Language lang = language::language_for_path(source_path);
		String relative         = specifier;
		while (relative.starts_with("./")) relative = relative[2:relative.len - 2];
		if (relative.len < specifier.len
			&& (lang == language::Language.JAVASCRIPT || lang == language::Language.TYPESCRIPT
				|| lang == language::Language.TSX))
		{
			return replace_module_separator(allocator, without_extension_view(relative), "/");
		}
		return specifier.copy(allocator);
	}
	return relative_path_label(allocator, project, target_path.len > 0 ? target_path : source_path);
}

fn String active_label_for(
	Allocator allocator,
	project::Project* project,
	imports::ImportIndex* index,
	String active_path
)
{
	if (active_path.len == 0) return "".copy(allocator);
	String module_name = index_module_name(index, active_path);
	if (module_name.len > 0) return module_name.copy(allocator);
	return relative_path_label(allocator, project, active_path);
}