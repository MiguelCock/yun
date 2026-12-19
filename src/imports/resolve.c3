module yun::imports;

import std::collections::list;
import std::collections::map;
import yun::language;

fn bool resolve_module_targets(
	ImportIndex* index,
	CardImports[] files,
	Allocator allocator,
	String specifier,
	List{String}* out_targets
)
{
	if (index && index.module_index_valid)
	{
		int*? head = index.module_heads.get_ref(specifier);
		if (catch err = head) return out_targets.len() > 0;
		int current = *head;
		while (current >= 0 && (usz)current < (usz)index.module_next.len() && (usz)current < (usz)files.len)
		{
			CardImports* file = &files[current];
			if (!file.is_test && file.module_name.len > 0 && file.module_name.compare_to(specifier) == 0)
			{
				out_targets.push(((String)file.path).copy(allocator));
			}
			current = index.module_next[(usz)current];
		}
		return out_targets.len() > 0;
	}
	for (sz i = 0; i < files.len; i++)
	{
		if (files[i].is_test) continue;
		if (files[i].module_name.len == 0) continue;
		if (files[i].module_name.compare_to(specifier) != 0) continue;
		out_targets.push(((String)files[i].path).copy(allocator));
	}
	return out_targets.len() > 0;
}

fn bool resolve_import_with_index(
	ImportContext* ctx,
	String[] roots,
	HashMap{String, int}* paths,
	CardImports[] files,
	ImportIndex* index,
	Allocator allocator,
	String source_path,
	String specifier,
	String kind,
	bool angled,
	List{String}* out_targets
)
{
	if (specifier.len == 0) return false;
	language::Language language = language::language_for_path(source_path);
	String root                 = ctx.root;
	String dir                  = dir_of(allocator, source_path);

	switch (language)
	{
		case language::Language.C:
		case language::Language.CPP:
		case language::Language.GLSL:
		case language::Language.HLSL:
		case language::Language.METAL:
			{
				if (angled) return false;
				if (push_if(
					paths,
					allocator,
					string::format(allocator, "%s/%s", dir, specifier),
					out_targets
				)) return true;
				for (usz r = 0; r < roots.len; r++)
				{
					if (push_if(
						paths,
						allocator,
						string::format(allocator, "%s/%s", roots[r], specifier),
						out_targets
					)) return true;
				}
				return false;
			}
		case language::Language.SLANG:
			{
				if (angled) return false;
				if (push_if(
					paths,
					allocator,
					string::format(allocator, "%s/%s", dir, specifier),
					out_targets
				)) return true;
				for (usz r = 0; r < roots.len; r++)
				{
					if (push_if(
						paths,
						allocator,
						string::format(allocator, "%s/%s", roots[r], specifier),
						out_targets
					)) return true;
				}
				if (kind.compare_to("import") == 0)
				{
					String rel = replace_seps(allocator, specifier, '.', '.', '/');
					if (try_root(paths, allocator, dir, rel, { ".slang" }, "", out_targets)) return true;
					for (usz r = 0; r < roots.len; r++)
					{
						if (try_root(paths, allocator, roots[r], rel, { ".slang" }, "", out_targets)) return true;
					}
				}
				return false;
			}
		case language::Language.JAVASCRIPT:
		case language::Language.TYPESCRIPT:
		case language::Language.TSX:
			{
				if (kind.len > 0 && kind.compare_to("require") != 0 && kind.compare_to("import") != 0) return false;
				if (specifier[0] == '.')
				{
					String rel = specifier;
					if (line_starts(rel, "./")) rel = rel[2:rel.len - 2];
					String base = string::format(allocator, "%s/%s", dir, rel);
					if (try_base(paths, allocator, base, JS_EXTS, "", out_targets)) return true;
					if (try_root(paths, allocator, base, "index", JS_EXTS, "", out_targets)) return true;
					return false;
				}
				for (sz a = 0; a < ctx.ts_paths.len(); a++)
				{
					String p = ctx.ts_paths[a].prefix;
					String t = ctx.ts_paths[a].target;
					if (p.len > 0 && p[p.len - 1] == '*') p = p[0:p.len - 1];
					if (t.len > 0 && t[t.len - 1] == '*') t = t[0:t.len - 1];
					if (specifier.len < p.len || p.len == 0 || specifier[0:p.len].compare_to(p) != 0) continue;
					String rest = specifier[p.len:specifier.len - p.len];
					String base = string::format(allocator, "%s%s", t, rest);
					if (try_base(paths, allocator, base, TS_EXTS, "", out_targets)) return true;
				}
				if (ctx.ts_base.len > 0)
				{
					String base = string::format(allocator, "%s/%s", ctx.ts_base, specifier);
					if (try_base(paths, allocator, base, TS_EXTS, "", out_targets)) return true;
				}
				for (usz r = 0; r < roots.len; r++)
				{
					String base = string::format(allocator, "%s/%s", roots[r], specifier);
					if (try_base(paths, allocator, base, TS_EXTS, "", out_targets)) return true;
				}
				return false;
			}
		case language::Language.PYTHON:
			{
				if (specifier[0] == '.')
				{
					usz dots = 0;
					while (dots < specifier.len && specifier[dots] == '.') dots++;
					String base = dir;
					usz back    = 1;
					while (back < dots)
					{
						base = dir_of(allocator, base);
						back++;
					}
					String rest = specifier[dots:specifier.len - dots];
					if (rest.len == 0) return false;
					String rel = module_rel(allocator, rest);
					if (try_root(paths, allocator, base, rel, { ".py" }, "__init__.py", out_targets)) return true;
					return false;
				}
				String rel = module_rel(allocator, specifier);
				if (try_roots(paths, allocator, roots, rel, { ".py" }, "__init__.py", out_targets)) return true;
				return false;
			}
		case language::Language.C3:
			{
				if (resolve_module_targets(index, files, allocator, specifier, out_targets)) return true;
				String rel = module_rel(allocator, specifier);
				if (try_roots(paths, allocator, roots, rel, { ".c3", ".c3i" }, "", out_targets)) return true;
				return false;
			}
		case language::Language.SOL:
			{
				if (specifier.starts_with("std::")) return false;
				if (resolve_module_targets(index, files, allocator, specifier, out_targets)) return true;
				String rel = module_rel(allocator, specifier);
				return try_roots(paths, allocator, roots, rel, { ".sol" }, "", out_targets);
			}
		case language::Language.GO:
			{
				String rel = specifier;
				if (ctx.go_module.len > 0 && specifier.len >= ctx.go_module.len
					&& specifier[0:ctx.go_module.len].compare_to(
					ctx.go_module
				) == 0)
				{
					rel = specifier[ctx.go_module.len:specifier.len - ctx.go_module.len];
				}
				rel = strip_dotted(allocator, rel, "");
				// any .go file inside the directory
				String dir_base = string::format(allocator, "%s/%s", root, rel);
				String prefix   = string::format(allocator, "%s/", dir_base);
				String[] keys   = paths.keys(allocator);
				for (usz i = 0; i < keys.len; i++)
				{
					String key = keys[i];
					if (key.len > prefix.len && key[0:prefix.len].compare_to(prefix) == 0 && key.ends_with(".go"))
					{
						out_targets.push(key.copy(allocator));
						return true;
					}
				}
				return false;
			}
		case language::Language.RUST:
			{
				if (specifier.contains("::"))
				{
					String rel = replace_seps(allocator, specifier, ':', ':', '/');
					rel = strip_dotted(allocator, rel, "crate");
					rel = strip_dotted(allocator, rel, "self");
					String[1] src_root = { string::format(allocator, "%s/src", root) };
					if (try_module_drop(
						paths,
						allocator,
						src_root[0:1],
						rel,
						{ ".rs" },
						"mod.rs",
						out_targets
					)) return true;
					return false;
				}
				String base = string::format(allocator, "%s/%s", dir, specifier);
				if (push_if(paths, allocator, string::format(allocator, "%s.rs", base), out_targets)) return true;
				if (push_if(paths, allocator, string::format(allocator, "%s/mod.rs", base), out_targets)) return true;
				return false;
			}
		case language::Language.ZIG:
			{
				if (kind.len > 0 && kind.compare_to("@import") != 0 && kind.compare_to("import") != 0) return false;
				if (push_if(
					paths,
					allocator,
					string::format(allocator, "%s/%s", dir, specifier),
					out_targets
				)) return true;
				for (usz r = 0; r < roots.len; r++)
				{
					if (push_if(
						paths,
						allocator,
						string::format(allocator, "%s/%s", roots[r], specifier),
						out_targets
					)) return true;
				}
				return false;
			}
		case language::Language.ODIN:
			{
				if (specifier.contains(":")) return false;
				return try_root(
					paths,
					allocator,
					dir,
					specifier,
					{ ".odin" },
					"",
					out_targets
				) || try_roots(
					paths,
					allocator,
					roots,
					specifier,
					{ ".odin" },
					"",
					out_targets
				) || any_file_under(
					paths,
					allocator,
					string::format(allocator, "%s/%s", dir, specifier),
					".odin",
					out_targets
				);
			}
		case language::Language.V:
			{
				if (!specifier.contains(".") && !specifier.contains("/")) return false;
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				return try_roots(
					paths,
					allocator,
					roots,
					rel,
					{ ".v" },
					"",
					out_targets
				) || any_file_under(paths, allocator, string::format(allocator, "%s/%s", dir, rel), ".v", out_targets);
			}
		case language::Language.NIM:
			{
				if (line_starts(specifier, "std/")) return false;
				String rel = replace_seps(allocator, specifier, '/', '.', '/');
				rel = strip_dotted(allocator, rel, "./");
				return try_roots(paths, allocator, roots, rel, { ".nim" }, "", out_targets);
			}
		case language::Language.JAVA:
			{
				if (specifier.starts_with("java.") || specifier.starts_with("javax.")) return false;
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				return try_module_drop(paths, allocator, roots, rel, { ".java" }, "", out_targets);
			}
		case language::Language.KOTLIN:
			{
				if (specifier.starts_with("kotlin.")) return false;
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				return try_module_drop(paths, allocator, roots, rel, { ".kt", ".kts" }, "", out_targets);
			}
		case language::Language.SCALA:
			{
				String spec = trim_spaces(specifier);
				if (line_starts(spec, "import ")) spec = trim_spaces(spec[7:spec.len - 7]);
				if (spec.starts_with("scala.") || spec.starts_with("java.")) return false;
				String rel = replace_seps(allocator, spec, '.', '.', '/');
				return try_module_drop(paths, allocator, roots, rel, { ".scala", ".sc" }, "", out_targets);
			}
		case language::Language.C_SHARP:
			{
				if (specifier.starts_with("System")) return false;
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				return try_module_drop(paths, allocator, roots, rel, { ".cs" }, "", out_targets);
			}
		case language::Language.CSS:
			{
				return try_root(
					paths,
					allocator,
					dir,
					specifier,
					{ "", ".css" },
					"",
					out_targets
				) || try_roots(paths, allocator, roots, specifier, { "", ".css" }, "", out_targets);
			}
		case language::Language.HTML:
			{
				if (kind.len > 0 && kind.compare_to("src") != 0 && kind.compare_to("href") != 0) return false;
				if (specifier.starts_with("http") || specifier.starts_with("//")) return false;
				return try_root(paths, allocator, dir, specifier, { "" }, "", out_targets);
			}
		case language::Language.LUA:
			{
				if (kind.len > 0 && kind.compare_to("require") != 0) return false;
				String rel = module_rel(allocator, specifier);
				if (push_if(
					paths,
					allocator,
					string::format(allocator, "%s/%s.lua", dir, rel),
					out_targets
				)) return true;
				if (push_if(
					paths,
					allocator,
					string::format(allocator, "%s/%s/init.lua", dir, rel),
					out_targets
				)) return true;
				return try_roots(paths, allocator, roots, rel, { ".lua" }, "init.lua", out_targets);
			}
		case language::Language.PHP:
			{
				if (specifier.contains("\\"))
				{
					for (sz p = 0; p < ctx.psr4.len(); p++)
					{
						String prefix = ctx.psr4[p].prefix;
						if (specifier.len < prefix.len || specifier[0:prefix.len].compare_to(prefix) != 0) continue;
						String rest = specifier[prefix.len:specifier.len - prefix.len];
						String rel  = replace_seps(allocator, rest, '\\', '\\', '/');
						if (try_roots(
							paths,
							allocator,
							{ ctx.psr4[p].dir },
							rel,
							{ ".php" },
							"",
							out_targets
						)) return true;
					}
					String rel = replace_seps(allocator, specifier, '\\', '\\', '/');
					return try_roots(paths, allocator, roots, rel, { ".php" }, "", out_targets);
				}
				return try_root(paths, allocator, dir, specifier, { "" }, "", out_targets);
			}
		case language::Language.RUBY:
			{
				String rel = specifier;
				if (kind.compare_to("require_relative") == 0)
				{
					return try_root(paths, allocator, dir, rel, { ".rb" }, "", out_targets);
				}
				if (kind.len > 0 && kind.compare_to("require") != 0 && kind.compare_to("load") != 0) return false;
				return try_roots(paths, allocator, roots, rel, { ".rb" }, "", out_targets);
			}
		case language::Language.R:
			{
				if (kind.len > 0 && kind.compare_to("source") != 0 && kind.compare_to("sys.source") != 0) return false;
				return try_root(paths, allocator, dir, specifier, { ".R", ".r", "" }, "", out_targets);
			}
		case language::Language.JULIA:
			{
				if (kind.len > 0)
				{
					if (kind.compare_to("include") != 0) return false;
					return try_root(paths, allocator, dir, specifier, { "", ".jl" }, "", out_targets);
				}
				// using/import: package or relative file
				if (try_roots(paths, allocator, roots, specifier, { "", ".jl" }, "", out_targets)) return true;
				return try_roots(
					paths,
					allocator,
					roots,
					string::format(allocator, "%s/src/%s", specifier, specifier),
					{ "", ".jl" },
					"",
					out_targets
				);
			}
		case language::Language.HASKELL:
			{
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				List{String} hs;
				hs.init(tmem);
				for (sz i = 0; i < ctx.hs_sources.len(); i++) hs.push(ctx.hs_sources[i]);
				for (usz r = 0; r < roots.len; r++) hs.push(roots[r]);
				return try_roots(paths, allocator, hs.entries[0:hs.len()], rel, { ".hs", ".lhs" }, "", out_targets);
			}
		case language::Language.GLEAM:
			{
				if (specifier.starts_with("gleam/")) return false;
				String rel = module_rel(allocator, specifier);
				return try_roots(paths, allocator, roots, rel, { ".gleam" }, "", out_targets);
			}
		case language::Language.ERLANG:
			{
				if (kind.compare_to("include_lib") == 0) return false;
				return try_root(
					paths,
					allocator,
					dir,
					specifier,
					{ "" },
					"",
					out_targets
				) || try_roots(paths, allocator, roots, specifier, { "" }, "", out_targets);
			}
		case language::Language.ELIXIR:
			{
				if (kind.len > 0 && kind.compare_to(
					"alias"
				) != 0 && kind.compare_to(
					"import"
				) != 0 && kind.compare_to("require") != 0 && kind.compare_to("use") != 0) return false;
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				rel = snake_path(allocator, rel);
				return try_module_drop(paths, allocator, roots, rel, { ".ex", ".exs" }, "", out_targets);
			}
		case language::Language.DART:
			{
				if (specifier.starts_with("dart:")) return false;
				if (specifier.starts_with("package:"))
				{
					String rest = specifier[8:specifier.len - 8];
					usz slash   = 0;
					while (slash < rest.len && rest[slash] != '/') slash++;
					if (slash >= rest.len) return false;
					String pkg = rest[0:slash];
					String rel = rest[slash + 1:rest.len - slash - 1];
					if (ctx.package_name.len == 0 || pkg.compare_to(ctx.package_name) != 0) return false;
					return try_root(
						paths,
						allocator,
						string::format(allocator, "%s/lib", root),
						rel,
						{ "", ".dart" },
						"",
						out_targets
					);
				}
				return try_root(paths, allocator, dir, specifier, { "", ".dart" }, "", out_targets);
			}
		case language::Language.MARKDOWN:
		case language::Language.MARKDOWN_INLINE:
		case language::Language.NONE:
			return false;
		default:
			return false;
	}
}

fn bool resolve_import(
	ImportContext* ctx,
	String[] roots,
	HashMap{String, int}* paths,
	CardImports[] files,
	Allocator allocator,
	String source_path,
	String specifier,
	String kind,
	bool angled,
	List{String}* out_targets
)
{
	return resolve_import_with_index(
		ctx,
		roots,
		paths,
		files,
		null,
		allocator,
		source_path,
		specifier,
		kind,
		angled,
		out_targets
	);
}