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

fn void clipboard_clear()
{
	g_clipboard.len = 0;
	g_clipboard.data[0] = 0;
}

fn void clipboard_reset()
{
	clipboard_clear();
	g_clipboard.mock = false;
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
	if (g_clipboard.mock || virtual_active() || !rl::is_window_ready()) return;
	ZString clip = rl::get_clipboard_text();
	if (!clip)
	{
		clipboard_clear();
		return;
	}
	String view = clip.str_view();
	clipboard_apply_system(view.len > 0, view);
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
	if (!g_clipboard.mock && !virtual_active() && rl::is_window_ready())
	{
		@pool()
		{
			rl::set_clipboard_text(text.zstr_tcopy());
		};
	}
}

fn String clipboard_get(Allocator allocator)
{
	if (!g_clipboard.mock && !virtual_active() && rl::is_window_ready())
	{
		ZString clip = rl::get_clipboard_text();
		if (!clip) return "";
		String view = clip.str_view();
		if (view.len == 0) return "";
		clipboard_apply_system(true, view);
		return view.copy(allocator);
	}
	if (g_clipboard.len <= 0) return "";
	return ((String)g_clipboard.data[0:(usz)g_clipboard.len]).copy(allocator);
}

fn bool clipboard_equals(String expected)
{
	return clipboard_view().compare_to(expected) == 0;
}