module yun @test;

import std::collections::object;
import std::encoding::json;
import yun::skin;

fn void test_visual_snapshot_json_escapes_and_fields()
{
	@pool()
	{
		VisualSnapshot snap = visual_snapshot_test_fixture();
		String json         = visual_snapshot_json(tmem, &snap);
		String json_again   = visual_snapshot_json(tmem, &snap);
		assert(json.compare_to(json_again) == 0);
		Object*? parsed = json::parse(tmem, json);
		if (catch err = parsed)
		{
			test_support::fail("visual snapshot is not valid JSON");
			return;
		}
		if (!visual_snapshot_check_basic_fields(parsed)) return;
		if (!visual_snapshot_check_focus_and_overlays(parsed)) return;
		if (!visual_snapshot_check_interaction_fields(parsed)) return;
		if (!visual_snapshot_check_ai_panel(parsed)) return;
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