module yun::ai @test;

import std::core::dstring;
import std::io::file;
import std::io::path;
import std::os::env;
import std::thread;
import yun::ai::http_helpers;
import yun::test_support;

fn void test_ai_curl_transport_process_helper_posix()
{
	$if env::WIN32:
		test_support::skip("curl transport helper process test uses POSIX sh scripts");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-curl-proc");
		defer test_support::temp_dir_cleanup(&tmp);
		Path log_path = tmp.child(tmem, "argv.log");
		DString script;
		script.init(tmem);
		script.append_string("#!/bin/sh\n");
		script.append_string("printf '%s ' \"$@\" > '");
		script.append_string((String)log_path);
		script.append_string("'\nprintf '\\n' >> '");
		script.append_string((String)log_path);
		script.append_string("'\n");
		script.append_string("printf 'HTTP/1.1 200 OK\\r\\nContent-Type: text/event-stream\\r\\n\\r\\n'\n");
		script.append_string("printf 'data: {\"choices\":[{\"delta\":{\"content\":\"from-fake\"}}]}\\n\\n'\n");
		script.append_string("printf 'data: [DONE]\\n\\n'\n");
		script.append_string("printf 'stderr plain-curl-secret-566 sk-stderr-secret-566\\n' >&2\n");
		script.append_string("exit 0\n");
		Path script_path = tmp.write_text(tmem, "fast_curl.sh", script.str_view());
		script.free();
		assert(test_support::chmod_path((String)script_path, 0o755) == 0);

		AiHttpRequest request;
		request.init(tmem);
		request.set_method(tmem, "POST");
		request.set_url(tmem, "https://example.test/v1/chat/completions");
		request.add_header(tmem, "Content-Type", "application/json");
		request.add_header(tmem, "Authorization", "Bearer plain-curl-secret-566");
		request.set_body(tmem, "{\"hello\":\"world\"}");
		request.timeout_ms = 5000;

		AiCurlTransport curl;
		curl.init(tmem);
		defer curl.destroy();
		curl.set_executable((String)script_path);
		assert(curl.start_request(&request));
		assert(curl.is_alive());
		assert(curl.temp_config_path.len > 0);
		assert(curl.temp_body_path.len > 0);
		String saved_config = curl.temp_config_path.copy(tmem);
		String saved_body   = curl.temp_body_path.copy(tmem);
		assert(path::is_file((Path)saved_config));
		assert(path::is_file((Path)saved_body));
		assert(http_helpers::file_mode(saved_config) == 0o600);
		assert(http_helpers::file_mode(saved_body) == 0o600);
		char[] config_data = test_support::read_file(tmem, (Path)saved_config);
		String cfg         = (String)config_data;
		assert(cfg.contains("url = \"https://example.test/v1/chat/completions\""));
		assert(cfg.contains("header = \"Authorization: Bearer plain-curl-secret-566\""));
		assert(cfg.contains("data-binary = \"@"));
		char[] body_data = test_support::read_file(tmem, (Path)saved_body);
		assert(((String)body_data).compare_to("{\"hello\":\"world\"}") == 0);
		DString output;
		output.init(tmem);
		char[64] buffer;
		bool done = false;
		for (int attempt = 0; attempt < 2000 && !done; attempt++)
		{
			sz got                = 0;
			AiHttpIoStatus status = curl.read(&buffer[0], buffer.len, &got);
			if (status == AiHttpIoStatus.DATA)
			{
				output.append_bytes(buffer[0:(usz)got]);
			}
			else if (status == AiHttpIoStatus.WOULD_BLOCK)
			{
				thread::sleep_ms(1);
			}
			else
			{
				assert(status == AiHttpIoStatus.EOF);
				done = true;
			}
		}
		assert(done);
		assert(output.str_view().contains("HTTP/1.1 200 OK"));
		assert(output.str_view().contains("from-fake"));
		assert(!output.str_view().contains("plain-curl-secret-566"));
		assert(curl.has_exit_code);
		assert(curl.exit_code == 0);
		assert(!path::is_file((Path)saved_config));
		assert(!path::is_file((Path)saved_body));
		assert(curl.stderr_capture.str_view().contains("[REDACTED]"));
		assert(!curl.stderr_capture.str_view().contains("plain-curl-secret-566"));
		assert(!curl.stderr_capture.str_view().contains("sk-stderr-secret-566"));
		assert(path::is_file(log_path));
		char[] log_data = test_support::read_file(tmem, log_path);
		String argv_log = (String)log_data;
		assert(argv_log.contains("--disable"));
		assert(argv_log.contains("--config"));
		assert(argv_log.contains(saved_config));
		assert(!argv_log.contains("plain-curl-secret-566"));
		assert(!argv_log.contains("example.test"));
		assert(!argv_log.contains("Authorization"));
		assert(!argv_log.contains("hello"));
		output.free();

		Path error_script_path = tmp.write_text(
			tmem,
			"error_curl.sh",
			"#!/bin/sh\nprintf 'HTTP/1.1 500 Error\\r\\n\\r\\n'\nprintf 'fatal stderr plain-curl-secret-566 sk-err-secret-566\\n' >&2\nexit 7\n"
		);
		assert(test_support::chmod_path((String)error_script_path, 0o755) == 0);
		curl.set_executable((String)error_script_path);
		assert(curl.start_request(&request));
		String error_temp_config    = curl.temp_config_path.copy(tmem);
		String error_temp_body      = curl.temp_body_path.copy(tmem);
		char[32] err_buffer;
		AiHttpIoStatus error_status = AiHttpIoStatus.WOULD_BLOCK;
		for (int attempt = 0; attempt < 2000; attempt++)
		{
			sz got = 0;
			error_status = curl.read(&err_buffer[0], err_buffer.len, &got);
			if (error_status == AiHttpIoStatus.WOULD_BLOCK)
			{
				thread::sleep_ms(1);
				continue;
			}
			if (error_status == AiHttpIoStatus.DATA) continue;
			break;
		}
		assert(error_status == AiHttpIoStatus.ERROR);
		assert(curl.error_kind == AiErrorKind.TRANSPORT);
		assert(curl.has_exit_code && curl.exit_code == 7);
		assert(curl.last_error.contains("curl exit 7"));
		assert(!curl.last_error.contains("plain-curl-secret-566"));
		assert(!curl.last_error.contains("sk-err-secret-566"));
		assert(curl.last_error.contains("[REDACTED]"));
		assert(!path::is_file((Path)error_temp_config));
		assert(!path::is_file((Path)error_temp_body));

		Path pid_path         = tmp.child(tmem, "long.pid");
		Path long_script_path = tmp.write_text(tmem, "long_curl.sh", "");
		DString long_script;
		long_script.init(tmem);
		long_script.append_string("#!/bin/sh\necho $$ > '");
		long_script.append_string((String)pid_path);
		long_script.append_string("'\nprintf 'partial\\n'\nexec sleep 5\n");
		if (catch err = file::save((String)long_script_path, long_script.str_view().ptr[0:long_script.len()]))
		{
			assert(false);
		}
		long_script.free();
		assert(test_support::chmod_path((String)long_script_path, 0o755) == 0);
		curl.set_executable((String)long_script_path);
		assert(curl.start_request(&request));
		String long_config =  curl.temp_config_path.copy(tmem);
		String long_body   =  curl.temp_body_path.copy(tmem);
		int pid            = -1;
		for (int attempt = 0; attempt < 2000 && pid <= 0; attempt++)
		{
			if (path::is_file(pid_path))
			{
				pid = test_support::read_pid_file(tmem, pid_path);
			}
			if (pid <= 0) thread::sleep_ms(1);
		}
		assert(pid > 0);
		assert(curl.active);
		curl.cancel();
		assert(curl.cancel_count == 1);
		assert(!curl.is_alive());
		sz canceled_len = 0;
		assert(curl.read(&err_buffer[0], err_buffer.len, &canceled_len) == AiHttpIoStatus.CANCELLED);
		assert(http_helpers::test_waitpid_nohang(pid) == -1);
		assert(!path::is_file((Path)long_config));
		assert(!path::is_file((Path)long_body));
		assert(curl.temp_config_path.len == 0);
		assert(curl.temp_body_path.len == 0);

		curl.set_executable((String)script_path);
		assert(curl.restart(&request));
		assert(curl.restart_count == 1);
		assert(curl.stop_count == 1);
		DString restart_output;
		restart_output.init(tmem);
		bool restarted_done = false;
		for (int attempt = 0; attempt < 2000 && !restarted_done; attempt++)
		{
			sz got                = 0;
			AiHttpIoStatus status = curl.read(&buffer[0], buffer.len, &got);
			if (status == AiHttpIoStatus.DATA)
			{
				restart_output.append_bytes(buffer[0:(usz)got]);
			}
			else if (status == AiHttpIoStatus.WOULD_BLOCK)
			{
				thread::sleep_ms(1);
			}
			else
			{
				assert(status == AiHttpIoStatus.EOF);
				restarted_done = true;
			}
		}
		assert(restarted_done);
		assert(restart_output.str_view().contains("from-fake"));
		restart_output.free();

		curl.set_executable((String)long_script_path);
		if (catch err = file::delete((String)pid_path))
		{
		}
		assert(curl.start_request(&request));
		String stop_config = curl.temp_config_path.copy(tmem);
		String stop_body   = curl.temp_body_path.copy(tmem);
		pid = -1;
		for (int attempt = 0; attempt < 2000 && pid <= 0; attempt++)
		{
			if (path::is_file(pid_path))
			{
				pid = test_support::read_pid_file(tmem, pid_path);
			}
			if (pid <= 0) thread::sleep_ms(1);
		}
		assert(pid > 0);
		ulong stops_before = curl.stop_count;
		curl.stop();
		assert(curl.stop_count == stops_before + 1);
		assert(!curl.is_alive());
		sz stop_len = 0;
		assert(curl.read(&err_buffer[0], err_buffer.len, &stop_len) == AiHttpIoStatus.EOF);
		assert(http_helpers::test_waitpid_nohang(pid) == -1);
		assert(!path::is_file((Path)stop_config));
		assert(!path::is_file((Path)stop_body));
		assert(curl.temp_config_path.len == 0);
		assert(curl.temp_body_path.len == 0);

		Path stderr_script_path = tmp.write_text(
			tmem,
			"stderr_curl.sh",
			"#!/bin/sh\ni=0\nwhile [ \"$i\" -lt 400 ]; do\n  printf 'stderr line %s sk-bound-secret-566 xxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxxx\\n' \"$i\" >&2\n  i=$((i+1))\ndone\nprintf 'HTTP/1.1 200 OK\\r\\n\\r\\n'\nexit 0\n"
		);
		assert(test_support::chmod_path((String)stderr_script_path, 0o755) == 0);
		curl.set_executable((String)stderr_script_path);
		assert(curl.start_request(&request));
		bool stderr_done = false;
		for (int attempt = 0; attempt < 3000 && !stderr_done; attempt++)
		{
			sz got                = 0;
			AiHttpIoStatus status = curl.read(&buffer[0], buffer.len, &got);
			if (status == AiHttpIoStatus.DATA) continue;
			if (status == AiHttpIoStatus.WOULD_BLOCK)
			{
				thread::sleep_ms(1);
				continue;
			}
			assert(status == AiHttpIoStatus.EOF);
			stderr_done = true;
		}
		assert(stderr_done);
		assert(curl.stderr_capture.len() <= (sz)AI_HTTP_DEFAULT_MAX_STDERR_BYTES);
		assert(!curl.stderr_capture.str_view().contains("sk-bound-secret-566"));
		assert(curl.stderr_capture.str_view().contains("[REDACTED]"));
		assert(curl.stderr_capture.len() > 0);

		request.destroy(tmem);
	};
}