module yun::ai;

import libc;
import std::atomic::types;
import std::collections::list;
import std::core::dstring;
import std::io::file;
import std::io::path;
import std::os::posix;
import std::os::win32;
import std::time::clock;

extern fn CInt ai_posix_open(ZString pathname, CInt flags, uint mode) @cname("open") @feat(!WIN32);

Atomic{ulong} ai_http_temp_counter;

fn ulong ai_http_temp_next_id()
{
	ulong previous = ai_http_temp_counter.add(1);
	return previous + 1;
}

fn long ai_http_process_id()
{
	$if env::WIN32:
		return (long)win32::getCurrentProcessId();
	$else
		return (long)posix::getpid();
	$endif
}

fn String ai_curl_quote_value(Allocator allocator, String value, bool* out_ok)
{
	*out_ok = false;
	for (usz i = 0; i < value.len; i++)
	{
		int c = ((int)value[i]) & 0xFF;
		if (c < 0x20 || c == 0x7F) return "";
	}
	DString out;
	out.init(allocator);
	out.append_char('"');
	for (usz i = 0; i < value.len; i++)
	{
		char c = value[i];
		if (c == '\\' || c == '"') out.append_char('\\');
		out.append_char(c);
	}
	out.append_char('"');
	String result = out.str_view().copy(allocator);
	out.free();
	*out_ok = true;
	return result;
}

fn bool ai_curl_append_quoted_option(DString* out, Allocator allocator, String key, String value)
{
	bool ok       = false;
	String quoted = ai_curl_quote_value(allocator, value, &ok);
	if (!ok) return false;
	out.append_string(key);
	out.append_string(" = ");
	out.append_string(quoted);
	out.append_char('\n');
	quoted.free(allocator);
	return true;
}

fn void ai_curl_append_seconds(DString* out, String key, long ms)
{
	long seconds = ms / 1000;
	long millis  = ms % 1000;
	if (millis > 0)
	{
		out.append_string(string::format(tmem, "%s = %d.%03d\n", key, seconds, millis));
	}
	else
	{
		out.append_string(string::format(tmem, "%s = %d\n", key, seconds));
	}
}

fn bool ai_curl_build_config(Allocator allocator, AiHttpRequest* request, String body_path, String* out_config)
{
	*out_config = "";
	if (!ai_http_validate_request(request)) return false;
	DString out;
	out.init(allocator);
	bool ok = true;
	if (ok) ok = ai_curl_append_quoted_option(&out, allocator, "url", request.url);
	if (ok) ok = ai_curl_append_quoted_option(&out, allocator, "request", request.method);
	for (sz i = 0; ok && i < request.headers.len(); i++)
	{
		String header_line = string::format(tmem, "%s: %s", request.headers[i].name, request.headers[i].value);
		ok = ai_curl_append_quoted_option(&out, allocator, "header", header_line);
	}
	if (ok && request.timeout_ms > 0)
	{
		ai_curl_append_seconds(&out, "max-time", request.timeout_ms);
		long connect_ms = request.timeout_ms < AI_HTTP_DEFAULT_CONNECT_TIMEOUT_MS
			? request.timeout_ms
			: AI_HTTP_DEFAULT_CONNECT_TIMEOUT_MS;
		ai_curl_append_seconds(&out, "connect-timeout", connect_ms);
	}
	if (ok && body_path.len > 0)
	{
		String data_value = string::format(tmem, "@%s", body_path);
		ok = ai_curl_append_quoted_option(&out, allocator, "data-binary", data_value);
	}
	if (!ok)
	{
		out.free();
		return false;
	}
	*out_config = out.str_view().copy(allocator);
	out.free();
	return true;
}

fn void ai_curl_build_argv(String curl_path, String config_path, List{String}* out_argv)
{
	out_argv.push(curl_path);
	out_argv.push("--disable");
	out_argv.push("--globoff");
	out_argv.push("--proto");
	out_argv.push("=http,https");
	out_argv.push("--silent");
	out_argv.push("--show-error");
	out_argv.push("--no-buffer");
	out_argv.push("--include");
	out_argv.push("--suppress-connect-headers");
	out_argv.push("--config");
	out_argv.push(config_path);
}

fn String ai_http_temp_path(Allocator allocator, String tag, ulong counter)
{
	String result = "";
	@pool()
	{
		Path? dir_opt = path::temp_directory(tmem);
		if (catch err = dir_opt) return "";
		Path dir = dir_opt;
		String name = string::format(
			tmem,
			"yun-ai-%s-%d-%d-%d.tmp",
			tag,
			ai_http_process_id(),
			(long)(clock::now() / 1),
			(long)counter
		);
		Path? full_opt = dir.append(tmem, name);
		if (catch err = full_opt) return "";
		result = ((String)full_opt).copy(allocator);
	};
	return result;
}

fn bool ai_http_temp_write_posix(String path, String content, bool* out_exists) @feat(!WIN32)
{
	*out_exists = false;
	@pool()
	{
		CInt flags = libc::O_WRONLY | libc::O_CREAT | libc::O_EXCL;
		CInt fd    = ai_posix_open(path.zstr_tcopy(), flags, 0o600);
		if (fd < 0)
		{
			*out_exists = false;
			return false;
		}
		if (posix::fchmod(fd, 0o600) != 0)
		{
			(void)libc::close(fd);
			(void)file::delete(path);
			return false;
		}
		usz offset  = 0;
		bool failed = false;
		while (offset < content.len)
		{
			String part = content[offset:content.len - offset];
			sz written  = libc::write(fd, part.ptr, part.len);
			if (written <= 0)
			{
				failed = true;
				break;
			}
			offset += (usz)written;
		}
		(void)libc::close(fd);
		if (failed)
		{
			(void)file::delete(path);
			return false;
		}
		return true;
	};
}

fn bool ai_http_temp_write_windows(String path, String content) @feat(WIN32)
{
	if (catch err = file::save(path, content)) return false;
	if (catch err = file::chmod(path, FilePermission.USER_READ | FilePermission.USER_WRITE))
	{
		(void)file::delete(path);
		return false;
	}
	return true;
}

fn bool ai_http_temp_write(Allocator allocator, String tag, String content, String* out_path, String* out_error)
{
	*out_path = "";
	*out_error = "";
	for (int attempt = 0; attempt < 16; attempt++)
	{
		String path = ai_http_temp_path(allocator, tag, ai_http_temp_next_id());
		if (path.len == 0)
		{
			*out_error = "failed to resolve temporary directory for AI request";
			return false;
		}
		bool ok = false;
		$if env::WIN32:
			ok = ai_http_temp_write_windows(path, content);
		$else
			bool exists = false;
			ok = ai_http_temp_write_posix(path, content, &exists);
			if (exists)
			{
				path.free(allocator);
				continue;
			}
		$endif
		if (!ok)
		{
			path.free(allocator);
			*out_error = "failed to write temporary AI request file";
			return false;
		}
		*out_path = path;
		return true;
	}
	*out_error = "failed to allocate a unique temporary AI request file";
	return false;
}

fn void ai_http_temp_remove(String* path, Allocator allocator)
{
	if (path.len == 0) return;
	(void)file::delete(*path);
	path.free(allocator);
	*path = "";
}