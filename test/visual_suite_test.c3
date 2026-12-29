module yun @test;

import std::collections::object;
import std::encoding::json;
import std::io::path;
import yun::skin;
import yun::test_support;

fn void test_visual_manifest_metadata()
{
	@pool()
	{
		assert(VISUAL_STATE_COUNT == 70);
		assert(VISUAL_STATE_NAMES.len == 70);
		assert(VISUAL_STATE_NAMES[0].compare_to("canvas") == 0);
		assert(VISUAL_STATE_NAMES[22].compare_to("wallpaper") == 0);
		assert(VISUAL_STATE_NAMES[23].compare_to("grid-dots") == 0);
		assert(VISUAL_STATE_NAMES[24].compare_to("grid-crosses") == 0);
		assert(VISUAL_STATE_NAMES[25].compare_to("grid-diamonds") == 0);
		assert(VISUAL_STATE_NAMES[26].compare_to("style-paper") == 0);
		assert(VISUAL_STATE_NAMES[27].compare_to("style-blueprint") == 0);
		assert(VISUAL_STATE_NAMES[28].compare_to("panel-paper") == 0);
		assert(VISUAL_STATE_NAMES[29].compare_to("panel-blueprint") == 0);
		assert(VISUAL_STATE_NAMES[30].compare_to("style-terminal") == 0);
		assert(VISUAL_STATE_NAMES[31].compare_to("panel-terminal") == 0);
		assert(VISUAL_STATE_NAMES[32].compare_to("style-paper-light") == 0);
		assert(VISUAL_STATE_NAMES[33].compare_to("style-blueprint-light") == 0);
		assert(VISUAL_STATE_NAMES[34].compare_to("style-terminal-light") == 0);
		assert(VISUAL_STATE_NAMES[35].compare_to("panel-paper-light") == 0);
		assert(VISUAL_STATE_NAMES[36].compare_to("folder-far") == 0);
		assert(VISUAL_STATE_NAMES[37].compare_to("focus-backdrop") == 0);
		assert(VISUAL_STATE_NAMES[38].compare_to("menu-image") == 0);
		assert(VISUAL_STATE_NAMES[39].compare_to("palette-image") == 0);
		assert(VISUAL_STATE_NAMES[40].compare_to("card-surfaces") == 0);
		assert(VISUAL_STATE_NAMES[41].compare_to("minimap-zoom") == 0);
		assert(VISUAL_STATE_NAMES[42].compare_to("arrows-closed") == 0);
		assert(VISUAL_STATE_NAMES[43].compare_to("closed-cards") == 0);
		assert(VISUAL_STATE_NAMES[44].compare_to("grid-custom") == 0);
		assert(VISUAL_STATE_NAMES[45].compare_to("grid-custom-dots") == 0);
		assert(VISUAL_STATE_NAMES[46].compare_to("focus-git-panel") == 0);
		assert(VISUAL_STATE_NAMES[47].compare_to("focus-connections") == 0);
		assert(VISUAL_STATE_NAMES[48].compare_to("camera-free") == 0);
		assert(VISUAL_STATE_NAMES[49].compare_to("multi-select") == 0);
		assert(VISUAL_STATE_NAMES[50].compare_to("findbar-panned") == 0);
		assert(VISUAL_STATE_NAMES[51].compare_to("findbar-replaced") == 0);
		assert(VISUAL_STATE_NAMES[52].compare_to("console-shell") == 0);
		assert(VISUAL_STATE_NAMES[53].compare_to("ai-ghost") == 0);
		assert(VISUAL_STATE_NAMES[54].compare_to("ai-chat-streaming") == 0);
		assert(VISUAL_STATE_NAMES[55].compare_to("ai-permission") == 0);
		assert(VISUAL_STATE_NAMES[56].compare_to("ai-diff-preview") == 0);
		assert(VISUAL_STATE_NAMES[57].compare_to("ai-slash-menu") == 0);
		assert(VISUAL_STATE_NAMES[58].compare_to("ai-context-menu") == 0);
		assert(VISUAL_STATE_NAMES[59].compare_to("ai-focus-resize") == 0);
		assert(VISUAL_STATE_NAMES[60].compare_to("ai-model-picker") == 0);
		assert(VISUAL_STATE_NAMES[61].compare_to("ai-rich-transcript") == 0);
		assert(VISUAL_STATE_NAMES[62].compare_to("color-tags") == 0);
		assert(VISUAL_STATE_NAMES[63].compare_to("explorer") == 0);
		assert(VISUAL_STATE_NAMES[64].compare_to("folded-code") == 0);
		assert(VISUAL_STATE_NAMES[65].compare_to("arrows-overlay") == 0);
		assert(VISUAL_STATE_NAMES[66].compare_to("theme-dropdown") == 0);
		assert(VISUAL_STATE_NAMES[67].compare_to("far-zoom-icons") == 0);
		assert(VISUAL_STATE_NAMES[68].compare_to("editing-ring-clip") == 0);
		assert(VISUAL_STATE_NAMES[69].compare_to("update-notice") == 0);
		assert(VISUAL_WINDOW_WIDTH == 1280);
		assert(VISUAL_WINDOW_HEIGHT == 720);
		String manifest = visual_manifest_json(tmem);
		String again    = visual_manifest_json(tmem);
		assert(manifest.compare_to(again) == 0);
		Object*? parsed = json::parse(tmem, manifest);
		if (catch err = parsed)
		{
			test_support::fail("visual manifest is not valid JSON");
			return;
		}
		String? suite = parsed.get_string("suite");
		if (catch err = suite)
		{
			test_support::fail("visual manifest is missing suite");
			return;
		}
		assert(suite.compare_to("yun-visual") == 0);
		int? version = parsed.get_int("version");
		if (catch err = version)
		{
			test_support::fail("visual manifest is missing version");
			return;
		}
		assert(version == 1);
		Object*? window_opt = parsed.get("window");
		if (catch err = window_opt)
		{
			test_support::fail("visual manifest is missing window");
			return;
		}
		int? width  = window_opt.get_int("width");
		int? height = window_opt.get_int("height");
		if (catch err = width)
		{
			test_support::fail("visual manifest is missing window width");
			return;
		}
		if (catch err = height)
		{
			test_support::fail("visual manifest is missing window height");
			return;
		}
		assert(width == 1280 && height == 720);
		Object*? states_opt = parsed.get("states");
		if (catch err = states_opt)
		{
			test_support::fail("visual manifest is missing states");
			return;
		}
		Object* states = states_opt;
		assert(states.is_array());
		assert(states.get_len() == (sz)VISUAL_STATE_COUNT);
		for (usz i = 0; i < VISUAL_STATE_NAMES.len; i++)
		{
			Object* state = states.get_at((sz)i);
			assert(state.is_map());
			int? index = state.get_int("index");
			if (catch err = index)
			{
				test_support::fail("visual manifest state missing index");
				return;
			}
			assert(index == (int)i);
			String? name     = state.get_string("name");
			String? image    = state.get_string("image");
			String? snapshot = state.get_string("snapshot");
			if (catch err = name)
			{
				test_support::fail("visual manifest state missing name");
				return;
			}
			if (catch err = image)
			{
				test_support::fail("visual manifest state missing image");
				return;
			}
			if (catch err = snapshot)
			{
				test_support::fail("visual manifest state missing snapshot");
				return;
			}
			assert(name.compare_to(VISUAL_STATE_NAMES[i]) == 0);
			assert(image.compare_to(string::format(tmem, "%s.png", VISUAL_STATE_NAMES[i])) == 0);
			assert(snapshot.compare_to(string::format(tmem, "snapshots/%s.json", VISUAL_STATE_NAMES[i])) == 0);
		}
	};
}

