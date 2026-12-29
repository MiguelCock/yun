module yun::ui @test;

import raylib6::rl;
import std::math;
import yun::test_support;

fn void test_utf8_caret_helpers()
{
	String text = "éx";
	assert(prev_utf8(text, 0) == 0);
	assert(prev_utf8(text, 1) == 0);
	assert(prev_utf8(text, 2) == 0);
	assert(prev_utf8(text, 3) == 2);
	assert(utf8_caret_index(text, 0) == 0);
	assert(utf8_caret_index(text, 1) == 0);
	assert(utf8_caret_index(text, 2) == 2);
	assert(utf8_caret_index(text, 3) == 3);
	assert(utf8_caret_index(text, 99) == 3);
	assert(utf8_count(text) == 2);

	String emoji = "a😀b";
	assert(utf8_count(emoji) == 3);
	assert(prev_utf8(emoji, 6) == 5);
	assert(prev_utf8(emoji, 5) == 1);
	assert(prev_utf8(emoji, 1) == 0);
	assert(utf8_caret_index(emoji, 3) == 1);
	assert(utf8_caret_index(emoji, 4) == 1);
	assert(utf8_caret_index(emoji, 5) == 5);
	assert(prev_utf8("", 4) == 0);
}

fn void test_utf8_measure_and_caret_helpers()
{
	RLFont font = (RLFont) { };
	assert(measure_text_prefix(font, "", 10.0f, 0) == 0.0f);
	assert(measure_text_prefix(font, "abc", 10.0f, 0) == 0.0f);
	assert(text_caret_x(font, "", 10.0f, 2) == 0.0f);
	assert(text_caret_x(font, "abc", 10.0f, 0) == 0.0f);
	assert(text_caret_index_at_x(font, "", 10.0f, 50.0f) == 0);
	assert(text_caret_index_at_x(font, "abc", 10.0f, 0.0f) == 0);
	assert(text_caret_index_at_x(font, "abc", 10.0f, -4.0f) == 0);

	assert(text_scroll_to_caret(20.0f, 100.0f, 0.0f) == 0.0f);
	assert(text_scroll_to_caret(150.0f, 100.0f, 0.0f) == 50.0f);
	assert(text_scroll_to_caret(40.0f, 100.0f, 60.0f) == 40.0f);
	assert(text_scroll_to_caret(-10.0f, 100.0f, 0.0f) == 0.0f);
	assert(text_scroll_to_caret(20.0f, 0.0f, 30.0f) == 0.0f);
}

fn void test_control_state_flags_and_precedence()
{
	assert(control_state_from({ }) == ControlState.NORMAL);
	assert(control_state_from({ .focused = true }) == ControlState.FOCUSED);
	assert(control_state_from({ .focused = true, .toggled = true }) == ControlState.TOGGLED);
	assert(control_state_from({ .focused = true, .toggled = true, .selected = true }) == ControlState.SELECTED);
	assert(control_state_from(
		{
			.hovered = true,
			.selected = true,
		}
	) == ControlState.HOVER);
	assert(control_state_from(
		{
			.hovered = true,
			.pressed = true,
		}
	) == ControlState.PRESSED);
	assert(control_state_from(
		{
			.hovered = true,
			.pressed = true,
			.disabled = true,
		}
	) == ControlState.DISABLED);

	Rect r = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	assert(control_state_full(r, { 20.0f, 30.0f }, false, true, false, true, false) == ControlState.HOVER);
	assert(control_state_full(r, { 0.0f, 0.0f }, false, true, false, true, false) == ControlState.SELECTED);
	assert(control_state_full(r, { 0.0f, 0.0f }, false, true, false, true, true) == ControlState.SELECTED);
	assert(control_state_full(r, { 0.0f, 0.0f }, false, true, false, false, true) == ControlState.TOGGLED);
	assert(control_state_full(r, { 0.0f, 0.0f }, false, true, false, false, false) == ControlState.NORMAL);
}

