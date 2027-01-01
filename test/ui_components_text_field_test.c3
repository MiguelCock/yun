module yun::ui @test;

import raylib6::rl;
import std::math::geometry;
import yun::input;
import yun::test_support;

fn void test_text_field_selection_bounds_and_rect_geometry()
{
	usz start = 99;
	usz end   = 99;
	text_field_selection_bounds(2, 5, 8, &start, &end);
	assert(start == 2 && end == 5);
	text_field_selection_bounds(7, 3, 8, &start, &end);
	assert(start == 3 && end == 7);
	text_field_selection_bounds(20, 30, 6, &start, &end);
	assert(start == 6 && end == 6);
	text_field_selection_bounds(4, 4, 10, &start, &end);
	assert(start == 4 && end == 4);

	TextFieldStyle style = text_field_style();
	style.padding_x = 5.0f;
	style.padding_y = 3.0f;
	Rect field = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 30.0f };
	Rect empty = text_field_selection_rect((RLFont) { }, field, style, "abc", 12.0f, 2, 2, 0.0f);
	assert(empty.width == 0.0f && empty.height == 0.0f);
	Rect also_empty = text_field_selection_rect((RLFont) { }, field, style, "", 12.0f, 0, 0, 0.0f);
	assert(also_empty.width == 0.0f);

	TextFieldView view = {
		.text = "selection",
		.caret = 4,
		.active = true,
		.sel_anchor = 1,
		.sel_cursor = 5,
	};
	assert(view.sel_anchor == 1 && view.sel_cursor == 5 && view.caret == 4);
	Rect inner = text_field_inner_rect(field, style);
	assert(inner.x == 15.0f && inner.y == 23.0f);
	Rect clipped = text_field_selection_rect((RLFont) { }, field, style, "abc", 12.0f, 0, 3, 1000.0f);
	assert(clipped.width == 0.0f);
}

fn void test_text_field_insert_delete_and_utf8_replacement()
{
	char[16] buffer;
	int len = 0;
	buffer[0] = 0;
	int caret = text_field_insert_text(&buffer[0], &len, 12, 0, "a\xC3\xA9");
	assert(caret == 3 && len == 3);
	String text = (String)buffer[0:len];
	assert(text.compare_to("a\xC3\xA9") == 0);
	assert(buffer[len] == 0);
	caret = text_field_insert_text(&buffer[0], &len, 12, 1, "X");
	assert(caret == 2 && len == 4);
	text = (String)buffer[0:len];
	assert(text.compare_to("aX\xC3\xA9") == 0);
	caret = text_field_insert_text(&buffer[0], &len, 12, 4, "!");
	assert(((String)buffer[0:len]).compare_to("aX\xC3\xA9!") == 0);
	assert(caret == 5 && len == 5);
	caret = text_field_replace_range(&buffer[0], &len, 12, 0, 4, "Z");
	assert(caret == 1 && len == 2);
	text = (String)buffer[0:len];
	assert(text.compare_to("Z!") == 0);
	caret = text_field_delete_range(&buffer[0], &len, 1, 2);
	assert(caret == 1 && len == 1);
	text = (String)buffer[0:len];
	assert(text.compare_to("Z") == 0);

	len = 0;
	buffer[0] = 0;
	caret = text_field_insert_text(&buffer[0], &len, 4, 0, "\x01A\x7F\tB");
	assert(caret == 2 && len == 2);
	text = (String)buffer[0:len];
	assert(text.compare_to("AB") == 0);
	caret = text_field_insert_text(&buffer[0], &len, 8, 1, "XYZ");
	assert(caret == 4 && len == 5);
	text = (String)buffer[0:len];
	assert(text.compare_to("AXYZB") == 0);
	caret = text_field_replace_range(&buffer[0], &len, 8, 0, 1, "Q");
	assert(caret == 1 && len == 5);
	text = (String)buffer[0:len];
	assert(text.compare_to("QXYZB") == 0);
	caret = text_field_delete_range(&buffer[0], &len, 1, 4);
	assert(caret == 1 && len == 2);
	text = (String)buffer[0:len];
	assert(text.compare_to("QB") == 0);
	assert(text_field_insert_text(&buffer[0], &len, 8, 1, "") == 1);
	assert(len == 2);
}

fn void test_text_field_copy_cut_paste_clipboard()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	input::clipboard_reset();
	input::clipboard_mock_set(true);
	String sample = "h\xC3\xA9llo";
	usz a         = 1;
	usz b         = 4;
	assert(!text_field_copy_range(sample, 1, 1));
	assert(text_field_copy_range(sample, a, b));
	assert(input::clipboard_view().compare_to("\xC3\xA9l") == 0);
	assert(text_field_copy_range(sample, 0, sample.len));

	char[32] buffer;
	int len = 0;
	buffer[0] = 0;
	assert(text_field_insert_text(&buffer[0], &len, 24, 0, "alpha beta") == 10);
	int caret = text_field_cut_range(&buffer[0], &len, 0, 5);
	assert(caret == 0 && len == 5);
	assert(((String)buffer[0:len]).compare_to(" beta") == 0);
	assert(input::clipboard_view().compare_to("alpha") == 0);

	int pasted = text_field_paste_clipboard(tmem, &buffer[0], &len, 24, 0, 0);
	assert(pasted == 5 && len == 10);
	assert(((String)buffer[0:len]).compare_to("alpha beta") == 0);
	input::clipboard_set("");
	int no_paste = text_field_paste_clipboard(tmem, &buffer[0], &len, 24, 0, 0);
	assert(no_paste == 0 && len == 10);
	input::clipboard_set("\x01\xC3\xA9\x7A");
	int pasted2 = text_field_paste_clipboard(tmem, &buffer[0], &len, 24, 0, 0);
	assert(pasted2 == 3 && len == 13);
	assert(((String)buffer[0:3]).compare_to("\xC3\xA9z") == 0);

	char[4] tiny;
	int tiny_len = 0;
	tiny[0] = 0;
	int clipped = text_field_insert_text(&tiny[0], &tiny_len, 2, 0, "\xC3\xA9x");
	assert(clipped == 2);
	assert(tiny_len == 2);
	assert(((String)tiny[0:tiny_len]).compare_to("\xC3\xA9") == 0);
}