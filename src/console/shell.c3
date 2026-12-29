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

fn String console_shell_basename(String shell)
{
	String trimmed = console_path_trim_trailing(shell.trim(" \t\r\n"));
	usz start      = 0;
	for (usz i = 0; i < trimmed.len; i++)
	{
		if (console_path_separator(trimmed[i])) start = i + 1;
	}
	return trimmed[start:trimmed.len - start];
}

fn String console_shell_strip_exe(String name)
{
	if (name.len > 4 && name[name.len - 4..].compare_to_ignore_case(".exe") == 0)
	{
		return name[0:name.len - 4];
	}
	return name;
}

fn ConsoleShellKind console_shell_kind(String shell)
{
	String base = console_shell_strip_exe(console_shell_basename(shell));
	if (base.compare_to_ignore_case("powershell") == 0 || base.compare_to_ignore_case("pwsh") == 0)
	{
		return ConsoleShellKind.POWERSHELL;
	}
	if (base.compare_to_ignore_case("cmd") == 0) return ConsoleShellKind.CMD;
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
		if (base.compare_to_ignore_case(name) == 0) return true;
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
	String wanted = configured.trim(" \t\r\n");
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
			String trimmed = shell_env.trim(" \t\r\n");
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