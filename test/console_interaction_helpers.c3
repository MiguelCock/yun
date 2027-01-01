module yun::console_interaction_helpers;

import raylib6::rl;
import yun::editor;
import yun::ui;

fn EditorMetrics console_metrics()
{
	return {
		.char_width = 8.0f,
		.line_height = 16.0f,
		.padding_x = 8.0f,
		.padding_y = 8.0f,
		.font_size = 16.0f,
	};
}

fn ui::InteractionInput console_press_at(float x, float y, double now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, true, false);
	return input;
}

fn ui::InteractionInput console_hold_at(float x, float y, double now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, true, false, false);
	return input;
}

fn ui::InteractionInput console_release_at(float x, float y, double now)
{
	ui::InteractionInput input = ui::interaction_input({ x, y }, now);
	input.set_button(rl::RLMouseButton.LEFT, false, false, true);
	return input;
}

fn bool console_consumed_in_layer(uint layer, int order)
{
	ui::interaction_push_layer(ui::interaction_widget_id(layer, 99000), order);
	bool result = ui::interaction_pointer_consumed();
	ui::interaction_pop_layer();
	return result;
}