fn void test_visual_snapshot_json_escapes_and_fields()
{
	@pool()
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
		};
		snap.surface_images[(int)skin::SurfaceId.APP] = true;
		snap.surface_images[(int)skin::SurfaceId.CARD_EDITOR] = true;
		snap.surface_images[(int)skin::SurfaceId.CLOSED_CARD] = true;
		snap.surface_images[(int)skin::SurfaceId.FOCUS_BACKDROP] = true;
		String ghost = "\tio::printn(\"ghost\");";
		snap.ai_ghost_visible = true;
		for (usz i = 0; i < ghost.len; i++) snap.ai_ghost_text[i] = ghost[i];
		snap.ai_ghost_text_len = (int)ghost.len;
		snap.ai_ghost_cursor = 7;
		String json       = visual_snapshot_json(tmem, &snap);
		String json_again = visual_snapshot_json(tmem, &snap);
		assert(json.compare_to(json_again) == 0);
		Object*? parsed = json::parse(tmem, json);
		if (catch err = parsed)
		{
			test_support::fail("visual snapshot is not valid JSON");
			return;
		}
		String? name = parsed.get_string("name");
		if (catch err = name)
		{
			test_support::fail("visual snapshot missing name");
			return;
		}
		assert(name.compare_to("state \"quoted\" \\ line\n") == 0);
		String? ui_mode = parsed.get_string("ui_mode");
		if (catch err = ui_mode)
		{
			test_support::fail("visual snapshot missing ui_mode");
			return;
		}
		assert(ui_mode.compare_to("move") == 0);
		String? camera_mode = parsed.get_string("camera_mode");
		if (catch err = camera_mode)
		{
			test_support::fail("visual snapshot missing camera_mode");
			return;
		}
		assert(camera_mode.compare_to("free") == 0);
		String? topbar_position = parsed.get_string("topbar_position");
		if (catch err = topbar_position)
		{
			test_support::fail("visual snapshot missing topbar_position");
			return;
		}
		assert(topbar_position.compare_to("left") == 0);
		String? theme = parsed.get_string("theme");
		if (catch err = theme)
		{
			test_support::fail("visual snapshot missing theme");
			return;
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
			return;
		}
		if (catch err = cards)
		{
			test_support::fail("visual snapshot missing cards");
			return;
		}
		if (catch err = folders)
		{
			test_support::fail("visual snapshot missing folders");
			return;
		}
		if (catch err = selected)
		{
			test_support::fail("visual snapshot missing selected");
			return;
		}
		if (catch err = selected_count)
		{
			test_support::fail("visual snapshot missing selected_count");
			return;
		}
		if (catch err = focused)
		{
			test_support::fail("visual snapshot missing focused");
			return;
		}
		assert(index == 4 && cards == 9 && folders == 1 && selected == 2 && selected_count == 3 && focused == 1);
		String? selected_name = parsed.get_string("selected_name");
		if (catch err = selected_name)
		{
			test_support::fail("visual snapshot missing selected_name");
			return;
		}
		assert(selected_name.compare_to("src/a.c3") == 0);
		String? focused_name = parsed.get_string("focused_name");
		if (catch err = focused_name)
		{
			test_support::fail("visual snapshot missing focused_name");
			return;
		}
		assert(focused_name.compare_to("src/b.c3") == 0);
		double? zoom = parsed.get_float("zoom");
		if (catch err = zoom)
		{
			test_support::fail("visual snapshot missing zoom");
			return;
		}
		assert(zoom == 1.25);
		Object*? focus_opt = parsed.get("focus");
		if (catch err = focus_opt)
		{
			test_support::fail("visual snapshot missing focus");
			return;
		}
		Object* focus           = focus_opt;
		bool? focus_active      = focus.get_bool("active");
		int? focus_card         = focus.get_int("card");
		String? focus_card_name = focus.get_string("card_name");
		if (catch err = focus_active)
		{
			test_support::fail("visual snapshot missing focus active flag");
			return;
		}
		if (catch err = focus_card)
		{
			test_support::fail("visual snapshot missing focus card");
			return;
		}
		if (catch err = focus_card_name)
		{
			test_support::fail("visual snapshot missing focus card name");
			return;
		}
		assert(focus_active && focus_card == 1 && focus_card_name.compare_to("src/b.c3") == 0);
		Object*? overlays_opt = parsed.get("overlays");
		if (catch err = overlays_opt)
		{
			test_support::fail("visual snapshot missing overlays");
			return;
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
			return;
		}
		if (catch err = connections)
		{
			test_support::fail("visual snapshot missing connections overlay");
			return;
		}
		if (catch err = palette)
		{
			test_support::fail("visual snapshot missing palette overlay");
			return;
		}
		if (catch err = context_menu)
		{
			test_support::fail("visual snapshot missing context menu overlay");
			return;
		}
		if (catch err = ai_overlay)
		{
			test_support::fail("visual snapshot missing ai_panel overlay");
			return;
		}
		if (catch err = notifications)
		{
			test_support::fail("visual snapshot missing notifications count");
			return;
		}
		assert(settings && !connections && !palette && context_menu && ai_overlay && notifications == 2);
		Object*? ai_panel_opt = parsed.get("ai_panel");
		if (catch err = ai_panel_opt)
		{
			test_support::fail("visual snapshot missing ai_panel object");
			return;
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
			return;
		}
		if (catch err = ai_focused)
		{
			test_support::fail("visual snapshot missing ai_panel focused");
			return;
		}
		if (catch err = ai_sessions)
		{
			test_support::fail("visual snapshot missing ai_panel sessions");
			return;
		}
		if (catch err = ai_active_session)
		{
			test_support::fail("visual snapshot missing ai_panel active_session");
			return;
		}
		if (catch err = ai_entries)
		{
			test_support::fail("visual snapshot missing ai_panel entries");
			return;
		}
		if (catch err = ai_streaming)
		{
			test_support::fail("visual snapshot missing ai_panel streaming");
			return;
		}
		if (catch err = ai_permissions)
		{
			test_support::fail("visual snapshot missing ai_panel permissions");
			return;
		}
		if (catch err = ai_proposals)
		{
			test_support::fail("visual snapshot missing ai_panel proposals");
			return;
		}
		if (catch err = ai_diff_preview)
		{
			test_support::fail("visual snapshot missing ai_panel diff_preview");
			return;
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
			return;
		}
		if (catch err = ai_chooser)
		{
			test_support::fail("visual snapshot missing ai_panel chooser_open");
			return;
		}
		if (catch err = ai_context_menu)
		{
			test_support::fail("visual snapshot missing ai_panel context_menu_open");
			return;
		}
		if (catch err = ai_renaming)
		{
			test_support::fail("visual snapshot missing ai_panel renaming");
			return;
		}
		if (catch err = ai_model)
		{
			test_support::fail("visual snapshot missing ai_panel model");
			return;
		}
		if (catch err = ai_variant)
		{
			test_support::fail("visual snapshot missing ai_panel variant");
			return;
		}
		assert(ai_open && ai_focused && ai_sessions == 2 && ai_active_session == 1 && ai_entries == 4);
		assert(ai_streaming && ai_permissions == 1 && ai_proposals == 2 && ai_diff_preview);
		assert(ai_slash && !ai_chooser && ai_context_menu && !ai_renaming);
		assert(ai_model.compare_to("opencode-go/deepseek-v4.1-flash") == 0 && ai_variant.compare_to("high") == 0);
		Object*? ai_ghost_opt = parsed.get("ai_ghost");
		if (catch err = ai_ghost_opt)
		{
			test_support::fail("visual snapshot missing ai_ghost object");
			return;
		}
		Object* ai_ghost    = ai_ghost_opt;
		bool? ghost_visible = ai_ghost.get_bool("visible");
		String? ghost_text  = ai_ghost.get_string("text");
		int? ghost_cursor   = ai_ghost.get_int("cursor");
		if (catch err = ghost_visible)
		{
			test_support::fail("visual snapshot missing ai_ghost visible");
			return;
		}
		if (catch err = ghost_text)
		{
			test_support::fail("visual snapshot missing ai_ghost text");
			return;
		}
		if (catch err = ghost_cursor)
		{
			test_support::fail("visual snapshot missing ai_ghost cursor");
			return;
		}
		assert(ghost_visible && ghost_text.compare_to("\tio::printn(\"ghost\");") == 0 && ghost_cursor == 7);
		bool? focused_dirty = parsed.get_bool("focused_dirty");
		if (catch err = focused_dirty)
		{
			test_support::fail("visual snapshot missing focused_dirty");
			return;
		}
		assert(focused_dirty);
		Object*? findbar_opt = parsed.get("findbar");
		if (catch err = findbar_opt)
		{
			test_support::fail("visual snapshot missing findbar");
			return;
		}
		Object* findbar          = findbar_opt;
		bool? findbar_open       = findbar.get_bool("open");
		String? find_query       = findbar.get_string("query");
		String? find_replace     = findbar.get_string("replacement");
		bool? find_replace_field = findbar.get_bool("replace_field");
		int? find_current        = findbar.get_int("current");
		int? find_total          = findbar.get_int("total");
		bool? find_capped        = findbar.get_bool("capped");
		if (catch err = findbar_open)
		{
			test_support::fail("findbar snapshot missing open");
			return;
		}
		if (catch err = find_query)
		{
			test_support::fail("findbar snapshot missing query");
			return;
		}
		if (catch err = find_replace)
		{
			test_support::fail("findbar snapshot missing replacement");
			return;
		}
		if (catch err = find_replace_field)
		{
			test_support::fail("findbar snapshot missing replace_field");
			return;
		}
		if (catch err = find_current)
		{
			test_support::fail("findbar snapshot missing current");
			return;
		}
		if (catch err = find_total)
		{
			test_support::fail("findbar snapshot missing total");
			return;
		}
		if (catch err = find_capped)
		{
			test_support::fail("findbar snapshot missing capped");
			return;
		}
		assert(findbar_open && find_query.compare_to("find \"q\"") == 0);
		assert(find_replace.compare_to("rep \\") == 0);
		assert(find_replace_field && find_current == 2 && find_total == 5 && find_capped);
		Object*? skin_opt = parsed.get("skin");
		if (catch err = skin_opt)
		{
			test_support::fail("visual snapshot missing skin");
			return;
		}
		Object* skin         = skin_opt;
		String? scope        = skin.get_string("image_scope");
		bool? app_image      = skin.get_bool("app_image");
		bool? card_image     = skin.get_bool("card_image");
		double? card_opacity = skin.get_float("card_opacity");
		if (catch err = scope)
		{
			test_support::fail("visual snapshot missing skin scope");
			return;
		}
		if (catch err = app_image)
		{
			test_support::fail("visual snapshot missing app image flag");
			return;
		}
		if (catch err = card_image)
		{
			test_support::fail("visual snapshot missing card image flag");
			return;
		}
		if (catch err = card_opacity)
		{
			test_support::fail("visual snapshot missing card opacity");
			return;
		}
		assert(scope.compare_to("all") == 0 && app_image && !card_image && card_opacity == 0.25);
		Object*? layout_opt = parsed.get("layout");
		if (catch err = layout_opt)
		{
			test_support::fail("visual snapshot missing layout");
			return;
		}
		Object* layout      = layout_opt;
		String? card_layout = layout.get_string("card_layout");
		int? layout_open    = layout.get_int("cards_open");
		int? layout_closed  = layout.get_int("cards_closed");
		if (catch err = card_layout)
		{
			test_support::fail("visual snapshot missing card_layout");
			return;
		}
		if (catch err = layout_open)
		{
			test_support::fail("visual snapshot missing cards_open");
			return;
		}
		if (catch err = layout_closed)
		{
			test_support::fail("visual snapshot missing cards_closed");
			return;
		}
		assert(card_layout.compare_to("deck") == 0 && layout_open == 7 && layout_closed == 2);
		Object*? arrows_opt = parsed.get("arrows");
		if (catch err = arrows_opt)
		{
			test_support::fail("visual snapshot missing arrows");
			return;
		}
		String? arrows_mode = arrows_opt.get_string("mode");
		if (catch err = arrows_mode)
		{
			test_support::fail("visual snapshot missing arrows mode");
			return;
		}
		assert(arrows_mode.compare_to("all on top") == 0);
		Object*? grid_opt = parsed.get("grid");
		if (catch err = grid_opt)
		{
			test_support::fail("visual snapshot missing grid");
			return;
		}
		String? grid_style = grid_opt.get_string("style");
		double? grid_dot   = grid_opt.get_float("dot_radius");
		if (catch err = grid_style)
		{
			test_support::fail("visual snapshot missing grid style");
			return;
		}
		if (catch err = grid_dot)
		{
			test_support::fail("visual snapshot missing grid dot radius");
			return;
		}
		assert(grid_style.compare_to("dots") == 0 && grid_dot == 3.0);
		Object*? minimap_opt = parsed.get("minimap");
		if (catch err = minimap_opt)
		{
			test_support::fail("visual snapshot missing minimap");
			return;
		}
		bool? minimap_visible = minimap_opt.get_bool("visible");
		if (catch err = minimap_visible)
		{
			test_support::fail("visual snapshot missing minimap visibility");
			return;
		}
		assert(minimap_visible);
		Object*? surface_images_opt = skin.get("surface_images");
		if (catch err = surface_images_opt)
		{
			test_support::fail("visual snapshot missing surface image flags");
			return;
		}
		Object* surface_images = surface_images_opt;
		assert(surface_images.is_map());
		for (int i = 0; i < (int)skin::SurfaceId.COUNT; i++)
		{
			String surface   = skin::surface_name((skin::SurfaceId)i);
			bool? configured = surface_images.get_bool(surface);
			if (catch err = configured)
			{
				test_support::fail("visual snapshot missing surface image flag");
				return;
			}
			bool expected = i == (int)skin::SurfaceId.APP || i == (int)skin::SurfaceId.CARD_EDITOR
				|| i == (int)skin::SurfaceId.CLOSED_CARD
				|| i == (int)skin::SurfaceId.FOCUS_BACKDROP;
			assert(configured == expected);
		}
	};
}

