module yun::imports;

import raylib6::rl;
import std::collections::list;
import std::io::file;
import std::io::path;
import yun::language;

// ---------------------------------------------------------------------------
// Import resolution context (project manifests + conventional source roots)
// ---------------------------------------------------------------------------

struct TsAlias
{
	String prefix;
	String target;
}

struct Psr4
{
	String prefix;
	String dir;
}

struct ImportContext
{
	Allocator allocator;
	String root;
	String go_module;
	String crate_name;
	String package_name;
	String ts_base;
	List{TsAlias} ts_paths;
	List{Psr4} psr4;
	List{String} hs_sources;
}

const String[] TS_EXTS    = { "", ".ts", ".tsx", ".mts", ".cts", ".js", ".jsx", ".mjs", ".cjs" };
const String[] JS_EXTS    = { "", ".js", ".jsx", ".mjs", ".cjs", ".ts", ".tsx", ".mts", ".cts" };
const String[] INDEX_EXTS = { ".js", ".jsx", ".mjs", ".cjs", ".ts", ".tsx", ".index", "" };

fn String read_text(Allocator allocator, String path)
{
	char[]? data = file::load(allocator, path);
	if (catch err = data) return "";
	return (String)data;
}

fn String trim_spaces(String s)
{
	usz start = 0;
	usz end   = s.len;
	while (start < end && (s[start] == ' ' || s[start] == '\t' || s[start] == '\r')) start++;
	while (end > start && (s[end - 1] == ' ' || s[end - 1] == '\t' || s[end - 1] == '\r')) end--;
	return s[start:end - start];
}

fn bool line_starts(String line, String prefix)
{
	return line.len >= prefix.len && line[0:prefix.len].compare_to(prefix) == 0;
}

fn String strip_value_comment(String value)
{
	for (usz i = 0; i < value.len; i++)
	{
		if (value[i] == '#' && (i == 0 || value[i - 1] == ' ' || value[i - 1] == '\t'))
		{
			return trim_spaces(value[0:i]);
		}
		if (value[i] == '/' && i + 1 < value.len && value[i + 1] == '/'
			&& (i == 0 || value[i - 1] == ' ' || value[i - 1] == '\t'))
		{
			return trim_spaces(value[0:i]);
		}
	}
	return value;
}

fn String json_string_value_for_key(Allocator allocator, String text, String quoted_key)
{
	usz idx = find_substr(text, 0, quoted_key);
	if (idx >= text.len) return "";
	usz i = idx + quoted_key.len;
	while (i < text.len && (text[i] == ' ' || text[i] == '\t' || text[i] == '\r' || text[i] == '\n')) i++;
	if (i >= text.len || text[i] != ':') return "";
	i++;
	while (i < text.len && (text[i] == ' ' || text[i] == '\t' || text[i] == '\r' || text[i] == '\n')) i++;
	if (i >= text.len || text[i] != '"') return "";
	i++;
	usz start = i;
	while (i < text.len && text[i] != '"' && text[i] != '\n' && text[i] != '\r') i++;
	if (i <= start) return "";
	return text[start:i - start].copy(allocator);
}

fn String strip_assignment(String value)
{
	usz i = 0;
	while (i < value.len && (value[i] == ' ' || value[i] == '\t' || value[i] == '=' || value[i] == ':')) i++;
	String v = trim_spaces(value[i:value.len - i]);
	if (v.len > 0 && v[v.len - 1] == ',') v = trim_spaces(v[0:v.len - 1]);
	if (v.len >= 2 && ((v[0] == '"' && v[v.len - 1] == '"') || (v[0] == '\'' && v[v.len - 1] == '\'')))
	{
		return v[1:v.len - 2];
	}
	return v;
}

fn String manifest_value(Allocator allocator, String file_path, String key)
{
	@pool()
	{
		String text = read_text(tmem, file_path);
		usz i       = 0;
		while (i < text.len)
		{
			usz e = i;
			while (e < text.len && text[e] != '\n') e++;
			String line = trim_spaces(text[i:e - i]);
			if (line_starts(line, key))
			{
				String value = strip_assignment(line[key.len:line.len - key.len]);
				value = strip_value_comment(value);
				return value.copy(allocator);
			}
			i = e + 1;
		}
	};
	return "";
}

