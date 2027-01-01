module yun::test_semantics_helpers;

import std::collections::object;
import std::encoding::json;
import std::math::geometry;
import yun::test_support;
import yun::ui;

fn String semantic_test_value(String input)
{
	ui::WidgetId id = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 9101);
	ui::SemanticOptions options = ui::semantic_node_options(
		id,
		ui::SemanticRole.DOCUMENT,
		"Doc",
		{ 0.0f, 0.0f, 10.0f, 10.0f }
	);
	options.key = "text.test";
	options.value = input;
	options.actions = 0;
	assert(ui::semantic_register(options));
	ui::SemanticNode node;
	assert(ui::semantic_find(id, &node));
	return ui::semantic_node_text(&node.value[0], node.value_len).copy(tmem);
}

fn void assert_unique_semantic_keys(Allocator allocator)
{
	String dump     = ui::semantic_dump_json(allocator);
	Object*? parsed = json::parse(allocator, dump);
	if (catch err = parsed)
	{
		test_support::fail("semantic dump is not valid JSON");
		return;
	}
	Object* root     = parsed;
	Object*? nodes_o = root.get("nodes");
	if (catch err = nodes_o)
	{
		test_support::fail("semantic dump missing nodes");
		return;
	}
	Object* nodes = nodes_o;
	for (sz i = 0; i < nodes.get_len(); i++)
	{
		Object* node    = nodes.get_at(i);
		String? key_opt = node.get_string("key");
		if (catch err = key_opt)
		{
			test_support::fail("semantic node missing key");
			return;
		}
		for (sz j = i + 1; j < nodes.get_len(); j++)
		{
			Object* other   = nodes.get_at(j);
			String? other_k = other.get_string("key");
			if (catch err = other_k) continue;
			if (key_opt.compare_to(other_k) == 0)
			{
				test_support::fail(string::format(allocator, "duplicate semantic key '%s'", key_opt));
				return;
			}
		}
	}
}