module yun::console;

import libc;
import std::core::dstring;
import std::io::path;
import std::os::env;

const bool PTY_SUPPORTED = env::WIN32 || env::LINUX || env::DARWIN;

faultdef CONSOLE_CWD_FAILED;

enum ConsoleShellKind : int
{
	POSIX,
	POWERSHELL,
	CMD,
}

extern fn CInt console_access(char* path, CInt mode) @cname("access") @feat(LINUX, MACOS);

fn bool console_char_equal_ci(char a, char b)
{
	if (a >= 'A' && a <= 'Z') a = (char)(a + 32);
	if (b >= 'A' && b <= 'Z') b = (char)(b + 32);
	return a == b;
}

fn bool console_equals_ci(String a, String b)
{
	if (a.len != b.len) return false;
	for (usz i = 0; i < a.len; i++)
	{
		if (!console_char_equal_ci(a[i], b[i])) return false;
	}
	return true;
}

fn bool console_starts_with_ci(String text, String prefix)
{
	if (text.len < prefix.len) return false;
	for (usz i = 0; i < prefix.len; i++)
	{
		if (!console_char_equal_ci(text[i], prefix[i])) return false;
	}
	return true;
}

fn String console_trim(String text)
{
	usz start = 0;
	usz end   = text.len;
	while (start < end && (text[start] == ' ' || text[start] == '\t' || text[start] == '\r' || text[start] == '\n'))
	{
		start++;
	}
	while (end > start
		&& (text[end - 1] == ' ' || text[end - 1] == '\t' || text[end - 1] == '\r' || text[end - 1] == '\n'))
	{
		end--;
	}
	return text[start:end - start];
}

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
	String trimmed = console_trim(input);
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
	String candidate = console_normalize_path(allocator, console_trim(path));
	if (candidate.len == 0 || !path::is_dir((Path)candidate))
	{
		if (candidate.len > 0) candidate.free(allocator);
		return CONSOLE_CWD_FAILED~;
	}
	return candidate;
}

fn String console_shell_basename(String shell)
{
	String trimmed = console_path_trim_trailing(console_trim(shell));
	usz start      = 0;
	for (usz i = 0; i < trimmed.len; i++)
	{
		if (console_path_separator(trimmed[i])) start = i + 1;
	}
	return trimmed[start:trimmed.len - start];
}

fn String console_shell_strip_exe(String name)
{
	if (name.len > 4 && console_equals_ci(name[name.len - 4..], ".exe"))
	{
		return name[0:name.len - 4];
	}
	return name;
}

fn ConsoleShellKind console_shell_kind(String shell)
{
	String base = console_shell_strip_exe(console_shell_basename(shell));
	if (console_equals_ci(base, "powershell") || console_equals_ci(base, "pwsh"))
	{
		return ConsoleShellKind.POWERSHELL;
	}
	if (console_equals_ci(base, "cmd")) return ConsoleShellKind.CMD;
	return ConsoleShellKind.POSIX;
}

fn bool console_shell_supported_name(String shell)
{
	String base = console_shell_strip_exe(console_shell_basename(shell));
	String[] names = {
		"sh",
		"bash",
		"zsh",
		"fish",
		"dash",
		"ksh",
		"mksh",
		"ash",
		"csh",
		"tcsh",
		"yash",
		"nu",
		"elvish"
	};
	foreach (name : names)
	{
		if (console_equals_ci(base, name)) return true;
	}
	return false;
}

fn bool console_executable_file(String path_text)
{
	if (path_text.len == 0 || path::is_dir((Path)path_text)) return false;
	$if env::WIN32:
		return path::is_file((Path)path_text) || path::exists((Path)path_text);
	$else
		@pool()
		{
			return console_access(path_text.zstr_tcopy(), 1) == 0;
		};
	$endif
}

