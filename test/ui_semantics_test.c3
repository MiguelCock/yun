module yun::ui @test;

import raylib6::rl;
import std::collections::object;
import std::encoding::json;
import std::math::geometry;
import yun::input;
import yun::test_support;

fn void test_semantic_nodes_tree_states_actions_and_dump()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		interaction_reset();
		WidgetId root = interaction_widget_id((uint)InteractionLayer.PANEL, 1);
		WidgetId a    = interaction_widget_id((uint)InteractionLayer.PANEL, 2);
		WidgetId b    = interaction_widget_id((uint)InteractionLayer.PANEL, 3);
		SemanticOptions root_options = semantic_node_options(
			root,
			SemanticRole.ROOT,
			"Root",
			{ 0.0f, 0.0f, 200.0f, 100.0f }
		);
		root_options.key = "root";
		root_options.actions = 0;
		assert(semantic_register(root_options));
		SemanticOptions b_options = semantic_node_options(
			b,
			SemanticRole.BUTTON,
			"Save",
			{ 10.0f, 10.0f, 80.0f, 24.0f }
		);
		b_options.parent = root;
		b_options.order = 2;
		b_options.key = "save";
		b_options.value = "Ctrl+S";
		b_options.hint = "Save file";
		b_options.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_PRESS | SEMANTIC_ACTION_FOCUS;
		assert(semantic_register(b_options));
		SemanticOptions a_options = semantic_node_options(
			a,
			SemanticRole.TEXT_FIELD,
			"Search",
			{ 10.0f, 40.0f, 80.0f, 24.0f }
		);
		a_options.parent = root;
		a_options.order = 1;
		a_options.key = "search";
		a_options.value = "he\tllo\x1b[31m!";
		a_options.hint = "Type query";
		a_options.actions = SEMANTIC_ACTION_FOCUS | SEMANTIC_ACTION_SET_VALUE;
		assert(semantic_register(a_options));
		semantic_finalize();
		assert(semantic_count() == 3 && semantic_actionable_count() == 2);

		SemanticNode node;
		assert(semantic_find_key("search", &node));
		assert(node.role == SemanticRole.TEXT_FIELD);
		assert(semantic_node_text(&node.name[0], node.name_len).compare_to("Search") == 0);
		String value = semantic_node_text(&node.value[0], node.value_len);
		for (usz i = 0; i < value.len; i++)
		{
			int c = (int)value[i] & 0xFF;
			assert(c >= 32 && c != 127);
		}
		assert(value.compare_to("he llo!") == 0);

		WidgetId[8] order;
		int focus_count = semantic_focus_order(&order[0], 8);
		assert(focus_count == 2 && order[0] == a && order[1] == b);
		assert(semantic_focus_next(false) == a);
		assert(interaction_focused_on(a));
		assert(semantic_focus_next(false) == b);
		assert(semantic_focus_next(false) == a);
		assert(semantic_focus_next(true) == b);
		assert(semantic_perform_action(a, SEMANTIC_ACTION_FOCUS));
		assert(interaction_focused_on(a));

		String first  = semantic_dump_json(tmem);
		String second = semantic_dump_json(tmem);
		assert(first.compare_to(second) == 0);
		String text = semantic_dump_text(tmem);
		assert(text.contains("root [root] \"Root\"") || text.contains("[root] \"Root\""));
		assert(text.contains("search [text_field] \"Search\""));
		Object*? parsed = json::parse(tmem, first);
		if (catch err = parsed)
		{
			test_support::fail("semantic dump is not valid JSON");
			return;
		}
		Object* root_obj = parsed;
		int? node_count  = root_obj.get_int("node_count");
		if (catch err = node_count)
		{
			test_support::fail("semantic dump missing node_count");
			return;
		}
		assert(node_count == 3);
		Object*? nodes_opt = root_obj.get("nodes");
		if (catch err = nodes_opt)
		{
			test_support::fail("semantic dump missing nodes");
			return;
		}
		Object* nodes = nodes_opt;
		assert(nodes.is_array() && nodes.get_len() == 3);
		Object* first_node = nodes.get_at(0);
		String? first_key  = first_node.get_string("key");
		if (catch err = first_key)
		{
			test_support::fail("semantic dump node missing key");
			return;
		}
		assert(first_key.compare_to("root") == 0);
		Object* second_node = nodes.get_at(1);
		String? second_key  = second_node.get_string("key");
		if (catch err = second_key)
		{
			test_support::fail("semantic dump child missing key");
			return;
		}
		assert(second_key.compare_to("search") == 0);

		semantic_set_state(a, SEMANTIC_STATE_DISABLED, true);
		semantic_finalize();
		assert(semantic_find_key("search", &node));
		assert(!semantic_node_actionable(&node));
		assert(node.actions == 0);
		focus_count = semantic_focus_order(&order[0], 8);
		assert(focus_count == 1 && order[0] == b);
		assert(!semantic_perform_action(a, SEMANTIC_ACTION_FOCUS));
		assert(semantic_actionable_count() == 1);
	};
}

