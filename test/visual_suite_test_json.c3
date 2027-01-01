module yun;

import std::collections::object;
import yun::skin;
import yun::test_support;

fn VisualSnapshot visual_snapshot_test_fixture()
{
	VisualSnapshot snap = {
		.name = "state \"quoted\" \\ line\n",
		.index = 4,
		.ui_mode = "move",
		.camera_mode = "free",
		.topbar_position = "left",
		.theme = "yun_dark",
		.cards = 9,
		.folders = 1,
		.selected = 2,
		.selected_count = 3,
		.focused = 1,
		.selected_name = "src/a.c3",
		.focused_name = "src/b.c3",
		.zoom = 1.25f,
		.ui_scale = 1.25f,
		.reduced_motion = true,
		.card_layout = "deck",
		.cards_open = 7,
		.cards_closed = 2,
		.card_style = "paper",
		.closed_height = 112.0f,
		.arrows_mode = "all on top",
		.grid_style = "dots",
		.grid_line_width = 2.5f,
		.grid_dot_radius = 3.0f,
		.grid_cross_size = 4.0f,
		.minimap_zoom_threshold = 0.0f,
		.minimap_visible = true,
		.focus_active = true,
		.focus_card = 1,
		.focus_card_name = "src/b.c3",
		.settings_open = true,
		.connections_open = false,
		.source_control_open = false,
		.console_open = false,
		.problems_open = false,
		.search_open = false,
		.symbols_open = false,
		.palette_open = false,
		.browser_open = false,
		.image_picker_open = false,
		.vim_command_open = false,
		.context_menu_open = true,
		.ai_panel_open = true,
		.ai_panel_focused = true,
		.ai_sessions = 2,
		.ai_active_session = 1,
		.ai_entries = 4,
		.ai_streaming = true,
		.ai_permissions = 1,
		.ai_proposals = 2,
		.ai_diff_open = true,
		.ai_slash_open = true,
		.ai_chooser_open = false,
		.ai_context_menu_open = true,
		.ai_renaming = false,
		.ai_model = "opencode-go/deepseek-v4.1-flash",
		.ai_variant = "high",
		.notifications = 2,
		.focused_dirty = true,
		.findbar_open = true,
		.find_query = "find \"q\"",
		.find_replace = "rep \\",
		.find_replace_field = true,
		.find_current = 2,
		.find_total = 5,
		.find_capped = true,
		.skin_image_scope = "all",
		.skin_app_image = true,
		.skin_card_image = false,
		.skin_card_opacity = skin::SURFACE_IMAGE_OPACITY,
		.skin_card_fps = skin::SURFACE_IMAGE_FPS,
		.skin_app_opacity = 0.5f,
		.skin_app_fps = 30.0f,
		.focused_widget = "palette",
		.hovered_widget = "palette.row.1",
		.pressed_widget = "none",
		.captured_widget = "canvas.card.0",
		.press_origin_widget = "palette",
		.pointer_valid = true,
		.pointer_x = 320.0f,
		.pointer_y = 140.0f,
		.pointer_consumed = true,
		.focus_scope_active = true,
		.clip_active = true,
		.clip_x = 10.0f,
		.clip_y = 20.0f,
		.clip_width = 300.0f,
		.clip_height = 200.0f,
		.layer_depth = 2,
		.target_count = 4,
		.selection_anchor = 2,
		.selection_cursor = 7,
		.selection_start = 2,
		.selection_end = 7,
		.palette_scroll = 3,
		.palette_selected = 5,
		.menu_selected = 2,
		.menu_selected_enabled = false,
		.settings_scroll = 48,
		.settings_selected = 6,
		.clipboard = "copied text",
		.last_notification = "Error: sample",
	};
	String selection = "hello";
	for (usz i = 0; i < selection.len; i++) snap.selection_text[i] = selection[i];
	snap.selection_text_len = (int)selection.len;
	snap.surface_images[(int)skin::SurfaceId.APP] = true;
	snap.surface_images[(int)skin::SurfaceId.CARD_EDITOR] = true;
	snap.surface_images[(int)skin::SurfaceId.CLOSED_CARD] = true;
	snap.surface_images[(int)skin::SurfaceId.FOCUS_BACKDROP] = true;
	String ghost = "\tio::printn(\"ghost\");";
	snap.ai_ghost_visible = true;
	for (usz i = 0; i < ghost.len; i++) snap.ai_ghost_text[i] = ghost[i];
	snap.ai_ghost_text_len = (int)ghost.len;
	snap.ai_ghost_cursor = 7;
	return snap;
}

