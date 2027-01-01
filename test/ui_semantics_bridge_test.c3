module yun::accessibility @test;

import std::collections::object;
import std::encoding::json;
import std::math::geometry;
import yun::test_semantics_bridge;
import yun::test_support;
import yun::ui;

fn void test_accessibility_capabilities_and_fallback_state()
{
	test_support::reset_ui();
	defer test_support::reset_ui();
	AccessibilityBridgeStatus status = accessibility_bridge_status();
	assert(status != AccessibilityBridgeStatus.CONNECTED);
	AccessibilityCapabilities caps = accessibility_bridge_capabilities();
	assert(caps.semantic_tree && caps.actions && caps.announcements && caps.focus_tracking);
	assert(!caps.native_transport);
	AccessibilityPlatform platform = accessibility_bridge_platform();
	assert(accessibility_platform_name(platform).len > 0);
	if (platform == AccessibilityPlatform.LINUX)
	{
		assert(status == AccessibilityBridgeStatus.UNAVAILABLE || status == AccessibilityBridgeStatus.ADAPTER_READY);
	}
	else
	{
		assert(status == AccessibilityBridgeStatus.UNSUPPORTED);
	}
	String detail = accessibility_bridge_detail();
	assert(detail.len > 0);

	accessibility_bridge_set_enabled(false);
	assert(accessibility_bridge_status() == AccessibilityBridgeStatus.DISABLED);
	assert(!accessibility_bridge_announce("ignored"));
	accessibility_bridge_set_enabled(true);
	assert(accessibility_bridge_status() != AccessibilityBridgeStatus.DISABLED);

	test_semantics_bridge::reset_recording(&test_semantics_bridge::g_recording);
	test_semantics_bridge::g_recording.fail_connect = true;
	AccessibilityAdapter failing = test_semantics_bridge::recording_adapter(
		&test_semantics_bridge::g_recording,
		"failing"
	);
	assert(!accessibility_bridge_set_adapter(failing));
	assert(accessibility_bridge_status() == AccessibilityBridgeStatus.UNAVAILABLE);
	assert(!test_semantics_bridge::g_recording.connected);

	test_semantics_bridge::g_recording = { };
	AccessibilityAdapter adapter = test_semantics_bridge::recording_adapter(
		&test_semantics_bridge::g_recording,
		"recording"
	);
	assert(accessibility_bridge_set_adapter(adapter));
	assert(accessibility_bridge_status() == AccessibilityBridgeStatus.CONNECTED);
	assert(test_semantics_bridge::g_recording.connected);
	assert(accessibility_bridge_capabilities().native_transport);
	assert(accessibility_bridge_adapter_name().compare_to("recording") == 0);
	accessibility_bridge_clear_adapter();
	assert(test_semantics_bridge::g_recording.disconnected);
	assert(accessibility_bridge_status() != AccessibilityBridgeStatus.CONNECTED);
}

fn void test_accessibility_bridge_publishes_tree_and_tracks_events()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		ui::interaction_reset();
		test_semantics_bridge::g_recording = { };
		AccessibilityAdapter adapter = test_semantics_bridge::recording_adapter(
			&test_semantics_bridge::g_recording,
			"recording"
		);
		assert(accessibility_bridge_set_adapter(adapter));
		ui::WidgetId id             = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 42);
		Rect bounds                 = { 10.0f, 20.0f, 80.0f, 24.0f };
		ui::SemanticOptions options = ui::semantic_node_options(id, ui::SemanticRole.BUTTON, "Publish", bounds);
		options.key = "publish";
		options.actions = ui::SEMANTIC_ACTION_ACTIVATE | ui::SEMANTIC_ACTION_FOCUS;
		assert(ui::semantic_register(options));
		ui::semantic_finalize();
		accessibility_bridge_sync();
		assert(test_semantics_bridge::g_recording.updates == 1);
		assert(test_semantics_bridge::g_recording.last_nodes == 1
			&& test_semantics_bridge::g_recording.last_actionable == 1);
		assert(test_semantics_bridge::g_recording.last_revision == 1);
		assert(test_semantics_bridge::g_recording.last_json_len > 0);
		assert(test_semantics_bridge::g_recording.last_json[0] == '{');
		accessibility_bridge_sync();
		assert(test_semantics_bridge::g_recording.updates == 1);
		ui::WidgetId second_id     = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 43);
		ui::SemanticOptions second = ui::semantic_node_options(second_id, ui::SemanticRole.BUTTON, "Second", bounds);
		second.key = "second";
		second.actions = ui::SEMANTIC_ACTION_ACTIVATE;
		assert(ui::semantic_register(second));
		accessibility_bridge_sync();
		assert(test_semantics_bridge::g_recording.updates == 2
			&& test_semantics_bridge::g_recording.last_revision == 2);
		assert(test_semantics_bridge::g_recording.last_nodes == 2
			&& test_semantics_bridge::g_recording.last_actionable == 2);

		accessibility_bridge_note_focus(id);
		accessibility_bridge_note_focus(id);
		accessibility_bridge_note_focus(second_id);
		assert(test_semantics_bridge::g_recording.focuses == 2);
		assert(accessibility_bridge_focus_count() == 2);
		assert(accessibility_bridge_announce("Saved"));
		assert(test_semantics_bridge::g_recording.announces == 1);
		assert(accessibility_bridge_last_announcement().compare_to("Saved") == 0);
		assert(!accessibility_bridge_announce(""));
		assert(test_semantics_bridge::g_recording.announces == 1);

		String dump     = accessibility_bridge_dump_json(tmem);
		Object*? parsed = json::parse(tmem, dump);
		if (catch err = parsed)
		{
			test_support::fail("accessibility dump is not valid JSON");
			return;
		}
		Object* root   = parsed;
		String? status = root.get_string("status");
		if (catch err = status)
		{
			test_support::fail("accessibility dump missing status");
			return;
		}
		assert(status.compare_to("connected") == 0);
		String? adapter_name = root.get_string("adapter");
		if (catch err = adapter_name)
		{
			test_support::fail("accessibility dump missing adapter");
			return;
		}
		assert(adapter_name.compare_to("recording") == 0);
		Object*? tree_opt = root.get("tree");
		if (catch err = tree_opt)
		{
			test_support::fail("accessibility dump missing tree");
			return;
		}
		Object* tree    = tree_opt;
		int? node_count = tree.get_int("node_count");
		if (catch err = node_count)
		{
			test_support::fail("accessibility dump tree missing node_count");
			return;
		}
		assert(node_count == 2);
		accessibility_bridge_clear_adapter();
	};
}