fn void context_build(ImportContext* ctx, Allocator allocator, String root)
{
	ctx.allocator = allocator;
	ctx.root = root.copy(allocator);
	ctx.go_module = manifest_value(allocator, string::format(tmem, "%s/go.mod", root), "module");
	ctx.crate_name = manifest_value(allocator, string::format(tmem, "%s/Cargo.toml", root), "name");
	ctx.package_name = manifest_value(allocator, string::format(tmem, "%s/pubspec.yaml", root), "name");
	ctx.ts_paths.init(allocator);
	ctx.psr4.init(allocator);
	ctx.hs_sources.init(allocator);

	// TypeScript / JavaScript baseUrl
	String tsconfig = string::format(tmem, "%s/tsconfig.json", root);
	if (!path::exists((Path)tsconfig)) tsconfig = string::format(tmem, "%s/jsconfig.json", root);
	@pool()
	{
		String json_text = read_text(tmem, tsconfig);
		String base      = json_string_value_for_key(allocator, json_text, "\"baseUrl\"");
		if (base.len == 0)
		{
			// fall back to legacy line-based lookup for unquoted key forms
			base = manifest_value(allocator, tsconfig, "\"baseUrl\"");
		}
		if (base.len > 0 && base.compare_to(".") != 0)
		{
			ctx.ts_base = string::format(allocator, "%s/%s", root, base);
		}
		else if (base.len > 0)
		{
			ctx.ts_base = root.copy(allocator);
		}
		else
		{
			ctx.ts_base = "";
		}
	};

	// TypeScript path aliases
	if (path::exists((Path)tsconfig))
	{
		String tstext     = read_text(tmem, tsconfig);
		String alias_base = ctx.ts_base.len > 0 ? ctx.ts_base : root;
		ctx_read_ts_paths(ctx, tstext, alias_base);
	}

	// composer.json PSR-4 prefixes
	String composer = string::format(tmem, "%s/composer.json", root);
	if (path::exists((Path)composer))
	{
		String text = read_text(tmem, composer);
		usz psr     = find_substr(text, 0, "psr-4");
		if (psr < text.len) ctx_read_psr4(ctx, text, psr);
	}

	// cabal hs-source-dirs
	@pool()
	{
		RLFilePathList files = rl::load_directory_files_ex(root.zstr_tcopy(), ".cabal".zstr_tcopy(), false);
		defer rl::unload_directory_files(files);
		for (uint i = 0; i < files.count; i++)
		{
			String cpath = files.paths[i].str_view();
			String dirs  = manifest_value(allocator, string::format(tmem, "%s", cpath), "hs-source-dirs");
			if (dirs.len == 0) continue;
			usz start = 0;
			for (usz di = 0; di <= dirs.len; di++)
			{
				bool split = di == dirs.len;
				if (!split && dirs[di] != ',' && dirs[di] != ' ' && dirs[di] != '\t') continue;
				String token = trim_spaces(dirs[start:di - start]);
				start = di + 1;
				while (token.len > 0 && (token[token.len - 1] == '/' || token[token.len - 1] == '\\'))
				{
					token = token[0:token.len - 1];
				}
				while (token.len >= 2 && token[0] == '.' && token[1] == '/') token = token[2:token.len - 2];
				if (token.len > 0) ctx.hs_sources.push(string::format(allocator, "%s/%s", root, token));
			}
		}
	};
	if (ctx.hs_sources.len() == 0)
	{
		ctx.hs_sources.push(string::format(allocator, "%s/src", root));
	}
}

fn void ctx_read_psr4(ImportContext* ctx, String text, usz start)
{
	// scan "Prefix\\": "dir/" pairs until the braces of the psr-4 block close
	usz i = start;
	while (i < text.len && text[i] != '{') i++;
	if (i >= text.len) return;
	i++;
	int depth = 1;
	while (i < text.len && depth > 0)
	{
		char c = text[i];
		if (c == '{')
		{
			depth++;
		}
		else if (c == '}')
		{
			depth--;
			i++;
			continue;
		}
		else if (c == '"')
		{
			usz ks = i + 1;
			usz ke = ks;
			while (ke < text.len && text[ke] != '"') ke++;
			String key = text[ks:ke - ks];
			usz j      = ke + 1;
			while (j < text.len && text[j] != '"') j++;
			usz vs = j + 1;
			usz ve = vs;
			while (ve < text.len && text[ve] != '"') ve++;
			if (j < text.len && ve < text.len)
			{
				String val = text[vs:ve - vs];
				while (val.len > 0 && (val[val.len - 1] == '/' || val[val.len - 1] == '\\')) val = val[0:val.len - 1];
				ctx.psr4.push(
					{
						.prefix = unescape_backslash(ctx.allocator, key),
						.dir = string::format(ctx.allocator, "%s/%s", ctx.root, val),
					}
				);
				i = ve + 1;
				continue;
			}
		}
		i++;
	}
}