fn void test_semantic_component_integration_and_action_dispatch()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	WidgetId id              = interaction_widget_id((uint)InteractionLayer.PANEL, 501);
	Rect bounds              = { .x = 10.0f, .y = 20.0f, .width = 80.0f, .height = 30.0f };
	ComponentOptions options = component_options();
	options.target = "semantic.button";
	options.label = "Run";
	options.value = "execute";
	options.hint = "Run selected command";
	options.focus_order = 3;
	interaction_begin_frame(interaction_input({ 30.0f, 30.0f }, 1.0));
	ComponentState state = component_update_for(ComponentKind.BUTTON, id, bounds, options);
	assert(state.hovered);
	SemanticNode node;
	assert(semantic_find(id, &node));
	assert(node.role == SemanticRole.BUTTON);
	assert(node.order == 3 && node.parent == 0);
	assert(node.key_len > 0 && semantic_node_text(&node.key[0], node.key_len).compare_to("semantic.button") == 0);
	assert(semantic_node_text(&node.name[0], node.name_len).compare_to("Run") == 0);
	assert(semantic_node_text(&node.value[0], node.value_len).compare_to("execute") == 0);
	assert(semantic_node_text(&node.hint[0], node.hint_len).compare_to("Run selected command") == 0);
	assert((node.states & SEMANTIC_STATE_HOVERED) != 0);
	assert((node.actions & SEMANTIC_ACTION_ACTIVATE) != 0);
	assert((node.actions & SEMANTIC_ACTION_FOCUS) != 0);
	assert(semantic_perform_action(id, SEMANTIC_ACTION_ACTIVATE));
	assert(semantic_pending_action_count() == 1);
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 2.0));
	assert(semantic_count() == 0);
	state = component_update_for(ComponentKind.BUTTON, id, bounds, options);
	assert(state.activated);
	assert(semantic_pending_action_count() == 0);

	options.disabled = true;
	options.label = "Disabled";
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 3.0));
	state = component_update_for(ComponentKind.BUTTON, id, bounds, options);
	assert(state.disabled);
	assert(!semantic_perform_action(id, SEMANTIC_ACTION_ACTIVATE));
	semantic_find(id, &node);
	assert((node.states & SEMANTIC_STATE_DISABLED) != 0);
	assert(!semantic_node_actionable(&node));
	assert(node.actions == 0);

	WidgetId chip_id      = interaction_widget_id((uint)InteractionLayer.PANEL, 502);
	ComponentOptions chip = component_options();
	chip.label = "Context";
	chip.toggled = true;
	chip.selected = true;
	chip.semantic_parent = id;
	chip.semantic_order = 4;
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 4.0));
	state = component_update_for(ComponentKind.CHIP, chip_id, bounds, chip);
	semantic_find(chip_id, &node);
	assert(node.role == SemanticRole.CHECKBOX);
	assert(node.parent == id && node.order == 4);
	assert((node.states & SEMANTIC_STATE_TOGGLED) != 0);
	assert((node.states & SEMANTIC_STATE_SELECTED) != 0);
	assert((node.actions & SEMANTIC_ACTION_TOGGLE) != 0);

	WidgetId field_id      = interaction_widget_id((uint)InteractionLayer.PANEL, 503);
	ComponentOptions field = component_options();
	field.label = "Query";
	field.value = "abc";
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 5.0));
	state = component_update_for(ComponentKind.TEXT_FIELD, field_id, bounds, field);
	semantic_find(field_id, &node);
	assert(node.role == SemanticRole.TEXT_FIELD);
	assert((node.states & SEMANTIC_STATE_EDITABLE) != 0);
	assert((node.actions & SEMANTIC_ACTION_SET_VALUE) != 0);
	assert(semantic_node_text(&node.value[0], node.value_len).compare_to("abc") == 0);

	WidgetId chooser_id      = interaction_widget_id((uint)InteractionLayer.POPUP, 504);
	ComponentOptions chooser = component_options();
	chooser.label = "Choice";
	chooser.selected = true;
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 6.0));
	state = component_update_for(ComponentKind.CHOOSER_ROW, chooser_id, bounds, chooser);
	semantic_find(chooser_id, &node);
	assert(node.role == SemanticRole.LIST_ITEM);
	assert((node.actions & SEMANTIC_ACTION_FOCUS) == 0);
	assert((node.states & SEMANTIC_STATE_SELECTED) != 0);

	WidgetId doc_id     = interaction_widget_id((uint)InteractionLayer.PANEL, 505);
	SemanticOptions doc = semantic_node_options(doc_id, SemanticRole.DOCUMENT, "Transcript", bounds);
	doc.key = "doc";
	doc.value = "sanitized copy";
	doc.actions = SEMANTIC_ACTION_COPY | SEMANTIC_ACTION_FOCUS;
	assert(semantic_register(doc));
	input::clipboard_reset();
	input::clipboard_mock_set(true);
	assert(semantic_perform_action(doc_id, SEMANTIC_ACTION_COPY));
	assert(input::clipboard_view().compare_to("sanitized copy") == 0);
	assert(!semantic_perform_action(doc_id, SEMANTIC_ACTION_TOGGLE));
}

