module yun::ui @test;

import std::math::geometry;
import yun::test_support;

fn void test_semantic_zero_actions_and_explicit_defaults()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	Rect bounds                 = { 0.0f, 0.0f, 10.0f, 10.0f };
	WidgetId doc                = interaction_widget_id((uint)InteractionLayer.PANEL, 1001);
	WidgetId text_id            = interaction_widget_id((uint)InteractionLayer.PANEL, 1002);
	WidgetId button_id          = interaction_widget_id((uint)InteractionLayer.PANEL, 1003);
	WidgetId default_doc        = interaction_widget_id((uint)InteractionLayer.PANEL, 1004);
	SemanticOptions doc_options = semantic_node_options(doc, SemanticRole.DOCUMENT, "Doc", bounds);
	doc_options.key = "zero.doc";
	doc_options.actions = 0;
	SemanticOptions text_options = semantic_node_options(text_id, SemanticRole.TEXT, "Text", bounds);
	text_options.key = "zero.text";
	text_options.actions = 0;
	SemanticOptions button_options = semantic_node_options(button_id, SemanticRole.BUTTON, "Button", bounds);
	button_options.key = "zero.button";
	button_options.actions = 0;
	SemanticOptions default_options = semantic_node_options(default_doc, SemanticRole.DOCUMENT, "Default", bounds);
	default_options.key = "default.doc";
	default_options.default_actions = true;
	assert(semantic_register(doc_options));
	assert(semantic_register(text_options));
	assert(semantic_register(button_options));
	assert(semantic_register(default_options));
	SemanticNode node;
	assert(semantic_find_key("zero.doc", &node) && node.actions == 0 && !semantic_node_actionable(&node));
	assert(semantic_find_key("zero.text", &node) && node.actions == 0 && !semantic_node_actionable(&node));
	assert(semantic_find_key("zero.button", &node) && node.actions == 0 && !semantic_node_actionable(&node));
	assert(semantic_find_key("default.doc", &node));
	assert(node.actions == (SEMANTIC_ACTION_FOCUS | SEMANTIC_ACTION_COPY));
	assert(semantic_node_actionable(&node));
	assert(semantic_focus_order_count() == 1);
	semantic_set_state(default_doc, SEMANTIC_STATE_FOCUSED, true);
	semantic_set_state(button_id, SEMANTIC_STATE_FOCUSED, true);
	semantic_finalize();
	assert(semantic_find_key("default.doc", &node));
	assert((node.states & SEMANTIC_STATE_FOCUSED) == 0);
	assert(semantic_find_key("zero.button", &node));
	assert((node.states & SEMANTIC_STATE_FOCUSED) == 0);
}

