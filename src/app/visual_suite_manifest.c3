module yun;

import std::core::dstring;
import yun::skin;
import yun::text;

struct VisualSnapshot
{
	String name;
	int index;
	String ui_mode;
	String camera_mode;
	String topbar_position;
	String theme;
	float ui_scale;
	bool reduced_motion;
	int cards;
	int folders;
	int selected;
	int selected_count;
	int focused;
	String selected_name;
	String focused_name;
	float zoom;
	String card_layout;
	int cards_open;
	int cards_closed;
	String card_style;
	float closed_height;
	String arrows_mode;
	String grid_style;
	float grid_line_width;
	float grid_dot_radius;
	float grid_cross_size;
	float minimap_zoom_threshold;
	bool minimap_visible;
	bool focus_active;
	int focus_card;
	String focus_card_name;
	bool settings_open;
	bool connections_open;
	bool source_control_open;
	bool console_open;
	bool problems_open;
	bool search_open;
	bool symbols_open;
	bool palette_open;
	bool browser_open;
	bool image_picker_open;
	bool vim_command_open;
	bool context_menu_open;
	bool ai_panel_open;
	bool ai_panel_focused;
	int ai_sessions;
	int ai_active_session;
	int ai_entries;
	bool ai_streaming;
	int ai_permissions;
	int ai_proposals;
	bool ai_diff_open;
	bool ai_slash_open;
	bool ai_chooser_open;
	bool ai_context_menu_open;
	bool ai_renaming;
	String ai_model;
	String ai_variant;
	String ai_mode;
	int notifications;
	bool focused_dirty;
	bool findbar_open;
	String find_query;
	String find_replace;
	bool find_replace_field;
	int find_current;
	int find_total;
	bool find_capped;
	bool has_focused_buffer;
	PieceTable* focused_buffer;
	String skin_image_scope;
	bool skin_app_image;
	bool skin_card_image;
	float skin_card_opacity;
	float skin_card_fps;
	float skin_app_opacity;
	float skin_app_fps;
	bool[skin::SurfaceId.COUNT] surface_images;
	String vim_mode;
	int vim_cursor;
	char[256] vim_text;
	int vim_text_len;
	bool vim_bar_visible;
	char[32] vim_bar_mode;
	int vim_bar_mode_len;
	char[256] vim_bar_pending;
	int vim_bar_pending_len;
	char[256] vim_bar_prompt;
	int vim_bar_prompt_len;
	char[256] vim_bar_message;
	int vim_bar_message_len;
	bool ai_ghost_visible;
	char[256] ai_ghost_text;
	int ai_ghost_text_len;
	int ai_ghost_cursor;
	bool explorer_open;
	int colored_cards;
	int colored_folders;
	int folded_ranges;
	bool update_notice_visible;
	String update_notice_version;
	String focused_widget;
	String hovered_widget;
	String pressed_widget;
	String captured_widget;
	String press_origin_widget;
	bool pointer_valid;
	float pointer_x;
	float pointer_y;
	bool pointer_consumed;
	bool focus_scope_active;
	bool clip_active;
	float clip_x;
	float clip_y;
	float clip_width;
	float clip_height;
	int layer_depth;
	int target_count;
	int selection_anchor;
	int selection_cursor;
	int selection_start;
	int selection_end;
	char[256] selection_text;
	int selection_text_len;
	int palette_scroll;
	int palette_selected;
	int menu_selected;
	bool menu_selected_enabled;
	int settings_scroll;
	int settings_selected;
	String clipboard;
	String last_notification;
	bool glass_configured_nonoff;
	String glass_configured;
	String glass_effective;
	String glass_reason;
	bool glass_supported;
	bool glass_captured;
	int glass_frame_surfaces;
	int glass_max_surfaces;
	int glass_backdrop_width;
	int glass_backdrop_height;
	int glass_surface_texture_size;
	int glass_frame_captures;
	int glass_frames_with_glass;
	int glass_surfaces_drawn;
	int glass_fallbacks;
	int glass_budget_rejections;
	int glass_backdrop_uploads;
	int glass_backdrop_bytes;
	int glass_shader_loads;
	int glass_shader_failures;
}

fn String visual_join_path(Allocator allocator, String dir, String name)
{
	if (dir.len > 0 && (dir[^1] == '/' || dir[^1] == '\\')) return string::format(allocator, "%s%s", dir, name);
	return string::format(allocator, "%s/%s", dir, name);
}