fn void test_control_fill_full_semantic_states()
{
	RLColor normal   = { 1, 2, 3, 4 };
	RLColor hover    = { 5, 6, 7, 8 };
	RLColor pressed  = { 9, 10, 11, 12 };
	RLColor selected = { 17, 18, 19, 20 };
	RLColor toggled  = { 21, 22, 23, 24 };
	RLColor disabled = { 13, 14, 15, 16 };
	assert(control_fill_full(ControlState.SELECTED, normal, hover, pressed, selected, toggled, disabled)[0] == 17);
	assert(control_fill_full(ControlState.TOGGLED, normal, hover, pressed, selected, toggled, disabled)[0] == 21);
	assert(control_fill_full(ControlState.FOCUSED, normal, hover, pressed, selected, toggled, disabled)[0] == 1);
	assert(control_fill(ControlState.SELECTED, normal, hover, pressed, disabled)[0] == 9);
}

fn void test_control_press_origin_activation()
{
	Rect r            = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	RLVector2 inside  = { 20.0f, 30.0f };
	RLVector2 outside = { 0.0f, 0.0f };

	Control control;
	assert(!control.update(r, control_input(inside, false, false, false, true)));
	assert(control.state == ControlState.HOVER);
	assert(control.hovered);

	assert(!control.update(r, control_input(inside, true, true, false, true)));
	assert(control.state == ControlState.PRESSED);
	assert(control.pressed);
	assert(control.press_origin);

	assert(control.update(r, control_input(inside, false, false, true, true)));
	assert(control.state == ControlState.HOVER);
	assert(control.clicked);
	assert(!control.press_origin);
	assert(!control.pressed);
}

fn void test_control_press_origin_outside_start_and_drag_out()
{
	Rect r            = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	RLVector2 inside  = { 20.0f, 30.0f };
	RLVector2 outside = { 0.0f, 0.0f };

	Control from_outside;
	assert(!from_outside.update(r, control_input(outside, true, true, false, true)));
	assert(!from_outside.press_origin);
	assert(!from_outside.pressed);
	assert(!from_outside.update(r, control_input(inside, true, false, false, true)));
	assert(!from_outside.pressed);
	assert(from_outside.state == ControlState.HOVER);
	assert(!from_outside.update(r, control_input(inside, false, false, true, true)));
	assert(!from_outside.clicked);

	Control drag_out;
	assert(!drag_out.update(r, control_input(inside, true, true, false, true)));
	assert(drag_out.state == ControlState.PRESSED);
	assert(!drag_out.update(r, control_input(outside, true, false, false, true)));
	assert(!drag_out.pressed);
	assert(drag_out.state == ControlState.NORMAL);
	assert(!drag_out.update(r, control_input(outside, false, false, true, true)));
	assert(!drag_out.clicked);

	Control disabled;
	assert(!disabled.update(r, control_input(inside, true, true, false, false)));
	assert(disabled.state == ControlState.DISABLED);
	assert(!disabled.press_origin);
	assert(!disabled.update(r, control_input(inside, false, false, true, false)));
	assert(!disabled.clicked);
}

fn void test_control_flags_through_update()
{
	Rect r            = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 40.0f };
	RLVector2 outside = { 0.0f, 0.0f };
	Control control;
	control.update(r, control_input(outside, false, false, false, true, true, false, false));
	assert(control.state == ControlState.FOCUSED);
	control.update(r, control_input(outside, false, false, false, true, false, true, false));
	assert(control.state == ControlState.SELECTED);
	control.update(r, control_input(outside, false, false, false, true, false, false, true));
	assert(control.state == ControlState.TOGGLED);
	assert(control.toggled);
	assert(!control.selected);
}

fn void test_text_physical_pixel_scale()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	ui::set_dpi(1.0f, 1.0f);
	assert(render_scale() == 1.0f);
	assert(physical_text_px(13.0f) == 13);
	ui::set_dpi(1.5f, 1.0f);
	assert(render_scale() == 1.5f);
	assert(physical_text_px(12.0f) == 18);
	ui::set_dpi(2.0f, 1.0f);
	assert(render_scale() == 2.0f);
	assert(physical_text_px(10.0f) == 20);
}

