module yun::ai @test;

import std::collections::list;
import std::io::file;
import std::io::path;
import std::os::env;
import yun::ai::http_helpers;
import yun::test_support;

fn void test_ai_curl_config_escaping_and_temp_files()
{
	@pool()
	{
		AiHttpRequest request;
		request.init(tmem);
		request.set_method(tmem, "POST");
		request.set_url(tmem, "https://example.test/v1/messages?x=1");
		request.add_header(tmem, "Content-Type", "application/json");
		request.add_header(tmem, "X-Quote", "value \"quoted\" \\ slash");
		request.add_header(tmem, "Authorization", "Bearer sk-config-secret-566");
		request.set_body(tmem, "{\"body\":true}");
		request.timeout_ms = 2500;
		String body_path = "/tmp/yun body \"q\" \\ path";
		String config    = "";
		assert(ai_curl_build_config(tmem, &request, body_path, &config));
		assert(config.contains("url = \"https://example.test/v1/messages?x=1\"\n"));
		assert(config.contains("request = \"POST\"\n"));
		assert(config.contains("header = \"Content-Type: application/json\"\n"));
		assert(config.contains("header = \"X-Quote: value \\\"quoted\\\" \\\\ slash\"\n"));
		assert(config.contains("header = \"Authorization: Bearer sk-config-secret-566\"\n"));
		assert(config.contains("max-time = 2.500\n"));
		assert(config.contains("connect-timeout = 2.500\n"));
		assert(config.contains("data-binary = \"@/tmp/yun body \\\"q\\\" \\\\ path\"\n"));
		assert(!config.contains("header = \"X-Quote: value \"quoted\""));
		request.destroy(tmem);

		AiHttpRequest bad;
		bad.init(tmem);
		bad.set_method(tmem, "POST");
		bad.set_url(tmem, "https://example.test/");
		bad.add_header(tmem, "X-Bad", "line1\r\nline2");
		String bad_config = "";
		assert(!ai_curl_build_config(tmem, &bad, "", &bad_config));
		assert(bad_config.len == 0);
		bad.destroy(tmem);

		bool ok       = true;
		String quoted = ai_curl_quote_value(tmem, "line\nbreak", &ok);
		assert(!ok);
		assert(quoted.len == 0);
		quoted = ai_curl_quote_value(tmem, "a\"b\\c", &ok);
		assert(ok);
		assert(quoted.compare_to("\"a\\\"b\\\\c\"") == 0);
		quoted = ai_curl_quote_value(tmem, "tab\tok", &ok);
		assert(!ok);

		List{String} argv;
		argv.init(tmem);
		ai_curl_build_argv("/usr/bin/curl", "/tmp/config path", &argv);
		assert(argv.len() == 12);
		assert(argv.get(0).compare_to("/usr/bin/curl") == 0);
		assert(argv.get(1).compare_to("--disable") == 0);
		assert(argv.get(4).compare_to("=http,https") == 0);
		assert(argv.get(10).compare_to("--config") == 0);
		assert(argv.get(11).compare_to("/tmp/config path") == 0);
		for (sz i = 0; i < argv.len(); i++)
		{
			assert(!argv.get(i).contains("sk-config-secret-566"));
			assert(!argv.get(i).contains("example.test"));
			assert(!argv.get(i).contains("Authorization"));
			assert(!argv.get(i).contains("body"));
		}
		argv.free();

		String path  = "";
		String error = "";
		assert(ai_http_temp_write(tmem, "test", "secret body", &path, &error));
		assert(path.len > 0);
		assert(error.len == 0);
		assert(path::is_file((Path)path));
		$if !env::WIN32:
			assert(http_helpers::file_mode(path) == 0o600);
		$endif
		char[] loaded = test_support::read_file(tmem, (Path)path);
		assert(((String)loaded).compare_to("secret body") == 0);
		String old_path    = path.copy(tmem);
		String second_path = "";
		assert(ai_http_temp_write(tmem, "test", "other", &second_path, &error));
		assert(second_path.len > 0);
		assert(second_path.compare_to(old_path) != 0);
		$if !env::WIN32:
			assert(http_helpers::file_mode(second_path) == 0o600);
		$endif
		String old_second = second_path.copy(tmem);
		assert(ai_http_temp_remove(&second_path, tmem));
		assert(second_path.len == 0);
		assert(!path::is_file((Path)old_second));
		assert(ai_http_temp_remove(&path, tmem));
		assert(path.len == 0);
		assert(!path::is_file((Path)old_path));
		assert(ai_http_temp_remove(&path, tmem));

		String empty_path = "";
		assert(ai_http_temp_write(tmem, "empty", "", &empty_path, &error));
		assert(path::is_file((Path)empty_path));
		$if !env::WIN32:
			assert(http_helpers::file_mode(empty_path) == 0o600);
		$endif
		String old_empty = empty_path.copy(tmem);
		assert(ai_http_temp_remove(&empty_path, tmem));
		assert(!path::is_file((Path)old_empty));

		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-curl-missing");
		defer test_support::temp_dir_cleanup(&tmp);
		AiHttpRequest valid;
		valid.init(tmem);
		valid.set_method(tmem, "POST");
		valid.set_url(tmem, "http://127.0.0.1:1/v1/chat/completions");
		valid.add_header(tmem, "Authorization", "Bearer sk-missing-secret");
		valid.set_body(tmem, "{}");
		AiCurlTransport missing;
		missing.init(tmem);
		missing.set_executable((String)tmp.child(tmem, "no-such-curl"));
		assert(!missing.start_request(&valid));
		assert(missing.error_kind == AiErrorKind.CONFIG);
		assert(missing.last_error.contains("curl"));
		assert(missing.last_error.contains("not found"));
		assert(!missing.last_error.contains("sk-missing-secret"));
		assert(missing.temp_config_path.len == 0);
		assert(missing.temp_body_path.len == 0);
		char[8] scratch;
		sz scratch_len = 0;
		assert(missing.read(&scratch[0], 8, &scratch_len) != AiHttpIoStatus.DATA);
		missing.destroy();
		valid.destroy(tmem);
	};
}