fn String visual_shot_path(Allocator allocator, String dir, String name)
{
	return string::format(allocator, "%s.png", visual_join_path(allocator, dir, name));
}

fn void visual_json_string(DString* out, String s)
{
	out.append_char('"');
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		switch (c)
		{
			case '"':
				out.append_string("\\\"");
			case '\\':
				out.append_string("\\\\");
			case '\n':
				out.append_string("\\n");
			case '\r':
				out.append_string("\\r");
			case '\t':
				out.append_string("\\t");
			case '\b':
				out.append_string("\\b");
			case '\f':
				out.append_string("\\f");
			default:
				if ((int)c < 32)
				{
					(void)out.appendf("\\u%04x", (int)(int)c);
				}
				else
				{
					out.append_char(c);
				}
		}
	}
	out.append_char('"');
}

fn String visual_manifest_json(Allocator allocator)
{
	DString out;
	out.init(allocator, 2048);
	out.append_string("{\n");
	out.append_string("  \"version\": 1,\n");
	out.append_string("  \"suite\": \"yun-visual\",\n");
	(void)out.appendf("  \"window\": { \"width\": %d, \"height\": %d },\n", VISUAL_WINDOW_WIDTH, VISUAL_WINDOW_HEIGHT);
	(void)out.appendf("  \"dt\": %.9f,\n", (double)VISUAL_FRAME_DT);
	(void)out.appendf("  \"settle_frames\": %d,\n", VISUAL_SETTLE_FRAMES);
	out.append_string("  \"states\": [\n");
	for (usz i = 0; i < VISUAL_STATE_NAMES.len; i++)
	{
		String name = VISUAL_STATE_NAMES[i];
		out.append_string("    { \"name\": ");
		visual_json_string(&out, name);
		(void)out.appendf(
			", \"index\": %d, \"image\": \"%s.png\", \"snapshot\": \"snapshots/%s.json\" }",
			(int)i,
			name,
			name
		);
		if (i + 1 < VISUAL_STATE_NAMES.len) out.append_char(',');
		out.append_char('\n');
	}
	out.append_string("  ]\n}\n");
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn String visual_snapshot_json(Allocator allocator, VisualSnapshot* snap)
{
	DString out;
	out.init(allocator, 1024);
	out.append_string("{\n  \"name\": ");
	visual_json_string(&out, snap.name);
	(void)out.appendf(",\n  \"index\": %d", snap.index);
	out.append_string(",\n  \"ui_mode\": ");
	visual_json_string(&out, snap.ui_mode);
	out.append_string(",\n  \"camera_mode\": ");
	visual_json_string(&out, snap.camera_mode);
	out.append_string(",\n  \"topbar_position\": ");
	visual_json_string(&out, snap.topbar_position);
	out.append_string(",\n  \"theme\": ");
	visual_json_string(&out, snap.theme);
	(void)out.appendf(",\n  \"cards\": %d", snap.cards);
	(void)out.appendf(",\n  \"folders\": %d", snap.folders);
	(void)out.appendf(",\n  \"selected\": %d", snap.selected);
	(void)out.appendf(",\n  \"selected_count\": %d", snap.selected_count);
	(void)out.appendf(",\n  \"focused\": %d", snap.focused);
	out.append_string(",\n  \"selected_name\": ");
	visual_json_string(&out, snap.selected_name);
	out.append_string(",\n  \"focused_name\": ");
	visual_json_string(&out, snap.focused_name);
	(void)out.appendf(",\n  \"zoom\": %.3f", (double)snap.zoom);
	(void)out.appendf(",\n  \"ui_scale\": %.3f", (double)snap.ui_scale);
	(void)out.appendf(",\n  \"reduced_motion\": %s", snap.reduced_motion ? "true" : "false");
	out.append_string(",\n  \"focus\": {\n");
	(void)out.appendf("    \"active\": %s,\n", snap.focus_active ? "true" : "false");
	(void)out.appendf("    \"card\": %d,\n", snap.focus_card);
	out.append_string("    \"card_name\": ");
	visual_json_string(&out, snap.focus_card_name);
	out.append_string("\n  }");
	out.append_string(",\n  \"interaction\": {\n");
	(void)out.appendf("    \"pointer_valid\": %s,\n", snap.pointer_valid ? "true" : "false");
	(void)out.appendf("    \"pointer_x\": %.3f,\n", (double)snap.pointer_x);
	(void)out.appendf("    \"pointer_y\": %.3f,\n", (double)snap.pointer_y);
	out.append_string("    \"focused_widget\": ");
	visual_json_string(&out, snap.focused_widget);
	out.append_string(",\n    \"hovered_widget\": ");
	visual_json_string(&out, snap.hovered_widget);
	out.append_string(",\n    \"pressed_widget\": ");
	visual_json_string(&out, snap.pressed_widget);
	out.append_string(",\n    \"captured_widget\": ");
	visual_json_string(&out, snap.captured_widget);
	out.append_string(",\n    \"press_origin_widget\": ");
	visual_json_string(&out, snap.press_origin_widget);
	(void)out.appendf(",\n    \"pointer_consumed\": %s,\n", snap.pointer_consumed ? "true" : "false");
	(void)out.appendf("    \"focus_scope\": %s,\n", snap.focus_scope_active ? "true" : "false");
	(void)out.appendf("    \"clip_active\": %s,\n", snap.clip_active ? "true" : "false");
	(void)out.appendf("    \"clip_x\": %.3f,\n", (double)snap.clip_x);
	(void)out.appendf("    \"clip_y\": %.3f,\n", (double)snap.clip_y);
	(void)out.appendf("    \"clip_width\": %.3f,\n", (double)snap.clip_width);
	(void)out.appendf("    \"clip_height\": %.3f,\n", (double)snap.clip_height);
	(void)out.appendf("    \"layer_depth\": %d,\n", snap.layer_depth);
	(void)out.appendf("    \"target_count\": %d\n  }", snap.target_count);
	out.append_string(",\n  \"selection\": {\n");
	(void)out.appendf("    \"anchor\": %d,\n", snap.selection_anchor);
	(void)out.appendf("    \"cursor\": %d,\n", snap.selection_cursor);
	(void)out.appendf("    \"start\": %d,\n", snap.selection_start);
	(void)out.appendf("    \"end\": %d,\n", snap.selection_end);
	out.append_string("    \"text\": ");
	visual_json_string(&out, (String)snap.selection_text[0:(usz)snap.selection_text_len]);
	out.append_string("\n  }");
	out.append_string(",\n  \"scroll\": {\n");
	(void)out.appendf("    \"palette\": %d,\n", snap.palette_scroll);
	(void)out.appendf("    \"palette_selected\": %d,\n", snap.palette_selected);
	(void)out.appendf("    \"menu_selected\": %d,\n", snap.menu_selected);
	(void)out.appendf("    \"menu_selected_enabled\": %s,\n", snap.menu_selected_enabled ? "true" : "false");
	(void)out.appendf("    \"settings_px\": %d,\n", snap.settings_scroll);
	(void)out.appendf("    \"settings_selected\": %d\n  }", snap.settings_selected);
	out.append_string(",\n  \"clipboard\": ");
	visual_json_string(&out, snap.clipboard);
	out.append_string(",\n  \"last_notification\": ");
	visual_json_string(&out, snap.last_notification);
	out.append_string(",\n  \"layout\": {\n");
	out.append_string("    \"card_layout\": ");
	visual_json_string(&out, snap.card_layout);
	(void)out.appendf(",\n    \"cards_open\": %d", snap.cards_open);
	(void)out.appendf(",\n    \"cards_closed\": %d", snap.cards_closed);
	out.append_string(",\n    \"card_style\": ");
	visual_json_string(&out, snap.card_style);
	(void)out.appendf(",\n    \"closed_height\": %.3f\n  }", (double)snap.closed_height);
	out.append_string(",\n  \"arrows\": {\n    \"mode\": ");
	visual_json_string(&out, snap.arrows_mode);
	out.append_string("\n  },\n  \"grid\": {\n    \"style\": ");
	visual_json_string(&out, snap.grid_style);
	(void)out.appendf(",\n    \"line_width\": %.3f", (double)snap.grid_line_width);
	(void)out.appendf(",\n    \"dot_radius\": %.3f", (double)snap.grid_dot_radius);
	(void)out.appendf(",\n    \"cross_size\": %.3f\n  }", (double)snap.grid_cross_size);
	(void)out.appendf(",\n  \"minimap\": {\n    \"zoom_threshold\": %.3f", (double)snap.minimap_zoom_threshold);
	(void)out.appendf(",\n    \"visible\": %s\n  }", snap.minimap_visible ? "true" : "false");
	out.append_string(",\n  \"overlays\": {\n");
	(void)out.appendf("    \"settings\": %s,\n", snap.settings_open ? "true" : "false");
	(void)out.appendf("    \"connections\": %s,\n", snap.connections_open ? "true" : "false");
	(void)out.appendf("    \"source_control\": %s,\n", snap.source_control_open ? "true" : "false");
	(void)out.appendf("    \"console\": %s,\n", snap.console_open ? "true" : "false");
	(void)out.appendf("    \"problems\": %s,\n", snap.problems_open ? "true" : "false");
	(void)out.appendf("    \"search\": %s,\n", snap.search_open ? "true" : "false");
	(void)out.appendf("    \"symbols\": %s,\n", snap.symbols_open ? "true" : "false");
	(void)out.appendf("    \"palette\": %s,\n", snap.palette_open ? "true" : "false");
	(void)out.appendf("    \"browser\": %s,\n", snap.browser_open ? "true" : "false");
	(void)out.appendf("    \"image_picker\": %s,\n", snap.image_picker_open ? "true" : "false");
	(void)out.appendf("    \"vim_command\": %s,\n", snap.vim_command_open ? "true" : "false");
	(void)out.appendf("    \"context_menu\": %s,\n", snap.context_menu_open ? "true" : "false");
	(void)out.appendf("    \"ai_panel\": %s,\n", snap.ai_panel_open ? "true" : "false");
	(void)out.appendf("    \"notifications\": %d\n", snap.notifications);
	out.append_string("  },\n  \"ai_panel\": {\n");
	(void)out.appendf("    \"open\": %s,\n", snap.ai_panel_open ? "true" : "false");
	(void)out.appendf("    \"focused\": %s,\n", snap.ai_panel_focused ? "true" : "false");
	(void)out.appendf("    \"sessions\": %d,\n", snap.ai_sessions);
	(void)out.appendf("    \"active_session\": %d,\n", snap.ai_active_session);
	(void)out.appendf("    \"entries\": %d,\n", snap.ai_entries);
	(void)out.appendf("    \"streaming\": %s,\n", snap.ai_streaming ? "true" : "false");
	(void)out.appendf("    \"permissions\": %d,\n", snap.ai_permissions);
	(void)out.appendf("    \"proposals\": %d,\n", snap.ai_proposals);
	(void)out.appendf("    \"diff_preview\": %s,\n", snap.ai_diff_open ? "true" : "false");
	(void)out.appendf("    \"slash_open\": %s,\n", snap.ai_slash_open ? "true" : "false");
	(void)out.appendf("    \"chooser_open\": %s,\n", snap.ai_chooser_open ? "true" : "false");
	(void)out.appendf("    \"context_menu_open\": %s,\n", snap.ai_context_menu_open ? "true" : "false");
	(void)out.appendf("    \"renaming\": %s,\n", snap.ai_renaming ? "true" : "false");
	out.append_string("    \"model\": ");
	visual_json_string(&out, snap.ai_model);
	out.append_string(",\n    \"variant\": ");
	visual_json_string(&out, snap.ai_variant);
	out.append_string("\n  },\n  \"features\": {\n");
	(void)out.appendf("    \"explorer_open\": %s,\n", snap.explorer_open ? "true" : "false");
	(void)out.appendf("    \"colored_cards\": %d,\n", snap.colored_cards);
	(void)out.appendf("    \"colored_folders\": %d,\n", snap.colored_folders);
	(void)out.appendf("    \"folded_ranges\": %d\n  }", snap.folded_ranges);
	out.append_string(",\n  \"focused_dirty\": ");
	out.append_string(snap.focused_dirty ? "true" : "false");
	out.append_string(",\n  \"findbar\": {\n    \"open\": ");
	out.append_string(snap.findbar_open ? "true" : "false");
	out.append_string(",\n    \"query\": ");
	visual_json_string(&out, snap.find_query);
	out.append_string(",\n    \"replacement\": ");
	visual_json_string(&out, snap.find_replace);
	out.append_string(",\n    \"replace_field\": ");
	out.append_string(snap.find_replace_field ? "true" : "false");
	(void)out.appendf(",\n    \"current\": %d", snap.find_current);
	(void)out.appendf(",\n    \"total\": %d", snap.find_total);
	out.append_string(",\n    \"capped\": ");
	out.append_string(snap.find_capped ? "true" : "false");
	out.append_string("\n  },\n  \"skin\": {\n");
	out.append_string("    \"image_scope\": ");
	visual_json_string(&out, snap.skin_image_scope);
	(void)out.appendf(",\n    \"app_image\": %s", snap.skin_app_image ? "true" : "false");
	(void)out.appendf(",\n    \"card_image\": %s", snap.skin_card_image ? "true" : "false");
	(void)out.appendf(",\n    \"card_opacity\": %.3f", (double)snap.skin_card_opacity);
	(void)out.appendf(",\n    \"card_fps\": %.3f", (double)snap.skin_card_fps);
	(void)out.appendf(",\n    \"app_opacity\": %.3f", (double)snap.skin_app_opacity);
	(void)out.appendf(",\n    \"app_fps\": %.3f", (double)snap.skin_app_fps);
	out.append_string(",\n    \"surface_images\": {\n");
	for (int i = 0; i < (int)skin::SurfaceId.COUNT; i++)
	{
		out.append_string("      ");
		visual_json_string(&out, skin::surface_name((skin::SurfaceId)i));
		(void)out.appendf(
			": %s%s\n",
			snap.surface_images[i] ? "true" : "false",
			i + 1 < (int)skin::SurfaceId.COUNT ? "," : ""
		);
	}
	out.append_string("    }\n  }");
	if (snap.glass_configured_nonoff)
	{
		out.append_string(",\n  \"glass\": {\n    \"configured\": ");
		visual_json_string(&out, snap.glass_configured);
		out.append_string(",\n    \"effective\": ");
		visual_json_string(&out, snap.glass_effective);
		out.append_string(",\n    \"reason\": ");
		visual_json_string(&out, snap.glass_reason);
		(void)out.appendf(",\n    \"supported\": %s", snap.glass_supported ? "true" : "false");
		(void)out.appendf(",\n    \"captured\": %s", snap.glass_captured ? "true" : "false");
		(void)out.appendf(",\n    \"frame_surfaces\": %d", (long)snap.glass_frame_surfaces);
		(void)out.appendf(",\n    \"max_surfaces\": %d", (long)snap.glass_max_surfaces);
		(void)out.appendf(",\n    \"backdrop_width\": %d", (long)snap.glass_backdrop_width);
		(void)out.appendf(",\n    \"backdrop_height\": %d", (long)snap.glass_backdrop_height);
		(void)out.appendf(",\n    \"surface_texture_size\": %d", (long)snap.glass_surface_texture_size);
		(void)out.appendf(",\n    \"frame_captures\": %d", (long)snap.glass_frame_captures);
		(void)out.appendf(",\n    \"frames_with_glass\": %d", (long)snap.glass_frames_with_glass);
		(void)out.appendf(",\n    \"surfaces_drawn\": %d", (long)snap.glass_surfaces_drawn);
		(void)out.appendf(",\n    \"fallbacks\": %d", (long)snap.glass_fallbacks);
		(void)out.appendf(",\n    \"budget_rejections\": %d", (long)snap.glass_budget_rejections);
		(void)out.appendf(",\n    \"backdrop_uploads\": %d", (long)snap.glass_backdrop_uploads);
		(void)out.appendf(",\n    \"backdrop_bytes\": %d", (long)snap.glass_backdrop_bytes);
		(void)out.appendf(",\n    \"shader_loads\": %d", (long)snap.glass_shader_loads);
		(void)out.appendf(",\n    \"shader_failures\": %d\n  }", (long)snap.glass_shader_failures);
	}
	if (snap.update_notice_visible)
	{
		out.append_string(",\n  \"update_notice\": {\n");
		out.append_string("    \"visible\": true,\n");
		out.append_string("    \"version\": ");
		visual_json_string(&out, snap.update_notice_version);
		out.append_string("\n  }");
	}
	if (snap.ai_ghost_visible)
	{
		out.append_string(",\n  \"ai_ghost\": {\n");
		out.append_string("    \"visible\": true,\n");
		out.append_string("    \"text\": ");
		visual_json_string(&out, (String)snap.ai_ghost_text[0:snap.ai_ghost_text_len]);
		(void)out.appendf(",\n    \"cursor\": %d\n  }", snap.ai_ghost_cursor);
	}
	out.append_string("\n}\n");
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}