fn bool visual_snapshot_check_basic_fields(Object* parsed)
{
	String? name = parsed.get_string("name");
	if (catch err = name)
	{
		test_support::fail("visual snapshot missing name");
		return false;
	}
	assert(name.compare_to("state \"quoted\" \\ line\n") == 0);
	String? ui_mode = parsed.get_string("ui_mode");
	if (catch err = ui_mode)
	{
		test_support::fail("visual snapshot missing ui_mode");
		return false;
	}
	assert(ui_mode.compare_to("move") == 0);
	String? camera_mode = parsed.get_string("camera_mode");
	if (catch err = camera_mode)
	{
		test_support::fail("visual snapshot missing camera_mode");
		return false;
	}
	assert(camera_mode.compare_to("free") == 0);
	String? topbar_position = parsed.get_string("topbar_position");
	if (catch err = topbar_position)
	{
		test_support::fail("visual snapshot missing topbar_position");
		return false;
	}
	assert(topbar_position.compare_to("left") == 0);
	String? theme = parsed.get_string("theme");
	if (catch err = theme)
	{
		test_support::fail("visual snapshot missing theme");
		return false;
	}
	assert(theme.compare_to("yun_dark") == 0);
	int? index          = parsed.get_int("index");
	int? cards          = parsed.get_int("cards");
	int? folders        = parsed.get_int("folders");
	int? selected       = parsed.get_int("selected");
	int? selected_count = parsed.get_int("selected_count");
	int? focused        = parsed.get_int("focused");
	if (catch err = index)
	{
		test_support::fail("visual snapshot missing index");
		return false;
	}
	if (catch err = cards)
	{
		test_support::fail("visual snapshot missing cards");
		return false;
	}
	if (catch err = folders)
	{
		test_support::fail("visual snapshot missing folders");
		return false;
	}
	if (catch err = selected)
	{
		test_support::fail("visual snapshot missing selected");
		return false;
	}
	if (catch err = selected_count)
	{
		test_support::fail("visual snapshot missing selected_count");
		return false;
	}
	if (catch err = focused)
	{
		test_support::fail("visual snapshot missing focused");
		return false;
	}
	assert(index == 4 && cards == 9 && folders == 1 && selected == 2 && selected_count == 3 && focused == 1);
	String? selected_name = parsed.get_string("selected_name");
	if (catch err = selected_name)
	{
		test_support::fail("visual snapshot missing selected_name");
		return false;
	}
	assert(selected_name.compare_to("src/a.c3") == 0);
	String? focused_name = parsed.get_string("focused_name");
	if (catch err = focused_name)
	{
		test_support::fail("visual snapshot missing focused_name");
		return false;
	}
	assert(focused_name.compare_to("src/b.c3") == 0);
	double? zoom = parsed.get_float("zoom");
	if (catch err = zoom)
	{
		test_support::fail("visual snapshot missing zoom");
		return false;
	}
	assert(zoom == 1.25);
	return true;
}

fn bool visual_snapshot_check_focus_and_overlays(Object* parsed)
{
	Object*? focus_opt = parsed.get("focus");
	if (catch err = focus_opt)
	{
		test_support::fail("visual snapshot missing focus");
		return false;
	}
	Object* focus           = focus_opt;
	bool? focus_active      = focus.get_bool("active");
	int? focus_card         = focus.get_int("card");
	String? focus_card_name = focus.get_string("card_name");
	if (catch err = focus_active)
	{
		test_support::fail("visual snapshot missing focus active flag");
		return false;
	}
	if (catch err = focus_card)
	{
		test_support::fail("visual snapshot missing focus card");
		return false;
	}
	if (catch err = focus_card_name)
	{
		test_support::fail("visual snapshot missing focus card name");
		return false;
	}
	assert(focus_active && focus_card == 1 && focus_card_name.compare_to("src/b.c3") == 0);
	Object*? overlays_opt = parsed.get("overlays");
	if (catch err = overlays_opt)
	{
		test_support::fail("visual snapshot missing overlays");
		return false;
	}
	Object* overlays   = overlays_opt;
	bool? settings     = overlays.get_bool("settings");
	bool? connections  = overlays.get_bool("connections");
	bool? palette      = overlays.get_bool("palette");
	bool? context_menu = overlays.get_bool("context_menu");
	bool? ai_overlay   = overlays.get_bool("ai_panel");
	int? notifications = overlays.get_int("notifications");
	if (catch err = settings)
	{
		test_support::fail("visual snapshot missing settings overlay");
		return false;
	}
	if (catch err = connections)
	{
		test_support::fail("visual snapshot missing connections overlay");
		return false;
	}
	if (catch err = palette)
	{
		test_support::fail("visual snapshot missing palette overlay");
		return false;
	}
	if (catch err = context_menu)
	{
		test_support::fail("visual snapshot missing context menu overlay");
		return false;
	}
	if (catch err = ai_overlay)
	{
		test_support::fail("visual snapshot missing ai_panel overlay");
		return false;
	}
	if (catch err = notifications)
	{
		test_support::fail("visual snapshot missing notifications count");
		return false;
	}
	assert(settings && !connections && !palette && context_menu && ai_overlay && notifications == 2);
	return true;
}

