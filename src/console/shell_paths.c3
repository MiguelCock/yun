module yun::console;

import std::core::dstring;
import std::io::path;

fn bool console_path_separator(char c)
{
	return c == '/' || c == '\\';
}

fn bool console_path_separator_equal(char a, char b)
{
	if (a == b) return true;
	return console_path_separator(a) && console_path_separator(b);
}

fn String console_path_trim_trailing(String path)
{
	if (path.len == 0) return path;
	usz len = path.len;
	while (len > 1 && console_path_separator(path[len - 1]))
	{
		if (len == 3 && path[1] == ':') break;
		len--;
	}
	return path[0:len];
}

fn bool console_path_is_absolute(String path)
{
	if (path.len == 0) return false;
	if (path[0] == '/') return true;
	if (path.len >= 3 && path[1] == ':' && console_path_separator(path[2])) return true;
	return path.len >= 2 && console_path_separator(path[0]) && console_path_separator(path[1]);
}

fn bool console_path_is_inside(String root, String path)
{
	if (root.len == 0 || path.len == 0) return false;
	String trimmed_root = console_path_trim_trailing(root);
	if (trimmed_root.len == 0 || path.len < trimmed_root.len) return false;
	for (usz i = 0; i < trimmed_root.len; i++)
	{
		if (!console_path_separator_equal(path[i], trimmed_root[i])) return false;
	}
	if (path.len == trimmed_root.len) return true;
	if (console_path_separator(trimmed_root[trimmed_root.len - 1])) return true;
	char next = path[trimmed_root.len];
	return console_path_separator(next);
}

fn String console_normalize_path(Allocator allocator, String path)
{
	if (path.len == 0) return "";
	String copy        = path.copy(allocator);
	String? normalized = path::normalize(copy);
	if (catch err = normalized)
	{
		copy.free(allocator);
		return "";
	}
	return normalized;
}

fn String console_path_join(Allocator allocator, String base, String relative)
{
	if (relative.len == 0) return console_normalize_path(allocator, base);
	if (console_path_is_absolute(relative)) return console_normalize_path(allocator, relative);
	DString out;
	out.init(allocator, base.len + relative.len + 2);
	if (base.len > 0)
	{
		out.append_string(base);
		if (!console_path_separator(base[base.len - 1])) out.append_char('/');
	}
	out.append_string(relative);
	String joined = out.str_view().copy(allocator);
	out.free();
	String normalized = console_normalize_path(allocator, joined);
	joined.free(allocator);
	return normalized;
}

fn String console_display_cwd(Allocator allocator, String root, String cwd)
{
	if (cwd.len == 0) return ".".copy(allocator);
	String trimmed_root = console_path_trim_trailing(root);
	String trimmed_cwd  = console_path_trim_trailing(cwd);
	if (trimmed_root.len > 0 && console_path_is_inside(trimmed_root, trimmed_cwd))
	{
		if (trimmed_cwd.len == trimmed_root.len) return ".".copy(allocator);
		usz start = trimmed_root.len;
		if (!console_path_separator(trimmed_root[trimmed_root.len - 1]))
		{
			while (start < trimmed_cwd.len && console_path_separator(trimmed_cwd[start])) start++;
		}
		if (start >= trimmed_cwd.len) return ".".copy(allocator);
		return trimmed_cwd[start..].copy(allocator);
	}
	return trimmed_cwd.len > 0 ? trimmed_cwd.copy(allocator) : ".".copy(allocator);
}

fn String? console_resolve_cwd(Allocator allocator, String root, String current_cwd, String input)
{
	String trimmed = input.trim(" \t\r\n");
	if (trimmed.len == 0) return CONSOLE_CWD_FAILED~;
	String candidate = "";
	if (trimmed.len == 1 && trimmed[0] == '~')
	{
		Path? home = path::home_directory(tmem);
		if (catch err = home) return CONSOLE_CWD_FAILED~;
		candidate = ((String)home).copy(allocator);
	}
	else if (trimmed.len > 1 && trimmed[0] == '~' && console_path_separator(trimmed[1]))
	{
		Path? home = path::home_directory(tmem);
		if (catch err = home) return CONSOLE_CWD_FAILED~;
		candidate = console_path_join(allocator, (String)home, trimmed[2..]);
	}
	else if (console_path_is_absolute(trimmed))
	{
		candidate = console_normalize_path(allocator, trimmed);
	}
	else
	{
		String base = root.len > 0 ? root : current_cwd;
		candidate = console_path_join(allocator, base, trimmed);
	}
	if (candidate.len == 0 || !path::is_dir((Path)candidate))
	{
		if (candidate.len > 0) candidate.free(allocator);
		return CONSOLE_CWD_FAILED~;
	}
	return candidate;
}

fn String? console_existing_cwd(Allocator allocator, String path)
{
	String candidate = console_normalize_path(allocator, path.trim(" \t\r\n"));
	if (candidate.len == 0 || !path::is_dir((Path)candidate))
	{
		if (candidate.len > 0) candidate.free(allocator);
		return CONSOLE_CWD_FAILED~;
	}
	return candidate;
}