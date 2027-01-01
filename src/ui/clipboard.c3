module yun::ui;

import yun::input;

fn void clipboard_reset()
{
	input::clipboard_reset();
}

fn bool clipboard_copy_text(String text)
{
	if (text.len == 0) return false;
	input::clipboard_set(text);
	if (input::clipboard_host_authoritative()) return true;
	return input::clipboard_view().compare_to(text) == 0;
}

fn String clipboard_read_text(Allocator allocator)
{
	return input::clipboard_get(allocator);
}