fn void test_visual_clear_output_removes_stale_artifacts()
{
	@pool()
	{
		test_support::TempDir tmp = test_support::temp_dir(tmem, "visual-suite-output");
		defer test_support::temp_dir_cleanup(&tmp);
		Path dir            = tmp.path;
		Path stale_png      = tmp.write_text(tmem, "canvas.png", "stale");
		Path stale_manifest = tmp.write_text(tmem, "manifest.json", "{}");
		Path stale_snapshot = tmp.write_text(tmem, "snapshots/canvas.json", "{}");
		Path stale_extra    = tmp.write_text(tmem, "extra.txt", "x");
		assert(visual_clear_output((String)dir));
		assert(path::is_dir(dir));
		assert(!path::exists(stale_png));
		assert(!path::exists(stale_manifest));
		assert(!path::exists(stale_snapshot));
		assert(!path::exists(stale_extra));
		assert(!path::exists(tmp.child(tmem, "snapshots")));
		assert(visual_clear_output((String)tmp.child(tmem, "missing-output")));
		Path file = tmp.write_text(tmem, "not-a-dir", "x");
		assert(!visual_clear_output((String)file));
	};
}

fn void test_visual_helpers()
{
	@pool()
	{
		assert(visual_string_count("$ printf\nYun terminal ready\n$ ", "$") == 2);
		assert(visual_string_count("no prompt", "$") == 0);
		assert(visual_string_count("abc", "") == 0);
		assert(visual_join_path(tmem, "out", "manifest.json").compare_to("out/manifest.json") == 0);
		assert(visual_join_path(tmem, "out/", "manifest.json").compare_to("out/manifest.json") == 0);
		assert(visual_shot_path(tmem, "out", "canvas").compare_to("out/canvas.png") == 0);
		assert(visual_join_path(tmem, ".yun/visual-out", "x").ends_with("/x"));
	};
}