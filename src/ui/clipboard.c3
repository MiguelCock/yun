module yun::ui;

import raylib6::rl;

fn void clipboard_copy_text(String text)
{
	if (text.len == 0 || !rl::is_window_ready()) return;
	@pool()
	{
		rl::set_clipboard_text(text.zstr_tcopy());
	};
}

fn String clipboard_read_text(Allocator allocator)
{
	if (!rl::is_window_ready()) return "";
	ZString clip = rl::get_clipboard_text();
	if (!clip) return "";
	String view = clip.str_view();
	if (view.len == 0) return "";
	return view.copy(allocator);
}