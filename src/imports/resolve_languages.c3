module yun::imports;

import std::collections::list;
import std::collections::map;

fn bool resolve_javascript_import(
	ImportContext* ctx,
	HashMap{String, int}* paths,
	Allocator allocator,
	String dir,
	String[] roots,
	String specifier,
	String kind,
	List{String}* out_targets
)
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

fn bool resolve_python_import(
	HashMap{String, int}* paths,
	Allocator allocator,
	String dir,
	String[] roots,
	String specifier,
	List{String}* out_targets
)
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

fn bool resolve_go_import(
	ImportContext* ctx,
	HashMap{String, int}* paths,
	Allocator allocator,
	String root,
	String specifier,
	List{String}* out_targets
)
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

fn bool resolve_rust_import(
	HashMap{String, int}* paths,
	Allocator allocator,
	String root,
	String source_path,
	String specifier,
	List{String}* out_targets
)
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

fn bool resolve_php_import(
	ImportContext* ctx,
	HashMap{String, int}* paths,
	Allocator allocator,
	String dir,
	String[] roots,
	String specifier,
	List{String}* out_targets
)
{
	if (specifier.contains("\\"))
	{
		for (sz p = 0; p < ctx.psr4.len(); p++)
		{
			String prefix = ctx.psr4[p].prefix;
			if (specifier.len < prefix.len || specifier[0:prefix.len].compare_to(prefix) != 0) continue;
			String rest = specifier[prefix.len:specifier.len - prefix.len];
			String rel  = replace_seps(allocator, rest, '\\', '\\', '/');
			if (try_roots(paths, allocator, { ctx.psr4[p].dir }, rel, { ".php" }, "", out_targets)) return true;
		}
		String rel = replace_seps(allocator, specifier, '\\', '\\', '/');
		return try_roots(paths, allocator, roots, rel, { ".php" }, "", out_targets);
	}
	if (try_root(paths, allocator, dir, specifier, { ".php", "" }, "", out_targets)) return true;
	return try_roots(paths, allocator, roots, specifier, { ".php", "" }, "", out_targets);
}

fn bool resolve_julia_import(
	HashMap{String, int}* paths,
	Allocator allocator,
	String dir,
	String[] roots,
	String root,
	String specifier,
	String kind,
	List{String}* out_targets
)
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
	if (try_root(paths, allocator, root, string::format(allocator, "src/%s", rel), { "", ".jl" }, "", out_targets))
	{
		return true;
	}
	return false;
}

fn bool resolve_bash_import(
	HashMap{String, int}* paths,
	Allocator allocator,
	String dir,
	String[] roots,
	String root,
	String specifier,
	String kind,
	List{String}* out_targets
)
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
	if (try_root(paths, allocator, dir, specifier, { "", ".sh", ".bash", ".zsh" }, "", out_targets)) return true;
	return try_roots(paths, allocator, roots, specifier, { "", ".sh", ".bash", ".zsh" }, "", out_targets);
}