fn void test_semantic_inert_propagation_and_modal_gating()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	Rect bounds                  = { 0.0f, 0.0f, 20.0f, 20.0f };
	WidgetId root                = interaction_widget_id((uint)InteractionLayer.PANEL, 1101);
	WidgetId outer               = interaction_widget_id((uint)InteractionLayer.PANEL, 1102);
	WidgetId middle              = interaction_widget_id((uint)InteractionLayer.PANEL, 1103);
	WidgetId leaf                = interaction_widget_id((uint)InteractionLayer.PANEL, 1104);
	SemanticOptions root_options = semantic_node_options(root, SemanticRole.ROOT, "Root", bounds);
	root_options.key = "inert.root";
	SemanticOptions outer_options = semantic_node_options(outer, SemanticRole.PANEL, "Outer", bounds);
	outer_options.key = "inert.outer";
	outer_options.parent = root;
	SemanticOptions middle_options = semantic_node_options(middle, SemanticRole.PANEL, "Middle", bounds);
	middle_options.key = "inert.middle";
	middle_options.parent = outer;
	SemanticOptions leaf_options = semantic_node_options(leaf, SemanticRole.BUTTON, "Leaf", bounds);
	leaf_options.key = "inert.leaf";
	leaf_options.parent = middle;
	leaf_options.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
	assert(semantic_register(root_options));
	assert(semantic_register(outer_options));
	assert(semantic_register(middle_options));
	assert(semantic_register(leaf_options));
	semantic_set_state(outer, SEMANTIC_STATE_INERT, true);
	SemanticNode node;
	assert(semantic_find_key("inert.leaf", &node));
	assert((node.states & SEMANTIC_STATE_INERT) != 0);
	assert(!semantic_node_actionable(&node) && node.actions == 0);
	assert(semantic_find_key("inert.middle", &node));
	assert((node.states & SEMANTIC_STATE_INERT) != 0);
	assert(semantic_focus_order_count() == 0);
	semantic_set_state(outer, SEMANTIC_STATE_INERT, false);
	semantic_finalize();
	assert(semantic_find_key("inert.leaf", &node));
	assert((node.states & SEMANTIC_STATE_INERT) == 0);
	assert(semantic_node_actionable(&node));

	interaction_reset();
	WidgetId modal                = interaction_widget_id((uint)InteractionLayer.PANEL, 1110);
	WidgetId modal_child          = interaction_widget_id((uint)InteractionLayer.PANEL, 1111);
	WidgetId background           = interaction_widget_id((uint)InteractionLayer.PANEL, 1112);
	WidgetId background_child     = interaction_widget_id((uint)InteractionLayer.PANEL, 1113);
	SemanticOptions modal_options = semantic_node_options(modal, SemanticRole.DIALOG, "Modal", bounds);
	modal_options.key = "modal.root";
	modal_options.states = SEMANTIC_STATE_MODAL | SEMANTIC_STATE_ACTIVE;
	SemanticOptions modal_child_options = semantic_node_options(
		modal_child,
		SemanticRole.BUTTON,
		"Modal action",
		bounds
	);
	modal_child_options.key = "modal.child";
	modal_child_options.parent = modal;
	modal_child_options.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
	SemanticOptions background_options = semantic_node_options(background, SemanticRole.PANEL, "Background", bounds);
	background_options.key = "modal.background";
	SemanticOptions background_child_options = semantic_node_options(
		background_child,
		SemanticRole.BUTTON,
		"Background action",
		bounds
	);
	background_child_options.key = "modal.background.child";
	background_child_options.parent = background;
	background_child_options.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
	assert(semantic_register(modal_options));
	assert(semantic_register(modal_child_options));
	assert(semantic_register(background_options));
	assert(semantic_register(background_child_options));
	semantic_finalize();
	assert(semantic_find_key("modal.background.child", &node));
	assert((node.states & SEMANTIC_STATE_INERT) != 0);
	assert(!semantic_node_actionable(&node));
	assert(semantic_find_key("modal.child", &node));
	assert(semantic_node_actionable(&node));
	WidgetId[8] order;
	int count = semantic_focus_order(&order[0], 8);
	assert(count == 1 && order[0] == modal_child);
	assert(semantic_focus_next(false) == modal_child);
	assert(interaction_focused_on(modal_child));
}

