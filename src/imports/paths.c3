module yun::imports;

import raylib6::rl;
import std::collections::list;
import std::collections::map;
import std::core::dstring;
import std::io::path;

fn String dir_of(Allocator allocator, String path)
{
	String dir = rl::get_prev_directory_path((ZString)path.ptr).str_view();
	return dir.copy(allocator);
}

fn String module_rel(Allocator allocator, String spec)
{
	DString out;
	out.init(allocator, spec.len);
	usz i = 0;
	while (i < spec.len)
	{
		if (spec[i] == ':' && i + 1 < spec.len && spec[i + 1] == ':')
		{
			out.append_char('/');
			i += 2;
			continue;
		}
		out.append_char(spec[i]);
		i++;
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn bool any_candidate(
	HashMap{String, int}* paths,
	Allocator allocator,
	String base,
	String[] suffixes,
	String* out_path
)
{
	for (usz i = 0; i < suffixes.len; i++)
	{
		String candidate = string::format(allocator, "%s%s", base, suffixes[i]);
		if (paths.has_key(candidate))
		{
			*out_path = candidate;
			return true;
		}
	}
	return false;
}

fn String normalize_import_path(Allocator allocator, String path)
{
	if (path.len == 0) return "";
	String buffer      = path.copy(allocator);
	String? normalized = path::normalize(buffer);
	if (catch err = normalized)
	{
		buffer.free(allocator);
		return "";
	}
	String result = normalized;
	if (result.ptr != buffer.ptr) buffer.free(allocator);
	return result;
}

fn bool push_if(HashMap{String, int}* paths, Allocator allocator, String candidate, List{String}* out)
{
	if (candidate.len == 0) return false;
	String normalized = normalize_import_path(allocator, candidate);
	if (normalized.len == 0) return false;
	if (!paths.has_key(normalized))
	{
		normalized.free(allocator);
		return false;
	}
	out.push(normalized);
	return true;
}

fn bool try_dir(HashMap{String, int}* paths, Allocator allocator, String dir, String[] names, List{String}* out)
{
	for (usz i = 0; i < names.len; i++)
	{
		String candidate = string::format(allocator, "%s/%s", dir, names[i]);
		if (push_if(paths, allocator, candidate, out)) return true;
	}
	return false;
}

fn bool try_root(
	HashMap{String, int}* paths,
	Allocator allocator,
	String root,
	String rel,
	String[] exts,
	String index_name,
	List{String}* out
)
{
	String base = root.len > 0 ? string::format(allocator, "%s/%s", root, rel) : rel;
	for (usz e = 0; e < exts.len; e++)
	{
		String candidate = string::format(allocator, "%s%s", base, exts[e]);
		if (push_if(paths, allocator, candidate, out)) return true;
	}
	if (index_name.len > 0)
	{
		String candidate = string::format(allocator, "%s/%s", base, index_name);
		if (push_if(paths, allocator, candidate, out)) return true;
	}
	return false;
}

fn bool try_base(
	HashMap{String, int}* paths,
	Allocator allocator,
	String base,
	String[] exts,
	String index_name,
	List{String}* out
)
{
	for (usz e = 0; e < exts.len; e++)
	{
		String candidate = string::format(allocator, "%s%s", base, exts[e]);
		if (push_if(paths, allocator, candidate, out)) return true;
	}
	if (index_name.len > 0)
	{
		String candidate = string::format(allocator, "%s/%s", base, index_name);
		if (push_if(paths, allocator, candidate, out)) return true;
	}
	return false;
}

fn bool try_roots(
	HashMap{String, int}* paths,
	Allocator allocator,
	String[] roots,
	String rel,
	String[] exts,
	String index_name,
	List{String}* out
)
{
	for (usz r = 0; r < roots.len; r++)
	{
		if (try_root(paths, allocator, roots[r], rel, exts, index_name, out)) return true;
	}
	return false;
}

fn bool try_module_drop(
	HashMap{String, int}* paths,
	Allocator allocator,
	String[] roots,
	String rel,
	String[] exts,
	String index_name,
	List{String}* out
)
{
	String cur = rel;
	while (cur.len > 0)
	{
		if (try_roots(paths, allocator, roots, cur, exts, index_name, out)) return true;
		usz slash = cur.len;
		while (slash > 0 && cur[slash - 1] != '/') slash--;
		if (slash == 0) break;
		cur = cur[0:slash - 1];
	}
	return false;
}

fn String unescape_backslash(Allocator allocator, String s)
{
	DString out;
	out.init(allocator, s.len);
	usz i = 0;
	while (i < s.len)
	{
		if (s[i] == '\\' && i + 1 < s.len && s[i + 1] == '\\')
		{
			out.append_char('\\');
			i += 2;
			continue;
		}
		out.append_char(s[i]);
		i++;
	}
	String r = out.str_view().copy(allocator);
	out.free();
	return r;
}

fn String snake_path(Allocator allocator, String s)
{
	DString out;
	out.init(allocator, s.len + 8);
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		if (c == '/')
		{
			out.append_char('/');
			continue;
		}
		if (c >= 'A' && c <= 'Z')
		{
			bool prev_lower = i > 0 && ((s[i - 1] >= 'a' && s[i - 1] <= 'z') || (s[i - 1] >= '0' && s[i - 1] <= '9'));
			bool prev_upper = i > 0 && s[i - 1] >= 'A' && s[i - 1] <= 'Z';
			bool next_lower = i + 1 < s.len && s[i + 1] >= 'a' && s[i + 1] <= 'z';
			if (prev_lower || (prev_upper && next_lower)) out.append_char('_');
			out.append_char((char)(c + 32));
		}
		else
		{
			out.append_char(c);
		}
	}
	String r = out.str_view().copy(allocator);
	out.free();
	return r;
}

fn bool push_files_under(
	HashMap{String, int}* paths,
	Allocator allocator,
	String dir_base,
	String[] exts,
	List{String}* out
)
{
	String normalized = normalize_import_path(allocator, dir_base);
	if (normalized.len == 0) return false;
	String prefix = string::format(allocator, "%s/", normalized);
	normalized.free(allocator);
	String[] keys = paths.keys(allocator);
	bool found    = false;
	for (usz i = 0; i < keys.len; i++)
	{
		String key = keys[i];
		if (key.len <= prefix.len || key[0:prefix.len].compare_to(prefix) != 0) continue;
		bool ext_ok = false;
		for (usz e = 0; e < exts.len; e++)
		{
			if (exts[e].len == 0 || key.ends_with(exts[e]))
			{
				ext_ok = true;
				break;
			}
		}
		if (!ext_ok) continue;
		out.push(key.copy(allocator));
		found = true;
	}
	return found;
}

fn bool push_files_in_dir(
	HashMap{String, int}* paths,
	Allocator allocator,
	String dir_base,
	String[] exts,
	List{String}* out
)
{
	String normalized = normalize_import_path(allocator, dir_base);
	if (normalized.len == 0) return false;
	String prefix = string::format(allocator, "%s/", normalized);
	normalized.free(allocator);
	String[] keys = paths.keys(allocator);
	bool found    = false;
	for (usz i = 0; i < keys.len; i++)
	{
		String key = keys[i];
		if (key.len <= prefix.len || key[0:prefix.len].compare_to(prefix) != 0) continue;
		bool nested = false;
		for (usz k = prefix.len; k < key.len; k++)
		{
			if (key[k] == '/' || key[k] == '\\')
			{
				nested = true;
				break;
			}
		}
		if (nested) continue;
		bool ext_ok = false;
		for (usz e = 0; e < exts.len; e++)
		{
			if (exts[e].len == 0 || key.ends_with(exts[e]))
			{
				ext_ok = true;
				break;
			}
		}
		if (!ext_ok) continue;
		out.push(key.copy(allocator));
		found = true;
	}
	return found;
}

fn bool any_file_under(HashMap{String, int}* paths, Allocator allocator, String dir_base, String ext, List{String}* out)
{
	String[1] exts = { ext };
	return push_files_under(paths, allocator, dir_base, exts[0:1], out);
}

fn String replace_seps(Allocator allocator, String s, char from_a, char from_b, char to)
{
	DString out;
	out.init(allocator, s.len);
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		if (c == from_a || c == from_b)
		{
			out.append_char(to);
		}
		else
		{
			out.append_char(c);
		}
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String strip_dotted(Allocator allocator, String s, String prefix)
{
	if (prefix.len == 0 || s.len < prefix.len || s[0:prefix.len].compare_to(prefix) != 0) return s;
	if (s.len > prefix.len)
	{
		char next = s[prefix.len];
		if (next != '/' && next != '.' && next != ':' && next != '\\') return s;
	}
	String rest = s[prefix.len:s.len - prefix.len];
	while (rest.len > 0 && (rest[0] == '/' || rest[0] == '.' || rest[0] == ':' || rest[0] == '\\'))
	{
		rest = rest[1:rest.len - 1];
	}
	return rest;
}