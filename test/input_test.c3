module yun::input @test;

import raylib6::rl;
import std::math;

fn void test_repeat_state()
{
	RepeatState state;
	state.start(1, 10.0);
	assert(state.dir == 1);
	assert(state.tick(1, 10.1) == 0);
	assert(state.tick(1, 10.29) == 0);
	assert(state.tick(1, 10.31) == 1);
	assert(state.tick(1, 10.35) == 0);
	assert(state.tick(1, 10.40) == 1);

	assert(state.tick(2, 10.5) == 0);
	assert(state.tick(2, 10.81) == 2);

	state.reset();
	assert(state.dir == 0);
	assert(state.tick(1, 20.0) == 0);
	assert(state.tick(1, 20.31) == 1);

	state.start(1, 30.0);
	assert(state.tick(1, 30.29) == 0);
	state.reset();
}

fn void test_word_class()
{
	assert(word_class(' ') == WordClass.SPACE);
	assert(word_class('\t') == WordClass.SPACE);
	assert(word_class('a') == WordClass.WORD);
	assert(word_class('Z') == WordClass.WORD);
	assert(word_class('0') == WordClass.WORD);
	assert(word_class('_') == WordClass.WORD);
	assert(word_class('(') == WordClass.PUNCT);
	assert(word_class((char)0xC3) == WordClass.WORD);
}
fn void test_input_event_validation_and_apply()
{
	String error         = "";
	InputEvent key_event = { .kind = InputEventKind.KEY_DOWN, .key = rl::RLKeyboardKey.A };
	assert(input_event_validate(key_event, &error));

	InputEvent invalid_key = { .kind = InputEventKind.KEY_DOWN, .key = rl::RLKeyboardKey.NONE };
	assert(!input_event_validate(invalid_key, &error));
	assert(error.len > 0);

	InputEvent invalid_mods = { .kind = InputEventKind.KEY_DOWN, .key = rl::RLKeyboardKey.A, .mods = 99 };
	assert(!input_event_validate(invalid_mods, &error));

	float infinity          = bitcast((uint)0x7f800000, float);
	InputEvent invalid_move = { .kind = InputEventKind.MOUSE_MOVE, .x = 1.0f, .y = infinity };
	assert(!input_event_validate(invalid_move, &error));

	InputEvent invalid_text = { .kind = InputEventKind.TEXT, .codepoint = 0 };
	assert(!input_event_validate(invalid_text, &error));

	InputState state;
	state.reset();
	assert(input_event_apply(&state, key_event));
	assert(state.keys_down[(int)rl::RLKeyboardKey.A]);
	InputEvent mod_event = {
		.kind = InputEventKind.KEY_DOWN,
		.key = rl::RLKeyboardKey.LEFT_SHIFT,
		.mods = INPUT_MOD_SHIFT,
	};
	assert(input_event_apply(&state, mod_event));
	assert((state.mods & INPUT_MOD_SHIFT) != 0);
	InputEvent move_event = { .kind = InputEventKind.MOUSE_MOVE, .x = 12.5f, .y = -4.0f };
	assert(input_event_apply(&state, move_event));
	assert(state.mouse_x == 12.5f && state.mouse_y == -4.0f);
	InputEvent wheel_event = { .kind = InputEventKind.WHEEL, .x = 0.0f, .y = 2.0f };
	assert(input_event_apply(&state, wheel_event));
	assert(state.wheel_y == 2.0f);
	InputEvent text_event = { .kind = InputEventKind.TEXT, .codepoint = 'x' };
	assert(input_event_apply(&state, text_event));
	assert(state.text_count == 1 && state.text[0] == 'x');
	InputEvent mouse_event = { .kind = InputEventKind.MOUSE_DOWN, .button = rl::RLMouseButton.LEFT };
	assert(input_event_apply(&state, mouse_event));
	assert(state.mouse_down[(int)rl::RLMouseButton.LEFT]);
	InputEvent key_up = { .kind = InputEventKind.KEY_UP, .key = rl::RLKeyboardKey.A };
	assert(input_event_apply(&state, key_up));
	assert(!state.keys_down[(int)rl::RLKeyboardKey.A]);
	assert(!input_event_apply(&state, invalid_key));
}

