module yun::ai::fake;

import std::collections::list;
import std::core::mem;
import std::math;
import yun::ai;

struct FakeTransport
{
	Allocator allocator;
	List{String} written;
	String input;
	usz input_offset;
	bool alive;
	bool fail_write;
	bool invalidate_on_close;
	int close_count;
}

fn void fake_init(FakeTransport* fake, Allocator allocator)
{
	fake.allocator = allocator;
	fake.written.init(allocator);
	fake.input = "";
	fake.input_offset = 0;
	fake.alive = true;
	fake.fail_write = false;
	fake.invalidate_on_close = false;
	fake.close_count = 0;
}

fn void fake_free(FakeTransport* fake)
{
	for (sz i = 0; i < fake.written.len(); i++)
	{
		ai::ai_str_clear(&fake.written[i], fake.allocator);
	}
	fake.written.free();
	ai::ai_str_clear(&fake.input, fake.allocator);
}

fn void fake_set_input(FakeTransport* fake, String input)
{
	ai::ai_str_clear(&fake.input, fake.allocator);
	fake.input = input.len > 0 ? input.copy(fake.allocator) : "";
	fake.input_offset = 0;
}

fn bool fake_write(void* ctx, char[] bytes)
{
	FakeTransport* fake = (FakeTransport*)ctx;
	if (fake.fail_write) return false;
	fake.written.push(((String)bytes).copy(fake.allocator));
	return true;
}

fn sz? fake_read(void* ctx, char* buffer, sz size)
{
	FakeTransport* fake = (FakeTransport*)ctx;
	if (fake.input_offset >= fake.input.len) return 0;
	usz remaining = fake.input.len - fake.input_offset;
	usz take      = size > 0 ? math::min((usz)size, remaining) : remaining;
	mem::copy(buffer, fake.input.ptr + fake.input_offset, (sz)take);
	fake.input_offset += take;
	return (sz)take;
}

fn bool fake_alive(void* ctx)
{
	FakeTransport* fake = (FakeTransport*)ctx;
	return fake.alive;
}

fn void fake_close(void* ctx)
{
	FakeTransport* fake = (FakeTransport*)ctx;
	fake.close_count++;
	if (fake.invalidate_on_close)
	{
		fake.fail_write = true;
		fake.alive = false;
	}
}

fn AiTransport fake_transport(FakeTransport* fake)
{
	return {
		.ctx = fake,
		.write = &fake_write,
		.read = &fake_read,
		.is_alive = &fake_alive,
		.close = &fake_close,
	};
}

fn void fake_clear_written(FakeTransport* fake)
{
	for (sz i = 0; i < fake.written.len(); i++)
	{
		ai::ai_str_clear(&fake.written[i], fake.allocator);
	}
	fake.written.clear();
}

fn String fake_last_written(FakeTransport* fake)
{
	if (fake.written.len() == 0) return "";
	return fake.written[fake.written.len() - 1];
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

struct PermissionProbe
{
	int calls;
	AcpPermissionKind kind;
	bool has_title;
	bool has_command;
	bool has_path;
}

fn void permission_probe_record(PermissionProbe* probe, AcpPermissionRequest* request)
{
	if (!probe) return;
	probe.calls++;
	probe.kind = request.classification;
	probe.has_title = request.title.len > 0;
	probe.has_command = request.command.len > 0;
	probe.has_path = request.path.len > 0;
}

fn AcpPermissionDecision permission_allow_once(void* ctx, AcpPermissionRequest* request)
{
	PermissionProbe* probe = (PermissionProbe*)ctx;
	permission_probe_record(probe, request);
	return { .kind = AcpPermissionDecisionKind.SELECTED, .option_id = "allow-once" };
}

fn AcpPermissionDecision permission_cancel(void* ctx, AcpPermissionRequest* request)
{
	PermissionProbe* probe = (PermissionProbe*)ctx;
	permission_probe_record(probe, request);
	return { .kind = AcpPermissionDecisionKind.CANCELLED, .option_id = "" };
}

fn AcpPermissionDecision permission_bogus(void* ctx, AcpPermissionRequest* request)
{
	PermissionProbe* probe = (PermissionProbe*)ctx;
	permission_probe_record(probe, request);
	return { .kind = AcpPermissionDecisionKind.SELECTED, .option_id = "not-an-option" };
}