fn void test_scroll_list_state_and_geometry()
{
	ScrollList list = {
		.bounds = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 80.0f },
		.row_height = 20.0f,
		.row_count = 10,
		.scroll = 0,
	};
	assert(list.visible_rows() == 4);
	assert(list.max_scroll() == 6);
	assert(list.row_visible(0));
	assert(!list.row_visible(4));
	assert(!list.row_visible(-1));
	assert(!list.row_visible(10));

	list.scroll = -2;
	list.clamp();
	assert(list.scroll == 0);
	list.scroll = 99;
	list.clamp();
	assert(list.scroll == 6);

	list.scroll = 0;
	list.ensure_visible(7);
	assert(list.scroll == 4);
	assert(list.row_visible(4));
	assert(list.row_visible(7));
	assert(!list.row_visible(8));
	Rect row7 = list.row_rect(7);
	assert(row7.x == 10.0f && row7.y == 80.0f && row7.width == 100.0f && row7.height == 20.0f);

	assert(list.row_at({ 20.0f, 45.0f }) == 5);
	assert(list.row_at({ 20.0f, 100.0f }) == -1);
	assert(list.row_at({ 0.0f, 30.0f }) == -1);
	assert(list.handle_wheel({ 20.0f, 30.0f }, 1.0f));
	assert(list.scroll == 1);
	assert(!list.handle_wheel({ 0.0f, 0.0f }, -1.0f));
	assert(list.scroll == 1);
	assert(list.handle_wheel({ 20.0f, 30.0f }, -1.0f));
	assert(list.scroll == 4);
	assert(!list.handle_wheel({ 20.0f, 30.0f }, 0.0f));

	list.scroll = 0;
	list.ensure_visible(2);
	assert(list.scroll == 0);
	list.ensure_visible(9);
	assert(list.scroll == 6);
	list.ensure_visible(-1);
	assert(list.scroll == 6);

	ScrollList empty = {
		.bounds = { .x = 0.0f, .y = 0.0f, .width = 100.0f, .height = 10.0f },
		.row_height = 20.0f,
		.row_count = 5,
		.scroll = 3,
	};
	assert(empty.visible_rows() == 0);
	assert(empty.max_scroll() == 0);
	empty.clamp();
	assert(empty.scroll == 0);
	assert(empty.row_at({ 5.0f, 5.0f }) == -1);
}

fn void test_hold_repeat_timing_and_direction()
{
	HoldRepeat hold = hold_repeat();
	assert(hold.delay == HOLD_REPEAT_DELAY);
	assert(hold.interval == HOLD_REPEAT_INTERVAL);
	hold.start(1, 10.0);
	assert(hold.tick(1, 10.29) == 0);
	assert(hold.tick(1, 10.31) == 1);
	assert(hold.tick(1, 10.34) == 0);
	assert(hold.tick(1, 10.36) == 1);
	assert(hold.tick(0, 10.40) == 0);
	assert(hold.direction == 0);
	assert(hold.tick(1, 20.0) == 0);

	hold.start(-1, 0.0);
	assert(hold.tick(-1, 0.29) == 0);
	assert(hold.tick(-1, 0.31) == -1);
	assert(hold.tick(1, 0.40) == 0);
	assert(hold.direction == 0);
	hold.stop();
	assert(hold.direction == 0 && hold.next == 0.0);

	HoldRepeat custom = hold_repeat(0.10, 0.05);
	custom.start(2, 1.0);
	assert(custom.tick(2, 1.09) == 0);
	assert(custom.tick(2, 1.11) == 2);
	assert(custom.tick(2, 1.15) == 0);
	assert(custom.tick(2, 1.17) == 2);
}

fn void test_text_field_layout_helpers()
{
	TextFieldStyle style = { .padding_x = 8.0f, .padding_y = 3.0f };
	Rect field           = { .x = 10.0f, .y = 20.0f, .width = 100.0f, .height = 30.0f };
	Rect inner           = text_field_inner_rect(field, style);
	assert(inner.x == 18.0f && inner.y == 23.0f);
	assert(inner.width == 84.0f && inner.height == 24.0f);
}

