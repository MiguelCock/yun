module yun::lsp::fake;

import std::collections::list;
import std::collections::object;
import std::core::mem::alloc;
import std::encoding::json;
import std::thread::channel;
import yun::lsp;

struct FakeTransport
{
	Allocator allocator;
	List{String} written;
	bool alive;
}

fn void fake_init(FakeTransport* fake, Allocator allocator)
{
	fake.allocator = allocator;
	fake.written.init(allocator);
	fake.alive = true;
}

fn void fake_free(FakeTransport* fake)
{
	for (sz i = 0; i < fake.written.len(); i++)
	{
		fake.written[i].free(fake.allocator);
	}
	fake.written.free();
}

fn bool fake_write(void* ctx, char[] bytes)
{
	FakeTransport* fake = (FakeTransport*)ctx;
	fake.written.push(((String)bytes).copy(fake.allocator));
	return true;
}

fn sz? fake_read(void* ctx, char* buffer, sz size)
{
	(void)ctx;
	(void)buffer;
	(void)size;
	return 0;
}

fn bool fake_alive(void* ctx)
{
	FakeTransport* fake = (FakeTransport*)ctx;
	return fake.alive;
}

fn void fake_close(void* ctx)
{
	(void)ctx;
}

fn LspTransport fake_transport(FakeTransport* fake)
{
	return {
		.ctx = fake,
		.write = &fake_write,
		.read = &fake_read,
		.is_alive = &fake_alive,
		.close = &fake_close,
	};
}
fn LspClient* fake_client(Allocator allocator)
{
	LspClient* client = alloc::new(allocator, LspClient);
	client.init(allocator, "c", "file:///root");
	client.status = LspStatus.READY;
	return client;
}

fn void fake_response(LspClient* client, int id, String method, String json_text)
{
	Object*? parsed = json::parse(client.allocator, json_text);
	if (catch err = parsed) unreachable("invalid fake LSP response JSON");
	client.responses.push({ .id = id, .method = method.copy(client.allocator), .message = parsed });
}

fn void fake_queue(LspClient* client, String json)
{
	if (!client.incoming)
	{
		UnboundedChannel{String}*? created = channel::create_unbounded{String}(mem);
		if (catch err = created) unreachable("fake LSP: could not create incoming channel");
		client.incoming = created;
	}
	(void)client.incoming.push(json.copy(mem));
}

fn int fake_written_count(FakeTransport* fake, String needle)
{
	int count = 0;
	for (sz i = 0; i < fake.written.len(); i++)
	{
		if (fake.written[i].contains(needle)) count++;
	}
	return count;
}

fn void fake_clear_written(FakeTransport* fake)
{
	for (sz i = 0; i < fake.written.len(); i++) fake.written[i].free(fake.allocator);
	fake.written.clear();
}

fn void clear_targets(List{DefinitionTarget}* list)
{
	for (sz i = 0; i < list.len(); i++)
	{
		if ((*list)[i].path.len) (*list)[i].path.free(list.allocator);
	}
	list.clear();
}