fn String? console_find_shell_in_dir(Allocator allocator, String dir, String name)
{
	String separator = "/";
	$if env::WIN32:
		separator = "\\";
	$endif
	@pool()
	{
		DString candidate;
		candidate.init(tmem, dir.len + name.len + 8);
		if (dir.len > 0)
		{
			candidate.append_string(dir);
			if (!console_path_separator(dir[dir.len - 1])) candidate.append_string(separator);
		}
		candidate.append_string(name);
		String first = candidate.str_view();
		if (console_executable_file(first))
		{
			String result = first.copy(allocator);
			candidate.free();
			return result;
		}
		$if env::WIN32:
			String[] extensions = { ".exe", ".cmd", ".bat", ".com" };
			foreach (ext : extensions)
			{
				candidate.append_string(ext);
				String with_ext = candidate.str_view();
				if (console_executable_file(with_ext))
				{
					String result = with_ext.copy(allocator);
					candidate.free();
					return result;
				}
				candidate.delete(candidate.len() - ext.len, ext.len);
			}
		$endif
		candidate.free();
	};
	return CONSOLE_CWD_FAILED~;
}

fn String? console_find_shell(Allocator allocator, String configured)
{
	String wanted = console_trim(configured);
	if (wanted.len == 0) return CONSOLE_CWD_FAILED~;
	if (console_path_is_absolute(wanted) || wanted.contains("/") || wanted.contains("\\"))
	{
		if (console_executable_file(wanted)) return wanted.copy(allocator);
		return CONSOLE_CWD_FAILED~;
	}
	char path_sep = ':';
	$if env::WIN32:
		path_sep = ';';
	$endif
	String? path_var = env::get_var(tmem, "PATH");
	if (try path_text = path_var)
	{
		usz start = 0;
		while (start <= path_text.len)
		{
			usz end = start;
			while (end < path_text.len && path_text[end] != path_sep) end++;
			String dir = path_text[start:end - start];
			if (dir.len == 0) dir = ".";
			String? found = console_find_shell_in_dir(allocator, dir, wanted);
			if (try value = found) return value;
			if (end >= path_text.len) break;
			start = end + 1;
		}
	}
	$if !env::WIN32:
		String[] fallback_dirs = { "/usr/local/bin", "/usr/bin", "/bin" };
		foreach (dir : fallback_dirs)
		{
			String? found = console_find_shell_in_dir(allocator, dir, wanted);
			if (try value = found) return value;
		}
	$endif
	return CONSOLE_CWD_FAILED~;
}

fn String? console_detect_shell(Allocator allocator)
{
	$if env::WIN32:
		String[] candidates = { "powershell", "pwsh", "cmd" };
		foreach (name : candidates)
		{
			String? found_in_path = console_find_shell(allocator, name);
			if (try path_value = found_in_path) return path_value;
		}
		return "cmd.exe".copy(allocator);
	$else
		String? shell_var = env::get_var(tmem, "SHELL");
		if (try shell_env = shell_var)
		{
			String trimmed = console_trim(shell_env);
			if (trimmed.len > 0 && console_shell_supported_name(trimmed))
			{
				String? resolved = console_find_shell(allocator, trimmed);
				if (try value = resolved) return value;
			}
		}
		String[] candidates = { "zsh", "bash", "fish", "sh" };
		foreach (name : candidates)
		{
			String? resolved = console_find_shell(allocator, name);
			if (try value = resolved) return value;
		}
		return "/bin/sh".copy(allocator);
	$endif
}

fn String console_resolve_shell(Allocator allocator, String configured)
{
	String? chosen = console_find_shell(allocator, configured);
	if (try value = chosen) return value;
	String? detected = console_detect_shell(allocator);
	if (try value = detected) return value;
	$if env::WIN32:
		return "cmd.exe".copy(allocator);
	$else
		return "/bin/sh".copy(allocator);
	$endif
}

fn String console_quote_windows_arg(Allocator allocator, String text)
{
	DString out;
	out.init(allocator, text.len + 8);
	out.append_char('"');
	int backslashes = 0;
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		if (c == '\\')
		{
			backslashes++;
			continue;
		}
		if (c == '"')
		{
			for (int j = 0; j < backslashes * 2 + 1; j++) out.append_char('\\');
		}
		else
		{
			for (int j = 0; j < backslashes; j++) out.append_char('\\');
		}
		out.append_char(c);
		backslashes = 0;
	}
	for (int j = 0; j < backslashes * 2; j++) out.append_char('\\');
	out.append_char('"');
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String console_windows_shell_command(Allocator allocator, String shell_path)
{
	String quoted         = console_quote_windows_arg(allocator, shell_path);
	ConsoleShellKind kind = console_shell_kind(shell_path);
	String suffix         = kind == ConsoleShellKind.CMD ? " /Q"
		: kind == ConsoleShellKind.POWERSHELL ? " -NoLogo"
		: " -i";
	String result         = string::format(allocator, "%s%s", quoted, suffix);
	quoted.free(allocator);
	return result;
}