fn void test_input_snapshot_edges_and_validation()
{
	InputState previous;
	previous.reset();
	InputState current;
	current.reset();
	assert(current.set_key(rl::RLKeyboardKey.LEFT_CONTROL, true));
	assert(current.set_key(rl::RLKeyboardKey.A, true));
	assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
	assert(current.move_mouse(10.0f, 20.0f));
	assert(current.add_wheel(0.0f, 1.5f));
	assert(current.push_text_utf8("hi"));

	InputSnapshot snapshot = input_snapshot_from_state(&current, &previous);
	String error           = "";
	assert(input_snapshot_validate(&snapshot, &error));
	int a_index     = (int)rl::RLKeyboardKey.A;
	int ctrl_index  = (int)rl::RLKeyboardKey.LEFT_CONTROL;
	int left_button = (int)rl::RLMouseButton.LEFT;
	assert(snapshot.keys_down[a_index]);
	assert(snapshot.keys_pressed[a_index]);
	assert(!snapshot.keys_released[a_index]);
	assert(snapshot.keys_down[ctrl_index]);
	assert(snapshot.mods == INPUT_MOD_CTRL);
	assert(snapshot.mouse_pressed[left_button]);
	assert(snapshot.mouse_x == 10.0f && snapshot.mouse_y == 20.0f);
	assert(snapshot.mouse_dx == 10.0f && snapshot.mouse_dy == 20.0f);
	assert(snapshot.wheel_y == 1.5f);
	assert(snapshot.text_count == 2 && snapshot.text[0] == 'h' && snapshot.text[1] == 'i');

	current.copy_held(&previous);
	current.wheel_x = 0.0f;
	current.wheel_y = 0.0f;
	current.text_count = 0;
	InputSnapshot held = input_snapshot_from_state(&current, &previous);
	assert(held.keys_down[a_index] && !held.keys_pressed[a_index]);
	assert(held.mouse_down[left_button] && !held.mouse_pressed[left_button]);
	assert(held.mouse_dx == 0.0f && held.mouse_dy == 0.0f);
	assert(held.wheel_y == 0.0f && held.text_count == 0);
	assert(input_snapshot_validate(&held, &error));

	assert(current.set_key(rl::RLKeyboardKey.A, false));
	InputSnapshot released = input_snapshot_from_state(&current, &previous);
	assert(!released.keys_down[a_index]);
	assert(released.keys_released[a_index]);
	assert(!released.keys_pressed[a_index]);
	assert(input_snapshot_validate(&released, &error));

	InputSnapshot bad = { };
	bad.keys_pressed[a_index] = true;
	assert(!input_snapshot_validate(&bad, &error));
	assert(error.len > 0);
	bad = held;
	bad.mods = 99;
	assert(!input_snapshot_validate(&bad, &error));
	bad = held;
	bad.mouse_x = bitcast((uint)0x7f800000, float);
	assert(!input_snapshot_validate(&bad, &error));
	bad = held;
	bad.wheel_y = bitcast((uint)0x7fc00000, float);
	assert(!input_snapshot_validate(&bad, &error));
	bad = held;
	bad.text_count = INPUT_TEXT_CAPACITY + 1;
	assert(!input_snapshot_validate(&bad, &error));
	bad = held;
	bad.mouse_released[left_button] = true;
	assert(!input_snapshot_validate(&bad, &error));
}

fn void test_input_text_utf8_and_validation()
{
	InputState state;
	state.reset();
	assert(input_text_validate("hello", null));
	assert(input_text_validate("", null));
	assert(!input_codepoint_valid(0));
	assert(!input_codepoint_valid(0xD800));
	assert(!input_codepoint_valid(0x110000));
	assert(input_codepoint_valid(0x10FFFF));
	assert(state.push_text_utf8("hé"));
	assert(state.text_count == 2);
	assert(state.text[1] == 0xE9);
	assert(!state.push_text_codepoint(0));
	assert(!state.push_text_codepoint(0xDFFF));
	char[1] bad_bytes = { (char)0xFF };
	String bad        = (String)bad_bytes[0:1];
	assert(!input_text_validate(bad, null));
	assert(!state.push_text_utf8(bad));
	int count = 0;
	assert(input_text_validate("hé", &count));
	assert(count == 2);
}

fn void test_virtual_clock_fixed_dt()
{
	VirtualClock clock;
	clock.init(INPUT_FIXED_DT);
	assert(clock.frame == 0);
	assert(clock.now == 0.0);
	double first = clock.tick();
	assert(clock.frame == 1);
	assert(math::is_approx((float)first, INPUT_FIXED_DT, 0.000001f));
	double second = clock.tick();
	assert(clock.frame == 2);
	assert(math::is_approx((float)second, INPUT_FIXED_DT * 2.0f, 0.000001f));

	VirtualClock custom;
	custom.init(0.25f);
	assert(custom.tick() == 0.25);
	assert(custom.tick() == 0.5);

	assert(input_fixed_dt_valid(INPUT_FIXED_DT));
	assert(input_fixed_dt_valid(1.0f));
	assert(!input_fixed_dt_valid(0.0f));
	assert(!input_fixed_dt_valid(-0.5f));
	assert(!input_fixed_dt_valid(1.5f));
	assert(!input_fixed_dt_valid(bitcast((uint)0x7f800000, float)));

	VirtualClock invalid;
	invalid.init(0.0f);
	assert(invalid.dt == INPUT_FIXED_DT);
	assert(math::is_approx((float)invalid.tick(), INPUT_FIXED_DT, 0.000001f));
}

