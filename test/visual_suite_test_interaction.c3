module yun;

import std::collections::object;
import yun::test_support;

fn bool visual_snapshot_check_interaction_fields(Object* parsed)
{
	double? ui_scale     = parsed.get_float("ui_scale");
	bool? reduced_motion = parsed.get_bool("reduced_motion");
	if (catch err = ui_scale)
	{
		test_support::fail("visual snapshot missing ui_scale");
		return false;
	}
	if (catch err = reduced_motion)
	{
		test_support::fail("visual snapshot missing reduced_motion");
		return false;
	}
	assert(ui_scale == 1.25 && reduced_motion);
	Object*? interaction_opt = parsed.get("interaction");
	if (catch err = interaction_opt)
	{
		test_support::fail("visual snapshot missing interaction object");
		return false;
	}
	Object* interaction  = interaction_opt;
	bool? pointer_valid  = interaction.get_bool("pointer_valid");
	double? pointer_x    = interaction.get_float("pointer_x");
	double? pointer_y    = interaction.get_float("pointer_y");
	String? focused      = interaction.get_string("focused_widget");
	String? hovered      = interaction.get_string("hovered_widget");
	String? pressed      = interaction.get_string("pressed_widget");
	String? captured     = interaction.get_string("captured_widget");
	String? press_origin = interaction.get_string("press_origin_widget");
	bool? consumed       = interaction.get_bool("pointer_consumed");
	bool? focus_scope    = interaction.get_bool("focus_scope");
	bool? clip_active    = interaction.get_bool("clip_active");
	double? clip_width   = interaction.get_float("clip_width");
	int? layer_depth     = interaction.get_int("layer_depth");
	int? target_count    = interaction.get_int("target_count");
	if (catch err = pointer_valid)
	{
		test_support::fail("interaction missing pointer_valid");
		return false;
	}
	if (catch err = pointer_x)
	{
		test_support::fail("interaction missing pointer_x");
		return false;
	}
	if (catch err = pointer_y)
	{
		test_support::fail("interaction missing pointer_y");
		return false;
	}
	if (catch err = focused)
	{
		test_support::fail("interaction missing focused_widget");
		return false;
	}
	if (catch err = hovered)
	{
		test_support::fail("interaction missing hovered_widget");
		return false;
	}
	if (catch err = pressed)
	{
		test_support::fail("interaction missing pressed_widget");
		return false;
	}
	if (catch err = captured)
	{
		test_support::fail("interaction missing captured_widget");
		return false;
	}
	if (catch err = press_origin)
	{
		test_support::fail("interaction missing press_origin_widget");
		return false;
	}
	if (catch err = consumed)
	{
		test_support::fail("interaction missing pointer_consumed");
		return false;
	}
	if (catch err = focus_scope)
	{
		test_support::fail("interaction missing focus_scope");
		return false;
	}
	if (catch err = clip_active)
	{
		test_support::fail("interaction missing clip_active");
		return false;
	}
	if (catch err = clip_width)
	{
		test_support::fail("interaction missing clip_width");
		return false;
	}
	if (catch err = layer_depth)
	{
		test_support::fail("interaction missing layer_depth");
		return false;
	}
	if (catch err = target_count)
	{
		test_support::fail("interaction missing target_count");
		return false;
	}
	assert(pointer_valid && pointer_x == 320.0 && pointer_y == 140.0);
	assert(focused.compare_to("palette") == 0 && hovered.compare_to("palette.row.1") == 0);
	assert(pressed.compare_to("none") == 0 && captured.compare_to("canvas.card.0") == 0);
	assert(press_origin.compare_to("palette") == 0);
	assert(consumed && focus_scope && clip_active && clip_width == 300.0);
	assert(layer_depth == 2 && target_count == 4);
	Object*? selection_opt = parsed.get("selection");
	if (catch err = selection_opt)
	{
		test_support::fail("visual snapshot missing selection object");
		return false;
	}
	Object* selection      = selection_opt;
	int? anchor            = selection.get_int("anchor");
	int? cursor            = selection.get_int("cursor");
	int? start             = selection.get_int("start");
	int? end               = selection.get_int("end");
	String? selection_text = selection.get_string("text");
	if (catch err = anchor)
	{
		test_support::fail("selection missing anchor");
		return false;
	}
	if (catch err = cursor)
	{
		test_support::fail("selection missing cursor");
		return false;
	}
	if (catch err = start)
	{
		test_support::fail("selection missing start");
		return false;
	}
	if (catch err = end)
	{
		test_support::fail("selection missing end");
		return false;
	}
	if (catch err = selection_text)
	{
		test_support::fail("selection missing text");
		return false;
	}
	assert(anchor == 2 && cursor == 7 && start == 2 && end == 7);
	assert(selection_text.compare_to("hello") == 0);
	Object*? scroll_opt = parsed.get("scroll");
	if (catch err = scroll_opt)
	{
		test_support::fail("visual snapshot missing scroll object");
		return false;
	}
	Object* scroll         = scroll_opt;
	int? palette_scroll    = scroll.get_int("palette");
	int? palette_selected  = scroll.get_int("palette_selected");
	int? menu_selected     = scroll.get_int("menu_selected");
	bool? menu_enabled     = scroll.get_bool("menu_selected_enabled");
	int? settings_px       = scroll.get_int("settings_px");
	int? settings_selected = scroll.get_int("settings_selected");
	if (catch err = palette_scroll)
	{
		test_support::fail("scroll missing palette");
		return false;
	}
	if (catch err = palette_selected)
	{
		test_support::fail("scroll missing palette_selected");
		return false;
	}
	if (catch err = menu_selected)
	{
		test_support::fail("scroll missing menu_selected");
		return false;
	}
	if (catch err = menu_enabled)
	{
		test_support::fail("scroll missing menu_selected_enabled");
		return false;
	}
	if (catch err = settings_px)
	{
		test_support::fail("scroll missing settings_px");
		return false;
	}
	if (catch err = settings_selected)
	{
		test_support::fail("scroll missing settings_selected");
		return false;
	}
	assert(palette_scroll == 3 && palette_selected == 5);
	assert(menu_selected == 2 && !menu_enabled);
	assert(settings_px == 48 && settings_selected == 6);
	String? clipboard         = parsed.get_string("clipboard");
	String? last_notification = parsed.get_string("last_notification");
	if (catch err = clipboard)
	{
		test_support::fail("visual snapshot missing clipboard");
		return false;
	}
	if (catch err = last_notification)
	{
		test_support::fail("visual snapshot missing last_notification");
		return false;
	}
	assert(clipboard.compare_to("copied text") == 0);
	assert(last_notification.compare_to("Error: sample") == 0);
	return true;
}