fn void test_field_text_utf8_and_paste_helpers()
{
	char[12] buffer;
	int len = 0;
	buffer[0] = 0;
	assert(field_text_append(&buffer[0], &len, 8, 'a'));
	assert(field_text_append(&buffer[0], &len, 8, 0xE9));
	assert(field_text_append(&buffer[0], &len, 8, 0x1F600));
	assert(len == 7);
	assert(buffer[0] == 'a');
	assert(buffer[1] == (char)0xC3 && buffer[2] == (char)0xA9);
	assert(buffer[3] == (char)0xF0 && buffer[4] == (char)0x9F && buffer[5] == (char)0x98 && buffer[6] == (char)0x80);
	assert(buffer[7] == 0);
	assert(field_text_append(&buffer[0], &len, 8, 'b'));
	assert(len == 8);
	assert(!field_text_append(&buffer[0], &len, 8, 'c'));
	assert(!field_text_append(&buffer[0], &len, 8, 10));
	assert(!field_text_append(&buffer[0], &len, 8, 0xD800));
	assert(!field_text_append(&buffer[0], &len, 8, 0x110000));

	field_text_backspace(&buffer[0], &len);
	assert(len == 7 && buffer[7] == 0);
	field_text_backspace(&buffer[0], &len);
	field_text_backspace(&buffer[0], &len);
	assert(len == 1 && buffer[1] == 0);

	len = 0;
	buffer[0] = 0;
	assert(field_text_paste(&buffer[0], &len, 8, "x\né\t😀") == 3);
	assert(len == 7);
	assert(field_text_paste(&buffer[0], &len, 8, "z") == 1);
	assert(len == 8);
	assert(field_text_paste(&buffer[0], &len, 8, "z") == 0);

	char[5] small = { 0, 0, 0, 0, 0 };
	int small_len = 0;
	assert(field_text_paste(&small[0], &small_len, 3, "abé") == 2);
	assert(small_len == 2 && small[2] == 0);

	char[6] sentinel = { 'a', 'b', 'c', 'd', 'X', 'Y' };
	int sentinel_len = 0;
	assert(field_text_append(&sentinel[0], &sentinel_len, 4, '1'));
	assert(field_text_append(&sentinel[0], &sentinel_len, 4, '2'));
	assert(field_text_append(&sentinel[0], &sentinel_len, 4, '3'));
	assert(field_text_append(&sentinel[0], &sentinel_len, 4, '4'));
	assert(sentinel_len == 4);
	assert(sentinel[4] == 0 && sentinel[5] == 'Y');
	assert(!field_text_append(&sentinel[0], &sentinel_len, 4, '5'));
	assert(sentinel_len == 4 && sentinel[4] == 0 && sentinel[5] == 'Y');

	char[6] trunc = { 'a', 'b', 0, 0, 'P', 'Q' };
	int trunc_len = 2;
	assert(field_text_paste(&trunc[0], &trunc_len, 3, "😀a") == 0);
	assert(trunc_len == 2 && trunc[0] == 'a' && trunc[1] == 'b' && trunc[2] == 0);
	assert(trunc[3] == 0 && trunc[4] == 'P' && trunc[5] == 'Q');
	assert(field_text_paste(&trunc[0], &trunc_len, 3, "é") == 0);
	assert(trunc_len == 2);
	assert(field_text_paste(&trunc[0], &trunc_len, 3, "c") == 1);
	assert(trunc_len == 3 && trunc[2] == 'c' && trunc[3] == 0);
	assert(trunc[4] == 'P' && trunc[5] == 'Q');

	char[8] prefix_buf = { 0, 0, 0, 0, 0, 0, 0, 0 };
	int prefix_len     = 0;
	assert(field_text_paste(&prefix_buf[0], &prefix_len, 5, "aé😀z") == 2);
	assert(prefix_len == 3);
	assert(((String)prefix_buf[0:prefix_len]).compare_to("aé") == 0);
	assert(prefix_buf[prefix_len] == 0);
	assert(prefix_buf[4] == 0);

	assert(utf8_prefix_len("", 4) == 0);
	assert(utf8_prefix_len("abc", 2) == 2);
	assert(utf8_prefix_len("é", 0) == 0);
	assert(utf8_prefix_len("é", 1) == 0);
	assert(utf8_prefix_len("é", 2) == 2);
	assert(utf8_prefix_len("aé", 2) == 1);
	assert(utf8_prefix_len("aé", 3) == 3);
	assert(utf8_prefix_len("a😀", 3) == 1);
	assert(utf8_prefix_len("a😀", 5) == 5);
}