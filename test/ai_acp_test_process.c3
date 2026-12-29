module yun::ai @test;

import std::core::mem;
import std::io::path;
import std::os::posix;
import std::thread;
import std::time::clock;
import yun::test_support;

fn void test_ai_acp_client_process_helper()
{
	$if env::WIN32:
		test_support::skip("ACP process helper test uses POSIX sh");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-acp-proc");
		defer test_support::temp_dir_cleanup(&tmp);
		String script = "#!/bin/sh\n"
			"echo '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{\"loadSession\":false},\"agentInfo\":{\"name\":\"fake-acp\",\"version\":\"1\"}}}'\n"
			"echo 'OPENAI_API_KEY=sk-secret123' >&2\n"
			"while IFS= read -r line; do\n"
			"  case $line in\n"
			"    *session/new*) echo '{\"jsonrpc\":\"2.0\",\"id\":2,\"result\":{\"sessionId\":\"sess-1\"}}' ;;\n"
			"    *session/prompt*)\n"
			"      echo '{\"jsonrpc\":\"2.0\",\"method\":\"session/update\",\"params\":{\"sessionId\":\"sess-1\",\"update\":{\"sessionUpdate\":\"agent_message_chunk\",\"content\":{\"type\":\"text\",\"text\":\"hello from fake\"}}}}'\n"
			"      echo '{\"jsonrpc\":\"2.0\",\"id\":3,\"result\":{\"stopReason\":\"end_turn\"}}' ;;\n"
			"  esac\n"
			"done\n";
		Path script_path = tmp.write_text(tmem, "fake_acp.sh", script);
		String command   = string::format(tmem, "sh \"%s\"", (String)script_path);
		AcpClient client;
		client.init(mem, command, "/workspace");
		defer client.destroy();
		assert(client.start());
		bool initialized   = false;
		bool session_sent  = false;
		bool session_ready = false;
		bool prompt_sent   = false;
		bool text_seen     = false;
		bool done          = false;
		bool stderr_seen   = false;
		long started       = (long)(clock::now() / 1_000_000);
		while (true)
		{
			long now = (long)(clock::now() / 1_000_000);
			(void)client.pump(now);
			AiEvent event;
			while (client.take_event(&event))
			{
				if (event.kind == AiEventKind.INITIALIZED) initialized = true;
				if (event.kind == AiEventKind.SESSION_READY) session_ready = true;
				if (event.kind == AiEventKind.TEXT_DELTA)
				{
					if (event.text.contains("hello from fake")) text_seen = true;
				}
				if (event.kind == AiEventKind.PROMPT_DONE)
				{
					if (event.stop_reason.compare_to("end_turn") == 0) done = true;
				}
				event.destroy(client.allocator);
			}
			if (initialized && !session_sent)
			{
				session_sent = true;
				assert(client.create_session().active());
			}
			if (session_ready && !prompt_sent)
			{
				prompt_sent = true;
				assert(client.prompt("hello").active());
			}
			if (client.last_error.contains("[REDACTED]") && !client.last_error.contains("sk-secret123"))
			{
				stderr_seen = true;
			}
			if (initialized && session_ready && text_seen && done && stderr_seen) break;
			assert(now - started < 5000);
			thread::sleep_ms(5);
		}
		assert(client.status == AcpStatus.READY);
		assert(client.session_id.compare_to("sess-1") == 0);
	};
}

fn void test_ai_acp_process_reaped_posix()
{
	$if env::WIN32:
		test_support::skip("process reaping test uses POSIX waitpid");
		return;
	$endif
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-acp-reap");
		defer test_support::temp_dir_cleanup(&tmp);
		String script = "#!/bin/sh\n"
			"echo $$ > \"$1\"\n"
			"echo '{\"jsonrpc\":\"2.0\",\"id\":1,\"result\":{\"protocolVersion\":1,\"agentCapabilities\":{}}}'\n"
			"while IFS= read -r line; do :; done\n";
		Path script_path = tmp.write_text(tmem, "reap_acp.sh", script);
		Path pid_path    = tmp.child(tmem, "agent.pid");
		String command   = string::format(tmem, "sh \"%s\" \"%s\"", (String)script_path, (String)pid_path);
		AcpClient client;
		client.init(mem, command, "/workspace");
		defer client.destroy();
		assert(client.start());
		bool initialized = false;
		bool pid_ready   = false;
		long started     = (long)(clock::now() / 1_000_000);
		while (!initialized || !pid_ready)
		{
			long now = (long)(clock::now() / 1_000_000);
			(void)client.pump(now);
			AiEvent event;
			while (client.take_event(&event))
			{
				if (event.kind == AiEventKind.INITIALIZED) initialized = true;
				event.destroy(client.allocator);
			}
			if (path::exists(pid_path))
			{
				long? size_opt = path::file_size(pid_path);
				if (try size = size_opt)
				{
					if (size > 0) pid_ready = true;
				}
			}
			if (initialized && pid_ready) break;
			assert(now - started < 5000);
			thread::sleep_ms(2);
		}
		long pid_opt = test_support::read_trimmed_long(tmem, pid_path);
		assert(pid_opt >= 0);
		int pid = (int)pid_opt;
		client.stop();
		assert(client.status == AcpStatus.STOPPED);
		int status = 0;
		int result = (int)posix::waitpid(pid, &status, posix::WNOHANG);
		assert(result == -1);
	};
}