fn void test_semantic_focus_scope_entries_and_top_level_dump()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	Rect bounds        = { 0.0f, 0.0f, 20.0f, 20.0f };
	WidgetId a         = interaction_widget_id((uint)InteractionLayer.PANEL, 1201);
	WidgetId b         = interaction_widget_id((uint)InteractionLayer.PANEL, 1202);
	SemanticOptions oa = semantic_node_options(a, SemanticRole.BUTTON, "A", bounds);
	oa.key = "scope.a";
	oa.order = 1;
	oa.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
	SemanticOptions ob = semantic_node_options(b, SemanticRole.BUTTON, "B", bounds);
	ob.key = "scope.b";
	ob.order = 2;
	ob.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
	assert(semantic_register(oa) && semantic_register(ob));
	WidgetId[8] order;
	assert(semantic_focus_order(&order[0], 8) == 2);
	assert(order[0] == a && order[1] == b);
	InteractionScope scope = interaction_focus_capture_overlay();
	WidgetId c             = interaction_widget_id((uint)InteractionLayer.PANEL, 1203);
	WidgetId d             = interaction_widget_id((uint)InteractionLayer.PANEL, 1204);
	SemanticOptions oc     = semantic_node_options(c, SemanticRole.BUTTON, "C", bounds);
	oc.key = "scope.c";
	oc.order = 3;
	oc.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
	SemanticOptions od = semantic_node_options(d, SemanticRole.BUTTON, "D", bounds);
	od.key = "scope.d";
	od.order = 4;
	od.actions = SEMANTIC_ACTION_ACTIVATE | SEMANTIC_ACTION_FOCUS;
	assert(semantic_register(oc) && semantic_register(od));
	assert(semantic_focus_order(&order[0], 8) == 2);
	assert(order[0] == c && order[1] == d);
	assert(semantic_focus_next(false) == c);
	assert(interaction_focused_on(c));
	assert(interaction_focus_scope() == scope);
	assert(semantic_focus_next(false) == d);
	assert(semantic_focus_next(false) == c);
	assert(interaction_focus_next(false) == d);
	assert(interaction_focused_on(d));
	assert(semantic_focus_next(false) == c);
	assert(interaction_focused_on(c));
	String focused_dump = semantic_dump_json(tmem);
	assert(focused_dump.contains("\"focused\": \"scope.c\""));
	interaction_focus_release(scope);
	assert(interaction_focus_scope() == 0);
	assert(semantic_focus_order(&order[0], 8) == 2);
	assert(order[0] == a && order[1] == b);
	assert(semantic_focus_next(false) == a);
	assert(interaction_focused_on(a));
	focused_dump = semantic_dump_json(tmem);
	assert(focused_dump.contains("\"focused\": \"scope.a\""));
	assert(semantic_find_key("scope.a", null));
}

fn void test_semantic_pending_actions_expire_and_reject_stale_identity()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	interaction_reset();
	Rect bounds              = { 0.0f, 0.0f, 80.0f, 24.0f };
	WidgetId id              = interaction_widget_id((uint)InteractionLayer.PANEL, 1301);
	ComponentOptions options = component_options();
	options.target = "stale.button";
	options.label = "First";
	options.focus_order = 1;
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 1.0));
	ComponentState state = component_update_for(ComponentKind.BUTTON, id, bounds, options);
	assert(!state.activated);
	SemanticNode node;
	assert(semantic_find(id, &node));
	assert(semantic_perform_action(id, SEMANTIC_ACTION_ACTIVATE));
	assert(semantic_pending_action_count() == 1);
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 2.0));
	ComponentOptions changed = options;
	changed.label = "Second";
	state = component_update_for(ComponentKind.BUTTON, id, bounds, changed);
	assert(!state.activated);
	assert(semantic_pending_action_count() == 0);

	assert(semantic_perform_action(id, SEMANTIC_ACTION_ACTIVATE));
	assert(semantic_pending_action_count() == 1);
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 3.0));
	state = component_update_for(ComponentKind.BUTTON, id, bounds, changed);
	assert(state.activated);
	assert(semantic_pending_action_count() == 0);

	assert(semantic_perform_action(id, SEMANTIC_ACTION_ACTIVATE));
	assert(semantic_pending_action_count() == 1);
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 4.0));
	semantic_finalize();
	assert(semantic_pending_action_count() == 1);
	state = component_update_for(ComponentKind.BUTTON, id, bounds, changed);
	assert(state.activated);
	assert(semantic_pending_action_count() == 0);

	assert(semantic_perform_action(id, SEMANTIC_ACTION_ACTIVATE));
	assert(semantic_pending_action_count() == 1);
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 5.0));
	semantic_finalize();
	assert(semantic_pending_action_count() == 1);
	interaction_begin_frame(interaction_input({ -100.0f, -100.0f }, 6.0));
	assert(semantic_pending_action_count() == 0);
	state = component_update_for(ComponentKind.BUTTON, id, bounds, changed);
	assert(!state.activated);
	assert(semantic_pending_action_count() == 0);
}