fn void test_semantic_keyboard_focus_traversal_and_activation()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	WidgetId a               = interaction_widget_id((uint)InteractionLayer.PANEL, 601);
	WidgetId b               = interaction_widget_id((uint)InteractionLayer.PANEL, 602);
	Rect ra                  = { .x = 0.0f, .y = 0.0f, .width = 50.0f, .height = 20.0f };
	Rect rb                  = { .x = 60.0f, .y = 0.0f, .width = 50.0f, .height = 20.0f };
	ComponentOptions options = component_options();
	options.label = "A";
	ComponentOptions b_options = options;
	b_options.label = "B";
	b_options.focus_order = 2;
	InteractionInput tab_in = interaction_input({ -100.0f, -100.0f }, 1.0);
	tab_in.tab_pressed = true;
	interaction_begin_frame(tab_in);
	options.focus_order = 1;
	component_update(a, ra, options);
	component_update(b, rb, b_options);
	assert(interaction_focus_handle_input());
	assert(interaction_focused_on(a));
	InteractionInput enter_in = interaction_input({ -100.0f, -100.0f }, 2.0);
	enter_in.enter_pressed = true;
	interaction_begin_frame(enter_in);
	ComponentState a_state = component_update(a, ra, options);
	assert(a_state.focused && a_state.activated);
	ComponentState b_state = component_update(b, rb, b_options);
	assert(!b_state.activated);
	SemanticNode node;
	assert(semantic_find(a, &node));
	assert((node.states & SEMANTIC_STATE_FOCUSED) != 0);
	assert(semantic_focus_next(false) == b);
	assert(interaction_focused_on(b));
}

fn void test_semantic_cleanup_prefix_bounds_and_subtree()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	WidgetId base = interaction_widget_id((uint)InteractionLayer.PANEL, 700);
	for (int i = 0; i < 3; i++)
	{
		SemanticOptions options = semantic_node_options(
			base + (uint)i,
			SemanticRole.BUTTON,
			"Item",
			{ 0.0f, 0.0f, 10.0f, 10.0f }
		);
		char[32] key  = { };
		int len       = 0;
		String prefix = i == 2 ? "other." : "panel.";
		for (usz k = 0; k < prefix.len; k++)
		{
			key[len] = prefix[k];
			len++;
		}
		key[len] = (char)('0' + i);
		len++;
		options.key = (String)key[0:(usz)len];
		options.parent = i == 0 ? 0 : base;
		options.order = i;
		assert(semantic_register(options));
	}
	semantic_unregister_prefix("panel.");
	assert(semantic_count() == 1);
	assert(semantic_find_key("other.2", null));
	assert(!semantic_find_key("panel.0", null));

	WidgetId target_id = interaction_widget_id((uint)InteractionLayer.OVERLAY, 701);
	Rect target_bounds = { .x = 1.0f, .y = 2.0f, .width = 30.0f, .height = 40.0f };
	interaction_register_target(target_id, "panel.target", target_bounds);
	SemanticOptions target_node = semantic_node_options(target_id, SemanticRole.BUTTON, "Target", target_bounds);
	target_node.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
	assert(semantic_register(target_node));
	SemanticNode node;
	assert(semantic_find(target_id, &node));
	assert(semantic_node_text(&node.key[0], node.key_len).compare_to("panel.target") == 0);
	interaction_unregister_target("panel.target");
	assert(!semantic_find(target_id, null));

	WidgetId parent                = interaction_widget_id((uint)InteractionLayer.PANEL, 710);
	WidgetId child                 = interaction_widget_id((uint)InteractionLayer.PANEL, 711);
	SemanticOptions parent_options = semantic_node_options(parent, SemanticRole.PANEL, "Parent", target_bounds);
	parent_options.key = "subtree.parent";
	parent_options.actions = 0;
	assert(semantic_register(parent_options));
	SemanticOptions child_options = semantic_node_options(child, SemanticRole.BUTTON, "Child", target_bounds);
	child_options.key = "subtree.child";
	child_options.parent = parent;
	child_options.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
	assert(semantic_register(child_options));
	semantic_set_subtree_state(parent, SEMANTIC_STATE_INERT, true);
	semantic_finalize();
	semantic_find(child, &node);
	assert((node.states & SEMANTIC_STATE_INERT) != 0);
	assert(!semantic_node_actionable(&node));
	semantic_set_subtree_state(parent, SEMANTIC_STATE_INERT, false);
	semantic_finalize();
	semantic_find(child, &node);
	assert(semantic_node_actionable(&node));

	semantic_reset();
	for (int i = 0; i < SEMANTIC_MAX_NODES + 16; i++)
	{
		SemanticOptions options = semantic_node_options(
			interaction_widget_id((uint)InteractionLayer.PANEL, 1000u + (uint)i),
			SemanticRole.BUTTON,
			"Bounded",
			target_bounds
		);
		options.actions = SEMANTIC_ACTION_FOCUS;
		(void)semantic_register(options);
	}
	assert(semantic_count() == SEMANTIC_MAX_NODES);
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 9.0));
	assert(semantic_count() == 0);
}