fn void ctx_read_ts_paths(ImportContext* ctx, String text, String base_dir)
{
	usz start = find_substr(text, 0, "\"paths\"");
	if (start >= text.len) return;
	usz i = start;
	while (i < text.len && text[i] != '{') i++;
	if (i >= text.len) return;
	i++;
	int depth = 1;
	while (i < text.len && depth > 0)
	{
		char c = text[i];
		if (c == '{')
		{
			depth++;
			i++;
			continue;
		}
		if (c == '}')
		{
			depth--;
			i++;
			continue;
		}
		if (c == '"')
		{
			usz ks = i + 1;
			usz ke = ks;
			while (ke < text.len && text[ke] != '"') ke++;
			String key = text[ks:ke - ks];
			usz j      = ke + 1;
			while (j < text.len && text[j] != '[') j++;
			usz vs = j + 1;
			while (vs < text.len && text[vs] != '"') vs++;
			usz ve = vs + 1;
			while (ve < text.len && text[ve] != '"') ve++;
			if (ve < text.len)
			{
				String val = text[vs + 1:ve - vs - 1];
				ctx.ts_paths.push(
					{
						.prefix = key.copy(ctx.allocator),
						.target = string::format(ctx.allocator, "%s/%s", base_dir, val),
					}
				);
				i = ve + 1;
				continue;
			}
		}
		i++;
	}
}

fn void context_destroy(ImportContext* ctx)
{
	if (ctx.root.len) ctx.root.free(ctx.allocator);
	if (ctx.go_module.len) ctx.go_module.free(ctx.allocator);
	if (ctx.crate_name.len) ctx.crate_name.free(ctx.allocator);
	if (ctx.package_name.len) ctx.package_name.free(ctx.allocator);
	if (ctx.ts_base.len) ctx.ts_base.free(ctx.allocator);
	for (sz i = 0; i < ctx.ts_paths.len(); i++)
	{
		ctx.ts_paths[i].prefix.free(ctx.allocator);
		ctx.ts_paths[i].target.free(ctx.allocator);
	}
	ctx.ts_paths.free();
	for (sz i = 0; i < ctx.psr4.len(); i++)
	{
		ctx.psr4[i].prefix.free(ctx.allocator);
		ctx.psr4[i].dir.free(ctx.allocator);
	}
	ctx.psr4.free();
	for (sz i = 0; i < ctx.hs_sources.len(); i++) ctx.hs_sources[i].free(ctx.allocator);
	ctx.hs_sources.free();
}

fn usz find_substr(String haystack, usz from, String needle)
{
	if (needle.len == 0 || haystack.len < needle.len) return haystack.len;
	usz i = from;
	while (i + needle.len <= haystack.len)
	{
		if (haystack[i:needle.len].compare_to(needle) == 0) return i;
		i++;
	}
	return haystack.len;
}

fn bool any_ext_in(Allocator allocator, String dir, String ext)
{
	@pool()
	{
		RLFilePathList files = rl::load_directory_files_ex(dir.zstr_tcopy(), ext.zstr_tcopy(), false);
		defer rl::unload_directory_files(files);
		return files.count > 0;
	};
}

