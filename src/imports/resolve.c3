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

fn bool try_js_target(
	HashMap{String, int}* paths,
	Allocator allocator,
	String base,
	String[] exts,
	List{String}* out_targets
)
{
	if (try_base(paths, allocator, base, exts, "", out_targets)) return true;
	return try_root(paths, allocator, base, "index", exts, "", out_targets);
}

fn bool is_external_specifier(String specifier)
{
	return specifier.starts_with(
		"http://"
	) || specifier.starts_with(
		"https://"
	) || specifier.starts_with(
		"//"
	) || specifier.starts_with(
		"data:"
	) || specifier.starts_with("mailto:") || specifier.starts_with("javascript:") || specifier.starts_with("#");
}

fn bool try_scss_target(
	HashMap{String, int}* paths,
	Allocator allocator,
	String base_dir,
	String specifier,
	List{String}* out_targets
)
{
	String[] exts = { "", ".scss", ".sass", ".css" };
	if (try_root(paths, allocator, base_dir, specifier, exts, "index", out_targets)) return true;
	String dir_part  = "";
	String file_part = specifier;
	for (usz i = 0; i < specifier.len; i++)
	{
		if (specifier[i] == '/' || specifier[i] == '\\')
		{
			dir_part = specifier[0:i + 1];
			file_part = specifier[i + 1:specifier.len - i - 1];
		}
	}
	if (file_part.len > 0)
	{
		String rel = string::format(allocator, "%s_%s", dir_part, file_part);
		if (try_root(paths, allocator, base_dir, rel, exts, "index", out_targets)) return true;
		String index_rel = string::format(allocator, "%s/_index", specifier);
		if (try_root(paths, allocator, base_dir, index_rel, exts, "", out_targets)) return true;
	}
	return false;
}

fn bool push_roots_dirs(
	HashMap{String, int}* paths,
	Allocator allocator,
	String[] roots,
	String rel,
	String[] exts,
	List{String}* out_targets
)
{
	bool found = false;
	for (usz r = 0; r < roots.len; r++)
	{
		String dir = rel.len == 0 ? roots[r] : string::format(allocator, "%s/%s", roots[r], rel);
		if (push_files_in_dir(paths, allocator, dir, exts, out_targets)) found = true;
	}
	return found;
}

