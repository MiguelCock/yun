module yun::console;

import std::core::ascii;
import std::core::dstring;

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
	String suffix         = kind == ConsoleShellKind.CMD ? " /Q /K \"chcp 65001 >nul\""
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
		char c   = text[i];
		int code = (int)(c & 0xFF);
		if (code < 0x20 || code == 0x7F) return false;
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
		char c = key[i];
		if (ascii::is_alpha(c) || c == '_') continue;
		if (i > 0 && ascii::is_digit(c)) continue;
		return false;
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
	String trimmed = profile_cwd.trim(" \t\r\n");
	if (trimmed.len == 0 || trimmed.compare_to(".") == 0)
	{
		String base = session_cwd.len > 0 ? session_cwd : root;
		return console_normalize_path(allocator, base);
	}
	if (console_path_is_absolute(trimmed)) return console_normalize_path(allocator, trimmed);
	return console_path_join(allocator, root.len > 0 ? root : session_cwd, trimmed);
}