fn bool has_manifest(String dir, language::Language language)
{
	@pool()
	{
		switch (language)
		{
			case language::Language.GO:
				return path::exists((Path)string::format(tmem, "%s/go.mod", dir));
			case language::Language.RUST:
				return path::exists((Path)string::format(tmem, "%s/Cargo.toml", dir));
			case language::Language.JAVASCRIPT:
			case language::Language.TYPESCRIPT:
			case language::Language.TSX:
				if (path::exists((Path)string::format(tmem, "%s/tsconfig.json", dir))) return true;
				if (path::exists((Path)string::format(tmem, "%s/jsconfig.json", dir))) return true;
				return path::exists((Path)string::format(tmem, "%s/package.json", dir));
			case language::Language.PHP:
				return path::exists((Path)string::format(tmem, "%s/composer.json", dir));
			case language::Language.DART:
				return path::exists((Path)string::format(tmem, "%s/pubspec.yaml", dir));
			case language::Language.ELIXIR:
				return path::exists((Path)string::format(tmem, "%s/mix.exs", dir));
			case language::Language.RUBY:
				return path::exists((Path)string::format(tmem, "%s/Gemfile", dir));
			case language::Language.V:
				return path::exists((Path)string::format(tmem, "%s/v.mod", dir));
			case language::Language.GLEAM:
				return path::exists((Path)string::format(tmem, "%s/gleam.toml", dir));
			case language::Language.SOL:
				return path::exists((Path)string::format(tmem, "%s/sol.toml", dir));
			case language::Language.JAVA:
				return path::exists(
					(Path)string::format(tmem, "%s/pom.xml", dir)
				) || path::exists(
					(Path)string::format(tmem, "%s/build.gradle", dir)
				) || path::exists(
					(Path)string::format(tmem, "%s/build.gradle.kts", dir)
				) || path::exists((Path)string::format(tmem, "%s/src/main/java", dir));
			case language::Language.KOTLIN:
				return path::exists(
					(Path)string::format(tmem, "%s/build.gradle", dir)
				) || path::exists(
					(Path)string::format(tmem, "%s/build.gradle.kts", dir)
				) || path::exists((Path)string::format(tmem, "%s/src/main/kotlin", dir));
			case language::Language.SCALA:
				return path::exists(
					(Path)string::format(tmem, "%s/build.sbt", dir)
				) || path::exists((Path)string::format(tmem, "%s/src/main/scala", dir));
			case language::Language.HASKELL:
				return any_ext_in(
					tmem,
					dir,
					".cabal"
				) || path::exists(
					(Path)string::format(tmem, "%s/stack.yaml", dir)
				) || path::exists((Path)string::format(tmem, "%s/package.yaml", dir));
			case language::Language.C_SHARP:
				return any_ext_in(tmem, dir, ".csproj") || any_ext_in(tmem, dir, ".sln");
			case language::Language.NIM:
				return any_ext_in(tmem, dir, ".nimble");
			default:
				return false;
		}
	};
}

fn String find_module_root(Allocator allocator, String project_root, String source_path, language::Language language)
{
	@pool()
	{
		String dir = dir_of(tmem, source_path);
		while (true)
		{
			if (has_manifest(dir, language)) return dir.copy(allocator);
			if (dir.compare_to(project_root) == 0) break;
			String parent = dir_of(tmem, dir);
			if (parent.compare_to(dir) == 0) break;
			if (parent.len < project_root.len) break;
			dir = parent;
		}
		return project_root.copy(allocator);
	};
}

fn bool roots_has(List{String}* out, String value)
{
	for (sz i = 0; i < out.len(); i++)
	{
		if ((*out)[i].compare_to(value) == 0) return true;
	}
	return false;
}

fn void roots_push_ancestor(Allocator allocator, String dir, List{String}* out)
{
	String[9] candidates;
	candidates[0] = dir.copy(allocator);
	candidates[1] = string::format(allocator, "%s/src", dir);
	candidates[2] = string::format(allocator, "%s/lib", dir);
	candidates[3] = string::format(allocator, "%s/src/main/java", dir);
	candidates[4] = string::format(allocator, "%s/src/main/kotlin", dir);
	candidates[5] = string::format(allocator, "%s/src/main/scala", dir);
	candidates[6] = string::format(allocator, "%s/test", dir);
	candidates[7] = string::format(allocator, "%s/app", dir);
	candidates[8] = string::format(allocator, "%s/include", dir);
	for (usz i = 0; i < 9; i++)
	{
		if (!roots_has(out, candidates[i])) out.push(candidates[i]);
	}
}

fn void roots_for(Allocator allocator, String ctx_root, String source_path, List{String}* out)
{
	@pool()
	{
		String dir = dir_of(tmem, source_path);
		while (true)
		{
			roots_push_ancestor(allocator, dir, out);
			if (dir.compare_to(ctx_root) == 0) break;
			String parent = dir_of(tmem, dir);
			if (parent.compare_to(dir) == 0) break;
			if (parent.len < ctx_root.len) break;
			dir = parent;
		}
	};
}