fn String console_quote_powershell(Allocator allocator, String text)
{
	DString out;
	out.init(allocator, text.len + 4);
	out.append_char('\'');
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		if (c == '\'') out.append_char('\'');
		out.append_char(c);
	}
	out.append_char('\'');
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn bool console_cmd_value_safe(String text)
{
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		if ((int)c < 0x20 || (int)c == 0x7F) return false;
		if (c == '"' || c == '%' || c == '!' || c == '^' || c == '&' || c == '|' || c == '<' || c == '>')
		{
			return false;
		}
	}
	return true;
}

fn bool console_cmd_env_key_safe(String key)
{
	if (key.len == 0) return false;
	for (usz i = 0; i < key.len; i++)
	{
		char c     = key[i];
		bool alpha = (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || c == '_';
		bool digit = c >= '0' && c <= '9';
		if (!alpha && !(digit && i > 0)) return false;
	}
	return true;
}

fn String console_cmd_profile_command(Allocator allocator, String cwd, ConsoleEnvVar[] env, String command)
{
	if (!console_cmd_value_safe(cwd)) return "";
	for (usz i = 0; i < env.len; i++)
	{
		if (!console_cmd_env_key_safe(env[i].key) || !console_cmd_value_safe(env[i].value)) return "";
	}
	DString out;
	out.init(allocator, command.len + cwd.len + env.len * 32 + 32);
	out.append_string("cd /D \"");
	out.append_string(cwd);
	out.append_string("\"");
	for (usz i = 0; i < env.len; i++)
	{
		out.append_string(" && set \"");
		out.append_string(env[i].key);
		out.append_string("=");
		out.append_string(env[i].value);
		out.append_string("\"");
	}
	out.append_string(" && ");
	out.append_string(command);
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String console_cd_command_for_kind(Allocator allocator, ConsoleShellKind kind, String cwd)
{
	switch (kind)
	{
		case ConsoleShellKind.POWERSHELL:
			{
				String quoted = console_quote_powershell(allocator, cwd);
				String result = string::format(allocator, "Set-Location -LiteralPath %s\r", quoted);
				quoted.free(allocator);
				return result;
			}
		case ConsoleShellKind.CMD:
			{
				if (!console_cmd_value_safe(cwd)) return "";
				return string::format(allocator, "cd /D \"%s\"\r", cwd);
			}
		case ConsoleShellKind.POSIX:
			{
				String quoted = shell_quote_posix(allocator, cwd);
				String result = string::format(allocator, "cd %s\r", quoted);
				quoted.free(allocator);
				return result;
			}
	}
}

fn String console_cd_command(Allocator allocator, String shell, String cwd)
{
	return console_cd_command_for_kind(allocator, console_shell_kind(shell), cwd);
}

fn String console_profile_command_for_shell(
	Allocator allocator,
	String shell,
	String cwd,
	ConsoleEnvVar[] env,
	String command
)
{
	ConsoleShellKind kind = console_shell_kind(shell);
	if (kind == ConsoleShellKind.POWERSHELL)
	{
		DString out;
		out.init(allocator, command.len + cwd.len + env.len * 32 + 64);
		String quoted_cwd = console_quote_powershell(allocator, cwd);
		out.append_string("Set-Location -LiteralPath ");
		out.append_string(quoted_cwd);
		quoted_cwd.free(allocator);
		for (usz i = 0; i < env.len; i++)
		{
			if (!console_cmd_env_key_safe(env[i].key))
			{
				out.free();
				return "";
			}
			String quoted_value = console_quote_powershell(allocator, env[i].value);
			out.append_string("; $env:");
			out.append_string(env[i].key);
			out.append_string(" = ");
			out.append_string(quoted_value);
			quoted_value.free(allocator);
		}
		out.append_string("; ");
		out.append_string(command);
		String result = out.str_view().copy(allocator);
		out.free();
		return result;
	}
	if (kind == ConsoleShellKind.CMD)
	{
		return console_cmd_profile_command(allocator, cwd, env, command);
	}
	DString out;
	out.init(allocator, command.len + cwd.len + env.len * 24 + 32);
	String quoted_cwd = shell_quote_posix(allocator, cwd);
	out.append_string("cd ");
	out.append_string(quoted_cwd);
	quoted_cwd.free(allocator);
	for (usz i = 0; i < env.len; i++)
	{
		if (!console_cmd_env_key_safe(env[i].key))
		{
			out.free();
			return "";
		}
		String quoted_value = shell_quote_posix(allocator, env[i].value);
		out.append_string(" && export ");
		out.append_string(env[i].key);
		out.append_string("=");
		out.append_string(quoted_value);
		quoted_value.free(allocator);
	}
	out.append_string(" && ");
	out.append_string(command);
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String console_profile_workdir(Allocator allocator, String root, String session_cwd, String profile_cwd)
{
	String trimmed = console_trim(profile_cwd);
	if (trimmed.len == 0 || trimmed.compare_to(".") == 0)
	{
		String base = session_cwd.len > 0 ? session_cwd : root;
		return console_normalize_path(allocator, base);
	}
	if (console_path_is_absolute(trimmed)) return console_normalize_path(allocator, trimmed);
	return console_path_join(allocator, root.len > 0 ? root : session_cwd, trimmed);
}

fn int console_hex_digit(char c)
{
	if (c >= '0' && c <= '9') return (int)(c - '0');
	if (c >= 'a' && c <= 'f') return (int)(c - 'a') + 10;
	if (c >= 'A' && c <= 'F') return (int)(c - 'A') + 10;
	return -1;
}

fn String console_percent_decode(Allocator allocator, String text)
{
	if (!text.contains("%")) return text.copy(allocator);
	DString out;
	out.init(allocator, text.len + 1);
	for (usz i = 0; i < text.len; i++)
	{
		if (text[i] == '%' && i + 2 < text.len)
		{
			int hi = console_hex_digit(text[i + 1]);
			int lo = console_hex_digit(text[i + 2]);
			if (hi >= 0 && lo >= 0)
			{
				out.append_char((char)((hi << 4) | lo));
				i += 2;
				continue;
			}
		}
		out.append_char(text[i]);
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String console_parse_osc7_cwd(Allocator allocator, String payload)
{
	String trimmed = console_trim(payload);
	if (trimmed.len == 0) return "";
	String path_text = "";
	if (console_starts_with_ci(trimmed, "file://"))
	{
		String rest = trimmed[7..];
		if (rest.len == 0) return "";
		if (console_path_separator(rest[0]))
		{
			path_text = rest;
		}
		else
		{
			usz slash = 0;
			while (slash < rest.len && !console_path_separator(rest[slash])) slash++;
			if (slash >= rest.len) return "";
			path_text = rest[slash..];
		}
	}
	else if (console_path_is_absolute(trimmed))
	{
		path_text = trimmed;
	}
	else
	{
		return "";
	}
	String decoded = console_percent_decode(allocator, path_text);
	if (decoded.len >= 3 && decoded[0] == '/' && decoded[2] == ':')
	{
		String stripped = decoded[1..].copy(allocator);
		decoded.free(allocator);
		decoded = stripped;
	}
	return decoded;
}

fn String console_parse_osc633_payload(Allocator allocator, String payload, String key)
{
	String trimmed = console_trim(payload);
	if (!console_starts_with_ci(trimmed, "P;")) return "";
	String rest = trimmed[2..];
	usz start   = 0;
	while (start <= rest.len)
	{
		usz end = start;
		while (end < rest.len && rest[end] != ';') end++;
		String item = rest[start:end - start];
		usz eq      = 0;
		while (eq < item.len && item[eq] != '=') eq++;
		if (eq < item.len)
		{
			String item_key = item[0:eq];
			if (console_equals_ci(console_trim(item_key), key))
			{
				return item[eq + 1..].copy(allocator);
			}
		}
		if (end >= rest.len) break;
		start = end + 1;
	}
	return "";
}