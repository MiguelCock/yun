module yun::image_picker;

import std::os::env;
import yun::image;

fn String file_name_style(String path, bool windows_style)
{
	usz start = 0;
	for (usz i = 0; i < path.len; i++)
	{
		if (path_is_separator(path[i], windows_style)) start = i + 1;
	}
	return path[start:path.len - start];
}

fn String file_name(String path)
{
	return file_name_style(path, path_is_windows_style(path));
}

fn bool path_is_separator(char c, bool windows_style)
{
	if (c == '/') return true;
	return windows_style && c == '\\';
}

fn bool path_is_windows_style(String path)
{
	(void)path;
	$if env::WIN32:
		return true;
	$else
		return false;
	$endif
}

fn bool path_is_drive_letter(char c)
{
	return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z');
}

fn usz path_unc_root_len(String path, usz start)
{
	usz i = start;
	while (i < path.len && path_is_separator(path[i], true)) i++;
	while (i < path.len && !path_is_separator(path[i], true)) i++;
	if (i >= path.len) return path.len;
	while (i < path.len && path_is_separator(path[i], true)) i++;
	if (i >= path.len) return path.len;
	while (i < path.len && !path_is_separator(path[i], true)) i++;
	return i;
}

fn bool path_is_device_prefix(String path)
{
	return path.len >= 4 && path[0] == '\\' && path[1] == '\\' && (path[2] == '?' || path[2] == '.') && path[3] == '\\';
}

fn bool path_is_unc_device_prefix(String path)
{
	if (path.len < 8) return false;
	if (path[4] != 'U' && path[4] != 'u') return false;
	if (path[5] != 'N' && path[5] != 'n') return false;
	if (path[6] != 'C' && path[6] != 'c') return false;
	return path_is_separator(path[7], true);
}

fn usz path_root_len(String path, bool windows_style)
{
	if (path.len == 0) return 0;
	if (!windows_style) return path[0] == '/' ? 1 : 0;
	if (path_is_device_prefix(path))
	{
		if (path_is_unc_device_prefix(path)) return path_unc_root_len(path, 8);
		if (path.len >= 7 && path_is_drive_letter(path[4]) && path[5] == ':' && path_is_separator(path[6], true))
		{
			return 7;
		}
		if (path.len >= 6 && path_is_drive_letter(path[4]) && path[5] == ':') return 6;
		usz i = 4;
		while (i < path.len && !path_is_separator(path[i], true)) i++;
		return i;
	}
	if (path.len >= 2 && path_is_drive_letter(path[0]) && path[1] == ':')
	{
		if (path.len >= 3 && path_is_separator(path[2], true)) return 3;
		return 2;
	}
	if (path_is_separator(path[0], true))
	{
		if (path.len >= 2 && path_is_separator(path[1], true))
		{
			return path_unc_root_len(path, 2);
		}
		return 1;
	}
	return 0;
}

fn bool path_parent_style(String path, String* out, bool windows_style)
{
	if (path.len == 0) return false;
	usz root = path_root_len(path, windows_style);
	usz end  = path.len;
	while (end > root && path_is_separator(path[end - 1], windows_style)) end--;
	if (end <= root) return false;
	usz sep = end;
	while (sep > root && !path_is_separator(path[sep - 1], windows_style)) sep--;
	if (sep > root)
	{
		*out = path[0:sep - 1];
		return true;
	}
	if (root == 1 && path_is_separator(path[0], windows_style))
	{
		*out = path[0:1];
		return true;
	}
	if (root >= 3 && path_is_separator(path[root - 1], windows_style))
	{
		*out = path[0:root];
		return true;
	}
	return false;
}

fn bool path_parent(String path, String* out)
{
	return path_parent_style(path, out, path_is_windows_style(path));
}

fn bool image_path_supported(String path)
{
	return image::supported(path);
}

fn bool entry_before(Entry a, Entry b)
{
	if (a.parent != b.parent) return a.parent;
	if (a.dir != b.dir) return a.dir;
	String an = file_name(a.path);
	String bn = file_name(b.path);
	int cmp   = an.compare_to_ignore_case(bn);
	if (cmp != 0) return cmp < 0;
	return an.compare_to(bn) < 0;
}