module yun @test;

import std::collections::object;
import std::encoding::json;
import yun::test_support;

fn void test_visual_manifest_metadata()
{
	@pool()
	{
		assert(VISUAL_STATE_COUNT == 92);
		assert(VISUAL_STATE_NAMES.len == 92);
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
		assert(VISUAL_STATE_NAMES[70].compare_to("ai-resume-chooser") == 0);
		assert(VISUAL_STATE_NAMES[71].compare_to("ai-transcript-selection") == 0);
		assert(VISUAL_STATE_NAMES[72].compare_to("interaction-menu") == 0);
		assert(VISUAL_STATE_NAMES[73].compare_to("interaction-menu-light") == 0);
		assert(VISUAL_STATE_NAMES[74].compare_to("interaction-palette-disabled") == 0);
		assert(VISUAL_STATE_NAMES[75].compare_to("interaction-palette-empty") == 0);
		assert(VISUAL_STATE_NAMES[76].compare_to("interaction-scale-125") == 0);
		assert(VISUAL_STATE_NAMES[77].compare_to("interaction-hover") == 0);
		assert(VISUAL_STATE_NAMES[78].compare_to("interaction-drag") == 0);
		assert(VISUAL_STATE_NAMES[79].compare_to("ai-transcript-selection-light") == 0);
		assert(VISUAL_STATE_NAMES[80].compare_to("component-states") == 0);
		assert(VISUAL_STATE_NAMES[81].compare_to("topbar-hover") == 0);
		assert(VISUAL_STATE_NAMES[82].compare_to("topbar-focus") == 0);
		assert(VISUAL_STATE_NAMES[83].compare_to("topbar-pressed") == 0);
		assert(VISUAL_STATE_NAMES[84].compare_to("topbar-selected") == 0);
		assert(VISUAL_STATE_NAMES[85].compare_to("topbar-rail-hover") == 0);
		assert(VISUAL_STATE_NAMES[86].compare_to("glass-panel") == 0);
		assert(VISUAL_STATE_NAMES[87].compare_to("glass-overlay") == 0);
		assert(VISUAL_STATE_NAMES[88].compare_to("glass-panel-light") == 0);
		assert(VISUAL_STATE_NAMES[89].compare_to("glass-fallback") == 0);
		assert(VISUAL_STATE_NAMES[90].compare_to("glass-liquid") == 0);
		assert(VISUAL_STATE_NAMES[91].compare_to("glass-skin-dpi") == 0);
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