fn bool visual_snapshot_check_ai_panel(Object* parsed)
{
	Object*? ai_panel_opt = parsed.get("ai_panel");
	if (catch err = ai_panel_opt)
	{
		test_support::fail("visual snapshot missing ai_panel object");
		return false;
	}
	Object* ai_panel       = ai_panel_opt;
	bool? ai_open          = ai_panel.get_bool("open");
	bool? ai_focused       = ai_panel.get_bool("focused");
	int? ai_sessions       = ai_panel.get_int("sessions");
	int? ai_active_session = ai_panel.get_int("active_session");
	int? ai_entries        = ai_panel.get_int("entries");
	bool? ai_streaming     = ai_panel.get_bool("streaming");
	int? ai_permissions    = ai_panel.get_int("permissions");
	int? ai_proposals      = ai_panel.get_int("proposals");
	bool? ai_diff_preview  = ai_panel.get_bool("diff_preview");
	if (catch err = ai_open)
	{
		test_support::fail("visual snapshot missing ai_panel open");
		return false;
	}
	if (catch err = ai_focused)
	{
		test_support::fail("visual snapshot missing ai_panel focused");
		return false;
	}
	if (catch err = ai_sessions)
	{
		test_support::fail("visual snapshot missing ai_panel sessions");
		return false;
	}
	if (catch err = ai_active_session)
	{
		test_support::fail("visual snapshot missing ai_panel active_session");
		return false;
	}
	if (catch err = ai_entries)
	{
		test_support::fail("visual snapshot missing ai_panel entries");
		return false;
	}
	if (catch err = ai_streaming)
	{
		test_support::fail("visual snapshot missing ai_panel streaming");
		return false;
	}
	if (catch err = ai_permissions)
	{
		test_support::fail("visual snapshot missing ai_panel permissions");
		return false;
	}
	if (catch err = ai_proposals)
	{
		test_support::fail("visual snapshot missing ai_panel proposals");
		return false;
	}
	if (catch err = ai_diff_preview)
	{
		test_support::fail("visual snapshot missing ai_panel diff_preview");
		return false;
	}
	bool? ai_slash        = ai_panel.get_bool("slash_open");
	bool? ai_chooser      = ai_panel.get_bool("chooser_open");
	bool? ai_context_menu = ai_panel.get_bool("context_menu_open");
	bool? ai_renaming     = ai_panel.get_bool("renaming");
	String? ai_model      = ai_panel.get_string("model");
	String? ai_variant    = ai_panel.get_string("variant");
	if (catch err = ai_slash)
	{
		test_support::fail("visual snapshot missing ai_panel slash_open");
		return false;
	}
	if (catch err = ai_chooser)
	{
		test_support::fail("visual snapshot missing ai_panel chooser_open");
		return false;
	}
	if (catch err = ai_context_menu)
	{
		test_support::fail("visual snapshot missing ai_panel context_menu_open");
		return false;
	}
	if (catch err = ai_renaming)
	{
		test_support::fail("visual snapshot missing ai_panel renaming");
		return false;
	}
	if (catch err = ai_model)
	{
		test_support::fail("visual snapshot missing ai_panel model");
		return false;
	}
	if (catch err = ai_variant)
	{
		test_support::fail("visual snapshot missing ai_panel variant");
		return false;
	}
	assert(ai_open && ai_focused && ai_sessions == 2 && ai_active_session == 1 && ai_entries == 4);
	assert(ai_streaming && ai_permissions == 1 && ai_proposals == 2 && ai_diff_preview);
	assert(ai_slash && !ai_chooser && ai_context_menu && !ai_renaming);
	assert(ai_model.compare_to("opencode-go/deepseek-v4.1-flash") == 0 && ai_variant.compare_to("high") == 0);
	return true;
}