fn void test_ai_http_temp_collision_and_remove_failure()
{
	@pool()
	{
		ulong fixed_salt = 0x123456789abcdef0;
		ulong seed       = ai_http_temp_next_id();
		String collision = ai_http_temp_path_salted(tmem, "collide", fixed_salt, seed);
		assert(collision.len > 0);
		if (catch err = file::save(collision, "occupied"))
		{
			assert(false);
		}
		String out_path = "";
		String error    = "";
		assert(ai_http_temp_write_with_salt(tmem, "collide", "fresh", fixed_salt, seed, &out_path, &error));
		String default_path = ai_http_temp_path(tmem, "default", 1);
		assert(default_path.len > 0);
		assert(default_path.contains("yun-ai-default-"));
		assert(ai_http_temp_remove(&default_path, tmem));
		assert(default_path.len == 0);
		assert(out_path.len > 0);
		assert(out_path.compare_to(collision) != 0);
		assert(error.len == 0);
		assert(path::is_file((Path)collision));
		assert(path::is_file((Path)out_path));
		$if !env::WIN32:
			assert(http_helpers::file_mode(out_path) == 0o600);
		$endif
		char[] collision_data = test_support::read_file(tmem, (Path)collision);
		assert(((String)collision_data).compare_to("occupied") == 0);
		char[] out_data = test_support::read_file(tmem, (Path)out_path);
		assert(((String)out_data).compare_to("fresh") == 0);
		String old_out = out_path.copy(tmem);
		assert(ai_http_temp_remove(&out_path, tmem));
		assert(out_path.len == 0);
		assert(!path::is_file((Path)old_out));
		assert(ai_http_temp_remove(&collision, tmem));
		assert(collision.len == 0);

		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-temp-remove");
		defer test_support::temp_dir_cleanup(&tmp);
		Path blocked_dir = tmp.make_dir(tmem, "blocked");
		Path child       = tmp.write_text(tmem, "blocked/child.txt", "x");
		assert(path::is_file(child));
		String blocked = ((String)blocked_dir).copy(tmem);
		assert(!ai_http_temp_remove(&blocked, tmem));
		assert(blocked.len > 0);
		assert(path::is_dir((Path)blocked));
		(void)path::rmtree(blocked_dir);
		assert(ai_http_temp_remove(&blocked, tmem));
		assert(blocked.len == 0);

		Path blocked_curl_dir = tmp.make_dir(tmem, "blocked-curl");
		Path curl_child       = tmp.write_text(tmem, "blocked-curl/child.txt", "x");
		assert(path::is_file(curl_child));
		AiCurlTransport curl;
		curl.init(tmem);
		defer curl.destroy();
		curl.temp_config_path = ((String)blocked_curl_dir).copy(tmem);
		ulong failures_before = curl.temp_cleanup_failures;
		curl.stop();
		assert(curl.temp_cleanup_failures > failures_before);
		assert(curl.temp_config_path.len > 0);
		assert(path::is_dir((Path)curl.temp_config_path));
		(void)path::rmtree(blocked_curl_dir);
		curl.stop();
		assert(curl.temp_config_path.len == 0);
		assert(!path::exists(blocked_curl_dir));
	};
}

fn void test_ai_http_stderr_tail_bounded_small_limit()
{
	@pool()
	{
		AiCurlTransport curl;
		curl.init(tmem);
		defer curl.destroy();
		AiLimits limits = ai_default_limits();
		limits.max_message_bytes = 16;
		curl.set_limits(limits);
		ai_curl_append_stderr_line(&curl, "sk-secret-0123456789abcdef");
		assert(curl.stderr_capture.len() <= 16);
		assert(curl.stderr_capture.len() > 0);
		assert(curl.stderr_capture.str_view().contains("[REDACTED]"));
		assert(!curl.stderr_capture.str_view().contains("sk-secret"));
		for (int i = 0; i < 8; i++)
		{
			ai_curl_append_stderr_line(&curl, "0123456789abcdef");
			assert(curl.stderr_capture.len() <= 16);
		}
		curl.stderr_capture.clear();
		ai_curl_append_stderr_line(&curl, "éééééééééé");
		assert(curl.stderr_capture.len() <= 16);
		assert(curl.stderr_capture.len() > 0);
		assert(acp_valid_utf8(curl.stderr_capture.str_view().ptr[0:curl.stderr_capture.len()]));
	};
}