fn void test_virtual_backend_queries()
{
	defer virtual_activate(false);
	InputState previous;
	previous.reset();
	InputState current;
	current.reset();
	assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
	assert(current.set_key(rl::RLKeyboardKey.A, true));
	assert(current.set_mouse_button(rl::RLMouseButton.RIGHT, true));
	assert(current.move_mouse(30.0f, 40.0f));
	assert(current.add_wheel(3.0f, 0.0f));
	assert(current.push_text_utf8("ok"));
	InputSnapshot snapshot = input_snapshot_from_state(&current, &previous);
	virtual_begin_frame(snapshot);
	assert(virtual_active());
	assert(key_down(rl::RLKeyboardKey.A));
	assert(key_pressed(rl::RLKeyboardKey.A));
	assert(!key_released(rl::RLKeyboardKey.A));
	assert(key_pressed_repeat(rl::RLKeyboardKey.A));
	RLVector2 mouse = mouse_position();
	assert(mouse[0] == 30.0f && mouse[1] == 40.0f);
	RLVector2 delta = mouse_delta();
	assert(delta[0] == 30.0f && delta[1] == 40.0f);
	assert(mouse_button_down(rl::RLMouseButton.RIGHT));
	assert(mouse_button_pressed(rl::RLMouseButton.RIGHT));
	assert(!mouse_button_released(rl::RLMouseButton.RIGHT));
	assert(mouse_wheel_move() == 3.0f);
	assert(window_focused());
	assert(char_pressed() == 'o');
	assert(char_pressed() == 'k');
	assert(char_pressed() == 0);
	assert(key_pressed_queue() == rl::RLKeyboardKey.A);
	assert(key_pressed_queue() == rl::RLKeyboardKey.LEFT_SHIFT);
	assert(key_pressed_queue() == rl::RLKeyboardKey.NONE);
	virtual_activate(false);
	assert(!virtual_active());
}

fn void test_virtual_parked_frame_and_clipboard_mock()
{
	defer clipboard_reset();
	defer virtual_activate(false);
	virtual_begin_frame_parked();
	assert(virtual_active());
	assert(window_focused());
	RLVector2 mouse = mouse_position();
	assert(mouse[0] == -4096.0f && mouse[1] == -4096.0f);
	assert(!mouse_button_down(rl::RLMouseButton.LEFT));
	assert(char_pressed() == 0);

	clipboard_mock_set(true);
	clipboard_reset();
	assert(!clipboard_mocked() && clipboard_empty());
	clipboard_mock_set(true);
	clipboard_set("alpha");
	assert(clipboard_mocked() && clipboard_view().compare_to("alpha") == 0);
	assert(clipboard_equals("alpha"));
	@pool()
	{
		String copied = clipboard_get(tmem);
		assert(copied.compare_to("alpha") == 0);
	};
	clipboard_clear();
	assert(clipboard_mocked() && clipboard_empty());
	clipboard_set("stale");
	clipboard_apply_system(false, "");
	assert(clipboard_empty());
	clipboard_apply_system(true, "fresh");
	assert(clipboard_view().compare_to("fresh") == 0);
	clipboard_reset();
	assert(!clipboard_mocked() && clipboard_empty());

	virtual_activate(false);
	clipboard_host_test_set(true, true, true, "host");
	assert(clipboard_host_authoritative());
	assert(clipboard_view().compare_to("host") == 0);
	clipboard_set("mirror");
	assert(clipboard_mocked() == false);
	assert(clipboard_host_authoritative());
	clipboard_host_test_set(true, true, false, "");
	@pool()
	{
		String copied = clipboard_get(tmem);
		assert(copied.len == 0);
	};
	assert(clipboard_empty());
	clipboard_host_test_set(true, true, true, "");
	assert(clipboard_view().len == 0);
	clipboard_host_test_set(true, true, true, "host2");
	clipboard_set("mirror2");
	assert(clipboard_view().compare_to("host2") == 0);
	clipboard_host_test_set(true, true, false, "");
	@pool()
	{
		assert(clipboard_get(tmem).len == 0);
	};
	clipboard_mock_set(true);
	clipboard_set("mock");
	assert(clipboard_view().compare_to("mock") == 0);
	clipboard_host_test_set(true, true, true, "host3");
	assert(clipboard_view().compare_to("mock") == 0);
	clipboard_reset();
	assert(!clipboard_mocked() && !clipboard_host_authoritative());
}