module yun::ui;

import raylib6::rl;

const usz CLIPBOARD_FALLBACK_CAPACITY = 64 * 1024;

char[CLIPBOARD_FALLBACK_CAPACITY] g_clipboard_fallback;
usz g_clipboard_fallback_len;

fn void clipboard_reset()
{
	g_clipboard_fallback_len = 0;
}

fn bool clipboard_copy_text(String text)
{
	if (text.len == 0) return false;
	if (rl::is_window_ready())
	{
		@pool()
		{
			rl::set_clipboard_text(text.zstr_tcopy());
		};
		return true;
	}
	if (text.len > CLIPBOARD_FALLBACK_CAPACITY) return false;
	for (usz i = 0; i < text.len; i++) g_clipboard_fallback[i] = text[i];
	g_clipboard_fallback_len = text.len;
	return true;
}

fn String clipboard_read_text(Allocator allocator)
{
	if (rl::is_window_ready())
	{
		ZString clip = rl::get_clipboard_text();
		if (clip)
		{
			String view = clip.str_view();
			if (view.len > 0) return view.copy(allocator);
		}
	}
	if (g_clipboard_fallback_len > 0)
	{
		String view = (String)g_clipboard_fallback[0:g_clipboard_fallback_len];
		return view.copy(allocator);
	}
	return "";
}