fn String strip_backticks(Allocator allocator, String s)
{
	if (!s.contains("`")) return s;
	DString out;
	out.init(allocator, (sz)s.len);
	for (usz i = 0; i < s.len; i++)
	{
		if (s[i] != '`') out.append_char(s[i]);
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String path_file_stem(String path)
{
	usz slash = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') slash = i + 1;
	}
	usz dot = path.len;
	for (usz i = slash; i < path.len; i++)
	{
		if (path[i] == '.')
		{
			dot = i;
			break;
		}
	}
	return path[slash:dot - slash];
}

fn String rust_module_dir(Allocator allocator, String source_path)
{
	String dir  = dir_of(allocator, source_path);
	String stem = path_file_stem(source_path);
	if (stem.compare_to("main") == 0 || stem.compare_to("lib") == 0) return dir;
	return string::format(allocator, "%s/%s", dir, stem);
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
				if (try_root(paths, allocator, dir, specifier, { "" }, "", out_targets)) return true;
				return try_roots(paths, allocator, roots, specifier, { "" }, "", out_targets);
			}
		case language::Language.SLANG:
			{
				if (angled) return false;
				if (try_root(paths, allocator, dir, specifier, { "" }, "", out_targets)) return true;
				if (try_roots(paths, allocator, roots, specifier, { "" }, "", out_targets)) return true;
				if (kind.compare_to("import") == 0)
				{
					String rel = replace_seps(allocator, specifier, '.', '.', '/');
					if (try_root(paths, allocator, dir, rel, { ".slang" }, "", out_targets)) return true;
					return try_roots(paths, allocator, roots, rel, { ".slang" }, "", out_targets);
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
					String base = string::format(allocator, "%s/%s", dir, specifier);
					return try_js_target(paths, allocator, base, JS_EXTS, out_targets);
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
					if (try_js_target(paths, allocator, base, TS_EXTS, out_targets)) return true;
				}
				if (ctx.ts_base.len > 0)
				{
					String base = string::format(allocator, "%s/%s", ctx.ts_base, specifier);
					if (try_js_target(paths, allocator, base, TS_EXTS, out_targets)) return true;
				}
				for (usz r = 0; r < roots.len; r++)
				{
					String base = string::format(allocator, "%s/%s", roots[r], specifier);
					if (try_js_target(paths, allocator, base, TS_EXTS, out_targets)) return true;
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
					if (rest.len == 0)
					{
						return try_root(paths, allocator, base, "__init__", { ".py" }, "", out_targets);
					}
					String rel = replace_seps(allocator, rest, '.', '.', '/');
					return try_root(paths, allocator, base, rel, { ".py" }, "__init__.py", out_targets);
				}
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				return try_roots(paths, allocator, roots, rel, { ".py" }, "__init__.py", out_targets);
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
				if (ctx.go_module.len > 0)
				{
					if (specifier.compare_to(ctx.go_module) == 0)
					{
						rel = "";
					}
					else if (specifier.len > ctx.go_module.len + 1 && specifier[0:ctx.go_module.len].compare_to(
						ctx.go_module
					) == 0 && specifier[ctx.go_module.len] == '/')
					{
						rel = specifier[ctx.go_module.len + 1:specifier.len - ctx.go_module.len - 1];
					}
				}
				rel = strip_dotted(allocator, rel, "");
				String dir_base = rel.len == 0 ? root : string::format(allocator, "%s/%s", root, rel);
				String[1] exts  = { ".go" };
				return push_files_in_dir(paths, allocator, dir_base, exts[0:1], out_targets);
			}
		case language::Language.RUST:
			{
				String spec = specifier;
				String rel  = "";
				String base = "";
				if (spec.starts_with("crate::"))
				{
					base = string::format(allocator, "%s/src", root);
					rel = replace_seps(allocator, spec[7:spec.len - 7], ':', ':', '/');
					return try_module_drop(paths, allocator, { base }, rel, { ".rs" }, "mod.rs", out_targets);
				}
				if (spec.starts_with("self::"))
				{
					base = rust_module_dir(allocator, source_path);
					rel = replace_seps(allocator, spec[6:spec.len - 6], ':', ':', '/');
					return try_module_drop(paths, allocator, { base }, rel, { ".rs" }, "mod.rs", out_targets);
				}
				if (spec.starts_with("super::"))
				{
					base = rust_module_dir(allocator, source_path);
					String rest = spec;
					while (rest.starts_with("super::"))
					{
						base = dir_of(allocator, base);
						rest = rest[7:rest.len - 7];
					}
					rel = replace_seps(allocator, rest, ':', ':', '/');
					return try_module_drop(paths, allocator, { base }, rel, { ".rs" }, "mod.rs", out_targets);
				}
				if (spec.contains("::"))
				{
					rel = replace_seps(allocator, spec, ':', ':', '/');
					base = string::format(allocator, "%s/src", root);
					if (try_module_drop(paths, allocator, { base }, rel, { ".rs" }, "mod.rs", out_targets)) return true;
					String mod_dir = rust_module_dir(allocator, source_path);
					return try_module_drop(paths, allocator, { mod_dir }, rel, { ".rs" }, "mod.rs", out_targets);
				}
				String mod_dir = rust_module_dir(allocator, source_path);
				if (try_root(paths, allocator, mod_dir, spec, { ".rs" }, "mod.rs", out_targets)) return true;
				base = string::format(allocator, "%s/src", root);
				return try_root(paths, allocator, base, spec, { ".rs" }, "mod.rs", out_targets);
			}
		case language::Language.ZIG:
			{
				if (kind.len > 0 && kind.compare_to("@import") != 0 && kind.compare_to("import") != 0) return false;
				if (try_root(paths, allocator, dir, specifier, { "" }, "", out_targets)) return true;
				return try_roots(paths, allocator, roots, specifier, { "" }, "", out_targets);
			}
		case language::Language.ODIN:
			{
				if (specifier.contains(":")) return false;
				if (try_root(paths, allocator, dir, specifier, { ".odin" }, "", out_targets)) return true;
				if (try_roots(paths, allocator, roots, specifier, { ".odin" }, "", out_targets)) return true;
				String[1] exts = { ".odin" };
				String pdir    = string::format(allocator, "%s/%s", dir, specifier);
				if (push_files_in_dir(paths, allocator, pdir, exts[0:1], out_targets)) return true;
				for (usz r = 0; r < roots.len; r++)
				{
					String rdir = string::format(allocator, "%s/%s", roots[r], specifier);
					if (push_files_in_dir(paths, allocator, rdir, exts[0:1], out_targets)) return true;
				}
				return false;
			}
		case language::Language.V:
			{
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				if (try_roots(paths, allocator, roots, rel, { ".v" }, "", out_targets)) return true;
				String[1] exts = { ".v" };
				String pdir    = string::format(allocator, "%s/%s", dir, rel);
				if (push_files_in_dir(paths, allocator, pdir, exts[0:1], out_targets)) return true;
				return push_roots_dirs(paths, allocator, roots, rel, exts[0:1], out_targets);
			}
		case language::Language.NIM:
			{
				if (line_starts(specifier, "std/")) return false;
				String rel = trim_spaces(specifier);
				if (line_starts(rel, "./"))
				{
					rel = rel[2:rel.len - 2];
				}
				else if (!line_starts(rel, "../") && !rel.contains("/") && rel.contains("."))
				{
					rel = replace_seps(allocator, rel, '.', '.', '/');
				}
				return try_roots(paths, allocator, roots, rel, { ".nim" }, "", out_targets);
			}
		case language::Language.JAVA:
			{
				if (specifier.starts_with("java.") || specifier.starts_with("javax.")) return false;
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				if (kind.compare_to("*") == 0)
				{
					if (try_module_drop(paths, allocator, roots, rel, { ".java" }, "", out_targets)) return true;
					String[1] exts = { ".java" };
					return push_roots_dirs(paths, allocator, roots, rel, exts[0:1], out_targets);
				}
				if (try_module_drop(paths, allocator, roots, rel, { ".java" }, "", out_targets)) return true;
				String[1] exts = { ".java" };
				return push_roots_dirs(paths, allocator, roots, rel, exts[0:1], out_targets);
			}
		case language::Language.KOTLIN:
			{
				if (specifier.starts_with("kotlin.")) return false;
				String clean = strip_backticks(allocator, specifier);
				String rel   = replace_seps(allocator, clean, '.', '.', '/');
				if (kind.compare_to("*") == 0)
				{
					String[2] exts = { ".kt", ".kts" };
					return push_roots_dirs(paths, allocator, roots, rel, exts[0:2], out_targets);
				}
				if (try_module_drop(paths, allocator, roots, rel, { ".kt", ".kts" }, "", out_targets)) return true;
				String[2] exts = { ".kt", ".kts" };
				return push_roots_dirs(paths, allocator, roots, rel, exts[0:2], out_targets);
			}
		case language::Language.SCALA:
			{
				String spec = trim_spaces(specifier);
				if (line_starts(spec, "import ")) spec = trim_spaces(spec[7:spec.len - 7]);
				if (spec.starts_with("scala.") || spec.starts_with("java.")) return false;
				String rel = replace_seps(allocator, spec, '.', '.', '/');
				if (try_module_drop(paths, allocator, roots, rel, { ".scala", ".sc" }, "", out_targets)) return true;
				String[2] exts = { ".scala", ".sc" };
				return push_roots_dirs(paths, allocator, roots, rel, exts[0:2], out_targets);
			}
		case language::Language.C_SHARP:
			{
				String spec = specifier;
				if (spec.starts_with("global::")) spec = spec[8:spec.len - 8];
				if (spec.starts_with(
					"System."
				) || spec.starts_with("System::") || spec.compare_to("System") == 0) return false;
				String rel = replace_seps(allocator, spec, '.', '.', '/');
				if (try_module_drop(paths, allocator, roots, rel, { ".cs" }, "", out_targets)) return true;
				String[1] exts = { ".cs" };
				return push_roots_dirs(paths, allocator, roots, rel, exts[0:1], out_targets);
			}
		case language::Language.CSS:
			{
				if (is_external_specifier(specifier)) return false;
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
		case language::Language.SCSS:
		case language::Language.SASS:
			{
				if (is_external_specifier(specifier) || specifier.starts_with("sass:")) return false;
				if (try_scss_target(paths, allocator, dir, specifier, out_targets)) return true;
				for (usz r = 0; r < roots.len; r++)
				{
					if (try_scss_target(paths, allocator, roots[r], specifier, out_targets)) return true;
				}
				return false;
			}
		case language::Language.LESS:
			{
				if (is_external_specifier(specifier)) return false;
				return try_root(
					paths,
					allocator,
					dir,
					specifier,
					{ "", ".less", ".css" },
					"",
					out_targets
				) || try_roots(paths, allocator, roots, specifier, { "", ".less", ".css" }, "", out_targets);
			}
		case language::Language.HTML:
		case language::Language.VUE:
		case language::Language.HEEX:
			{
				if (kind.len > 0 && kind.compare_to("src") != 0 && kind.compare_to("href") != 0) return false;
				if (is_external_specifier(specifier) || specifier.starts_with("?")) return false;
				if (specifier[0] == '/')
				{
					return try_root(paths, allocator, root, specifier[1:specifier.len - 1], { "" }, "", out_targets);
				}
				if (try_root(paths, allocator, dir, specifier, { "" }, "", out_targets)) return true;
				return try_roots(paths, allocator, roots, specifier, { "" }, "", out_targets);
			}
		case language::Language.LUA:
			{
				if (kind.len > 0 && kind.compare_to(
					"require"
				) != 0 && kind.compare_to("dofile") != 0 && kind.compare_to("loadfile") != 0) return false;
				if (kind.len > 0 && kind.compare_to("require") != 0)
				{
					if (try_root(paths, allocator, dir, specifier, { "", ".lua" }, "", out_targets)) return true;
					return try_roots(paths, allocator, roots, specifier, { "", ".lua" }, "", out_targets);
				}
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				if (try_root(paths, allocator, dir, rel, { "", ".lua" }, "init.lua", out_targets)) return true;
				return try_roots(paths, allocator, roots, rel, { "", ".lua" }, "init.lua", out_targets);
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
				if (try_root(paths, allocator, dir, specifier, { ".php", "" }, "", out_targets)) return true;
				return try_roots(paths, allocator, roots, specifier, { ".php", "" }, "", out_targets);
			}
		case language::Language.RUBY:
			{
				String rel = specifier;
				if (kind.compare_to("require_relative") == 0)
				{
					return try_root(paths, allocator, dir, rel, { ".rb", "" }, "", out_targets);
				}
				if (kind.len > 0 && kind.compare_to("require") != 0 && kind.compare_to("load") != 0) return false;
				return try_roots(paths, allocator, roots, rel, { ".rb", "" }, "", out_targets);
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
				if (specifier[0] == '.')
				{
					usz dots = 0;
					while (dots < specifier.len && specifier[dots] == '.') dots++;
					String rest = specifier[dots:specifier.len - dots];
					if (rest.len == 0) return false;
					String base = dir;
					usz back    = 0;
					while (back < dots)
					{
						if (back > 0) base = dir_of(allocator, base);
						back++;
					}
					String rel = replace_seps(allocator, rest, '.', '.', '/');
					return try_root(paths, allocator, base, rel, { "", ".jl" }, "", out_targets);
				}
				String rel = replace_seps(allocator, specifier, '.', '.', '/');
				if (try_roots(paths, allocator, roots, rel, { "", ".jl" }, "", out_targets)) return true;
				if (try_root(
					paths,
					allocator,
					root,
					string::format(allocator, "src/%s", rel),
					{ "", ".jl" },
					"",
					out_targets
				))
				{
					return true;
				}
				return false;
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
		case language::Language.BASH:
			{
				if (kind.len > 0 && kind.compare_to("source") != 0 && kind.compare_to(".") != 0) return false;
				if (specifier[0] == '/')
				{
					return try_root(
						paths,
						allocator,
						root,
						specifier[1:specifier.len - 1],
						{ "", ".sh", ".bash", ".zsh" },
						"",
						out_targets
					);
				}
				if (try_root(
					paths,
					allocator,
					dir,
					specifier,
					{ "", ".sh", ".bash", ".zsh" },
					"",
					out_targets
				)) return true;
				return try_roots(paths, allocator, roots, specifier, { "", ".sh", ".bash", ".zsh" }, "", out_targets);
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