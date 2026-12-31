module yun::project;

import raylib6::rl;
import std::core::mem::alloc;
import std::io::path;

fn String path_trim_trailing_separators(String path)
{
	if (path.len == 0) return path;
	usz len = path.len;
	while (len > 1 && (path[len - 1] == '/' || path[len - 1] == '\\'))
	{
		if (len == 3 && path[1] == ':') break;
		len--;
	}
	return path[0:len];
}

fn bool path_separator_equal(char a, char b)
{
	if (a == b) return true;
	return (a == '/' || a == '\\') && (b == '/' || b == '\\');
}

fn bool path_prefix_equal(String path, String prefix)
{
	if (path.len < prefix.len) return false;
	for (usz i = 0; i < prefix.len; i++)
	{
		if (!path_separator_equal(path[i], prefix[i])) return false;
	}
	return true;
}

fn bool path_is_inside(String root, String abs)
{
	if (root.len == 0) return false;
	String trimmed_root = path_trim_trailing_separators(root);
	if (trimmed_root.len == 0 || abs.len < trimmed_root.len) return false;
	if (!path_prefix_equal(abs, trimmed_root)) return false;
	if (abs.len == trimmed_root.len) return true;
	char last = trimmed_root[trimmed_root.len - 1];
	if (last == '/' || last == '\\') return true;
	char next = abs[trimmed_root.len];
	return next == '/' || next == '\\';
}

fn bool basename_is_ignored(String path)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	String component = path[start:path.len - start];
	foreach (String ignored : IGNORED_NAMES)
	{
		if (component.compare_to(ignored) == 0) return true;
	}
	return false;
}

fn int path_compare(void* a, void* b)
{
	Path pa = *(Path*)a;
	Path pb = *(Path*)b;
	return ((String)pa).compare_to((String)pb);
}

fn String collision_name(Allocator allocator, String stem, String ext, int index)
{
	if (index <= 0) return string::format(allocator, "%s%s", stem, ext);
	return string::format(allocator, "%s (%d)%s", stem, index, ext);
}

fn usz path_basename_start(String path)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path[i] == '/' || path[i] == '\\') start = i + 1;
	}
	return start;
}

fn usz path_extension_dot(String path)
{
	usz base = path_basename_start(path);
	usz dot  = path.len;
	for (usz i = base; i < path.len; i++)
	{
		if (path[i] == '.') dot = i;
	}
	if (dot == path.len || dot <= base) return path.len;
	return dot;
}

fn String file_stem(String path_str)
{
	usz base = path_basename_start(path_str);
	usz dot  = path_extension_dot(path_str);
	if (dot < path_str.len) return path_str[base:dot - base];
	return path_str[base:path_str.len - base];
}

fn String file_ext(String path_str)
{
	usz dot = path_extension_dot(path_str);
	if (dot >= path_str.len) return "";
	return path_str[dot:path_str.len - dot];
}

fn bool path_name_reserved_windows(String name)
{
	usz base    = path_basename_start(name);
	usz dot     = path_extension_dot(name);
	String stem = name[base:(dot < name.len ? dot : name.len) - base];
	if (stem.len == 0) return false;
	String upper = stem.copy(tmem);
	for (usz i = 0; i < upper.len; i++)
	{
		char c = upper[i];
		if (c >= 'a' && c <= 'z') upper[i] = (char)(c - 32);
	}
	bool reserved = upper.compare_to(
		"CON"
	) == 0 || upper.compare_to("PRN") == 0 || upper.compare_to("AUX") == 0 || upper.compare_to("NUL") == 0;
	if (!reserved && upper.len == 4 && (upper.starts_with("COM") || upper.starts_with("LPT")))
	{
		char digit = upper[3];
		reserved = digit >= '1' && digit <= '9';
	}
	return reserved;
}

fn String? resolve_path(Allocator allocator, String arg)
{
	if (arg.len == 0) return RESOLVE_FAILED~;
	if (arg[0] == '~')
	{
		Path? home = path::home_directory(allocator);
		if (catch err = home) return RESOLVE_FAILED~;
		if (arg.len == 1) return (String)home;
		Path? resolved = ((Path)home).append(allocator, arg[2..]);
		((String)home).free(allocator);
		return resolved;
	}
	if (arg[0] == '/' || (arg.len > 1 && arg[1] == ':')) return arg.copy(allocator);
	Path? cwd = path::cwd(allocator);
	if (catch err = cwd) return RESOLVE_FAILED~;
	Path? resolved = cwd.append(allocator, arg);
	((String)cwd).free(allocator);
	return resolved;
}

fn bool is_valid_name(String name)
{
	if (name.len == 0 || name.len > 255) return false;
	if (name.compare_to(".") == 0 || name.compare_to("..") == 0) return false;
	if (name[0] == ' ' || name[name.len - 1] == ' ' || name[name.len - 1] == '.') return false;
	for (usz i = 0; i < name.len; i++)
	{
		char c = name[i];
		if ((int)c < 32 || (int)c == 127) return false;
		if (c == '/' || c == '\\' || c == ':' || c == '*' || c == '?' || c == '"' || c == '<' || c == '>' || c == '|')
		{
			return false;
		}
	}
	if (path_name_reserved_windows(name)) return false;
	return true;
}

fn bool is_nested_repo(String dir)
{
	@pool()
	{
		Path? git = ((Path)dir).append(tmem, ".git");
		if (catch err = git) return false;
		return path::exists(git);
	};
}