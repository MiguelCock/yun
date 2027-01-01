module yun::input;

import raylib6::rl;

const int INPUT_CLIPBOARD_CAPACITY = 256 * 1024;

struct VirtualClipboard
{
	char[INPUT_CLIPBOARD_CAPACITY + 1] data;
	int len;
	bool mock;
}

VirtualClipboard g_clipboard;
bool g_clipboard_host_override;
bool g_clipboard_host_ready;
bool g_clipboard_host_available;
String g_clipboard_host_text;

fn void clipboard_clear()
{
	g_clipboard.len = 0;
	g_clipboard.data[0] = 0;
}

fn void clipboard_reset()
{
	clipboard_clear();
	g_clipboard.mock = false;
	g_clipboard_host_override = false;
	g_clipboard_host_ready = false;
	g_clipboard_host_available = false;
	g_clipboard_host_text = "";
}

fn void clipboard_host_test_set(bool active, bool ready, bool available, String text)
{
	g_clipboard_host_override = active;
	g_clipboard_host_ready = ready;
	g_clipboard_host_available = available;
	g_clipboard_host_text = text;
}

fn bool clipboard_host_ready()
{
	if (g_clipboard_host_override) return g_clipboard_host_ready;
	return rl::is_window_ready();
}

fn bool clipboard_host_authoritative()
{
	return !g_clipboard.mock && !virtual_active() && clipboard_host_ready();
}

fn bool clipboard_host_read(String* out)
{
	if (g_clipboard_host_override)
	{
		if (!g_clipboard_host_available) return false;
		*out = g_clipboard_host_text;
		return true;
	}
	ZString clip = rl::get_clipboard_text();
	if (!clip) return false;
	*out = clip.str_view();
	return true;
}

fn void clipboard_host_write(String text)
{
	if (g_clipboard_host_override || !clipboard_host_ready()) return;
	@pool()
	{
		rl::set_clipboard_text(text.zstr_tcopy());
	};
}

fn void clipboard_mock_set(bool enabled)
{
	g_clipboard.mock = enabled;
}

fn bool clipboard_mocked()
{
	return g_clipboard.mock;
}

fn void clipboard_store_internal(String text)
{
	int count = text.len > (usz)INPUT_CLIPBOARD_CAPACITY ? INPUT_CLIPBOARD_CAPACITY : (int)text.len;
	for (int i = 0; i < count; i++) g_clipboard.data[i] = text[(usz)i];
	g_clipboard.len = count;
	g_clipboard.data[count] = 0;
}

fn void clipboard_apply_system(bool available, String text)
{
	if (available && text.len > 0)
	{
		clipboard_store_internal(text);
	}
	else
	{
		clipboard_clear();
	}
}

fn void clipboard_sync_from_system()
{
	if (g_clipboard.mock || virtual_active() || !clipboard_host_ready()) return;
	String view    = "";
	bool available = clipboard_host_read(&view);
	clipboard_apply_system(available && view.len > 0, available ? view : "");
}

fn String clipboard_view()
{
	clipboard_sync_from_system();
	return (String)g_clipboard.data[0:(usz)g_clipboard.len];
}

fn bool clipboard_empty()
{
	return clipboard_view().len == 0;
}

fn void clipboard_set(String text)
{
	clipboard_store_internal(text);
	if (clipboard_host_authoritative()) clipboard_host_write(text);
}

fn String clipboard_get(Allocator allocator)
{
	clipboard_sync_from_system();
	if (g_clipboard.len <= 0) return "";
	return ((String)g_clipboard.data[0:(usz)g_clipboard.len]).copy(allocator);
}

fn bool clipboard_equals(String expected)
{
	return clipboard_view().compare_to(expected) == 0;
}