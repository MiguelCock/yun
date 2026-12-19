module yun::ai::http_helpers;

import libc;
import std::collections::list;
import std::io::file;
import std::io::path;
import std::os::posix;
import yun::ai;
import yun::ai::http_fake;

fn void destroy_events(List{AiEvent}* events, Allocator allocator)
{
	for (sz i = 0; i < events.len(); i++)
	{
		events.get(i).destroy(allocator);
	}
	events.free();
}

fn sz drain_events(AiHttpClient* client, List{AiEvent}* out)
{
	sz count = 0;
	AiEvent event;
	while (client.take_event(&event))
	{
		out.push(event);
		count++;
	}
	return count;
}

fn void teardown_fake_client(AiHttpClient* client, FakeHttpTransport* fake)
{
	client.destroy();
	http_fake::fake_http_free(fake);
}

fn void push_chunked(FakeHttpTransport* fake, String data, usz step)
{
	if (step == 0) step = 1;
	usz offset = 0;
	while (offset < data.len)
	{
		usz len = data.len - offset < step ? data.len - offset : step;
		http_fake::fake_http_push_chunk(fake, data[offset:len]);
		offset += len;
	}
}

fn void setup_fake_client(AiHttpClient* client, FakeHttpTransport* fake, Allocator allocator)
{
	http_fake::fake_http_init(fake, allocator);
	client.init(allocator);
	client.set_transport(http_fake::fake_http_transport(fake));
}

fn AiProviderRequestInput provider_input(
	AiRegistry* registry,
	String provider_id,
	String model_id,
	String secret_env,
	AiMessage[] messages
)
{
	AiProviderRequestInput input = { };
	input.registry = registry;
	input.provider_id = provider_id;
	input.model_id = model_id;
	input.secret_env = secret_env;
	input.messages = messages;
	input.capability = AiCapability.CHAT;
	return input;
}

fn void destroy_messages(AiMessage[] messages, Allocator allocator)
{
	for (usz i = 0; i < messages.len; i++)
	{
		messages[i].destroy(allocator);
	}
}

fn void destroy_context(AiContextItem[] items, Allocator allocator)
{
	for (usz i = 0; i < items.len; i++)
	{
		items[i].destroy(allocator);
	}
}

fn void cleanup_request_result(AiHttpRequest* request, String* secret, AiError* error, Allocator allocator)
{
	request.destroy(allocator);
	if (secret.len > 0) secret.free(allocator);
	*secret = "";
	error.destroy(allocator);
}

fn String request_header(AiHttpRequest* request, String name)
{
	for (sz i = 0; i < request.headers.len(); i++)
	{
		if (ai::ai_http_header_name_equal(request.headers.get(i).name, name))
		{
			return request.headers.get(i).value;
		}
	}
	return "";
}

fn String http_response_sse(Allocator allocator, String body)
{
	return string::format(allocator, "HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n%s", body);
}

fn String http_response_error(Allocator allocator, int status, String body)
{
	return string::format(allocator, "HTTP/1.1 %d Error\r\nContent-Type: application/json\r\n\r\n%s", status, body);
}

fn uint file_mode(String path)
{
	$if env::WIN32:
		(void)path;
		return 0;
	$else
		@pool()
		{
			libc::Stat st;
			if (libc::stat(path.zstr_tcopy(), &st) != 0) return 0;
			return (uint)st.st_mode & 0o777;
		};
	$endif
}

fn bool path_exists(String path)
{
	return path::is_file((Path)path);
}

fn int test_waitpid_nohang(int pid)
{
	$if env::WIN32:
		(void)pid;
		return -2;
	$else
		@pool()
		{
			CInt status;
			return (int)posix::waitpid(pid, &status, posix::WNOHANG);
		};
	$endif
}

fn int read_pid_file(Allocator allocator, Path path)
{
	char[]? data = file::load(allocator, (String)path);
	if (catch err = data) return -1;
	String text  = ((String)data).trim();
	long? parsed = text.to_long();
	if (catch err = parsed) return -1;
	return (int)parsed;
}