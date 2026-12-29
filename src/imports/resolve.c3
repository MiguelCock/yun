module yun::imports;

import std::collections::list;
import std::collections::map;
import yun::language;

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
			return resolve_javascript_import(ctx, paths, allocator, dir, roots, specifier, kind, out_targets);
		case language::Language.PYTHON:
			return resolve_python_import(paths, allocator, dir, roots, specifier, out_targets);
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
			return resolve_go_import(ctx, paths, allocator, root, specifier, out_targets);
		case language::Language.RUST:
			return resolve_rust_import(paths, allocator, root, source_path, specifier, out_targets);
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
				if (specifier.starts_with("std/")) return false;
				String rel = specifier.trim(" \t\r");
				if (rel.starts_with("./"))
				{
					rel = rel[2:rel.len - 2];
				}
				else if (!rel.starts_with("../") && !rel.contains("/") && rel.contains("."))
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
				String spec = specifier.trim(" \t\r");
				if (spec.starts_with("import ")) spec = spec[7:spec.len - 7].trim(" \t\r");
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
			return resolve_php_import(ctx, paths, allocator, dir, roots, specifier, out_targets);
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
			return resolve_julia_import(paths, allocator, dir, roots, root, specifier, kind, out_targets);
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
			return resolve_bash_import(paths, allocator, dir, roots, root, specifier, kind, out_targets);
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