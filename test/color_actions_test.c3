module yun;

import std::io::path;
import yun::card;
import yun::context;
import yun::project;
import yun::test_support;

fn void test_preset_color_actions_and_helpers() @test
{
	@pool()
	{
		assert(card::color_tag_key(card::ColorTag.NONE).len == 0);
		for (int i = 1; i < (int)card::ColorTag.COUNT; i++)
		{
			card::ColorTag tag = (card::ColorTag)i;
			String key         = card::color_tag_key(tag);
			assert(key.len > 0);
			assert(card::color_tag_from_key(key) == tag);
			assert(card::color_tag_label(tag).len > 0);
		}
		assert(card::color_tag_from_key("unknown") == card::ColorTag.NONE);
		assert(card::color_tag_label(card::ColorTag.NONE).compare_to("None") == 0);

		test_support::TempDir tmp = test_support::temp_dir(tmem, "color-actions");
		defer test_support::temp_dir_cleanup(&tmp);
		Path file = tmp.write_text(tmem, "a.c3", "module a;\n");
		Path sub  = tmp.make_dir(tmem, "sub");
		project::Project p;
		test_support::init_project(&p, mem, tmp.path);
		defer p.destroy();
		int card_index = p.append_card((String)file, { 0.0f, 0.0f });
		int folder     = p.add_folder((String)sub, project::ROOT_FOLDER);
		App app = {
			.project = &p,
			.context_card = card_index,
			.context_parent = folder,
			.context_target = context::ContextTarget.CARD,
		};
		app.context_items[0] = {
			.label = "Color: Red",
			.action = context::ContextAction.SET_COLOR,
			.enabled = true,
			.index = (int)card::ColorTag.RED,
		};
		app.context_item_count = 1;
		run_context_action(&app, context::ContextAction.SET_COLOR, 0);
		assert(p.cards[card_index].color == card::ColorTag.RED);
		assert(p.folders[folder].color == card::ColorTag.NONE);

		app.context_target = context::ContextTarget.CLUSTER;
		app.context_items[0].index = (int)card::ColorTag.GREEN;
		run_context_action(&app, context::ContextAction.SET_COLOR, 0);
		assert(p.folders[folder].color == card::ColorTag.GREEN);
		assert(p.cards[card_index].color == card::ColorTag.RED);

		app.context_target = context::ContextTarget.CARD;
		app.context_items[0].index = (int)card::ColorTag.NONE;
		run_context_action(&app, context::ContextAction.SET_COLOR, 0);
		assert(p.cards[card_index].color == card::ColorTag.NONE);
	};
}