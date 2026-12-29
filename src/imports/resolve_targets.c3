module yun::imports;

import std::collections::list;
import std::collections::map;
import std::core::dstring;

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