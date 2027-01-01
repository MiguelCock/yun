module yun::ui_test_helpers;

import raylib6::rl;
import std::math::vector;
import yun::input;
import yun::ui;

fn float fixed_measure(void* ctx, String text, float size, bool bold)
{
	(void)bold;
	float scale = ctx != null ? *(float*)ctx : 1.0f;
	return (float)text.utf8_codepoints() * size * 0.6f * scale;
}

fn ui::SelectableTextMetrics fixed_metrics(float* scale = null)
{
	return {
		.ctx = scale,
		.measure = &fixed_measure,
	};
}

fn ui::SelectableTextStyle test_style(float size = 10.0f)
{
	return {
		.fg = { 255, 255, 255, 255 },
		.size = size,
	};
}

fn ui::SelectableTextRun[] single_run(ui::SelectableTextRun* run, String text, ui::SelectableTextStyle style)
{
	*run = { .text = text, .style = style };
	return run[0:1];
}

fn void build_text_layout(ui::SelectableTextLayout* layout, String text, float max_width = 100000.0f, bool wrap = true)
{
	ui::selectable_text_layout_init(layout, tmem, fixed_metrics(), max_width, 10.0f, 1.25f, 0.0f, wrap);
	ui::SelectableTextRun[1] runs = {
		{ .text = text, .style = test_style(10.0f) },
	};
	ui::selectable_text_layout_build_runs(layout, runs[0:1]);
}

fn ui::InteractionInput pointer_frame(
	Vec2 pointer,
	bool down,
	bool pressed,
	bool released,
	double now,
	bool shift = false
)
{
	ui::InteractionInput input = ui::interaction_input(pointer, now);
	input.set_button(rl::RLMouseButton.LEFT, down, pressed, released);
	input.shift_down = shift;
	return input;
}

fn void virtual_mouse_frame(
	input::InputState* previous,
	input::InputState* current,
	float x,
	float y,
	bool down,
	double now,
	bool shift = false
)
{
	current.reset();
	assert(current.move_mouse(x, y));
	if (down) assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
	if (shift) assert(current.set_key(rl::RLKeyboardKey.LEFT_SHIFT, true));
	input::InputSnapshot snapshot = input::input_snapshot_from_state(current, previous);
	*previous = *current;
	input::virtual_begin_frame(snapshot);
	ui::interaction_begin_frame_from_input(now);
}