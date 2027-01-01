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
	AccessibilityEnvironment session_env = { .no_at_bridge = false, .session_bus = true };
	accessibility_bridge_reset_with_environment(session_env);
	AccessibilityPlatform platform = accessibility_bridge_platform();
	if (platform == AccessibilityPlatform.LINUX)
	{
		assert(accessibility_bridge_status() == AccessibilityBridgeStatus.UNAVAILABLE);
		AccessibilityCapabilities caps = accessibility_bridge_capabilities();
		assert(caps.session_bus && !caps.atspi);
		assert(accessibility_bridge_detail().contains("not implemented"));
	}
	else
	{
		assert(accessibility_bridge_status() == AccessibilityBridgeStatus.UNSUPPORTED);
	}
	accessibility_bridge_reset_with_environment({ .no_at_bridge = true, .session_bus = true });
	AccessibilityCapabilities no_bridge_caps = accessibility_bridge_capabilities();
	assert(no_bridge_caps.semantic_tree && no_bridge_caps.actions && no_bridge_caps.announcements
		&& no_bridge_caps.focus_tracking);
	assert(!no_bridge_caps.native_transport && !no_bridge_caps.session_bus && !no_bridge_caps.atspi);
	if (platform == AccessibilityPlatform.LINUX)
	{
		assert(accessibility_bridge_status() == AccessibilityBridgeStatus.UNAVAILABLE);
		assert(accessibility_bridge_detail().contains("NO_AT_BRIDGE"));
	}
	accessibility_bridge_reset_with_environment({ .no_at_bridge = false, .session_bus = false });
	assert(!accessibility_bridge_capabilities().session_bus);
	if (platform == AccessibilityPlatform.LINUX)
	{
		assert(accessibility_bridge_detail().contains("no AT-SPI session bus"));
	}

	accessibility_bridge_reset_with_environment(session_env);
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
	accessibility_bridge_set_enabled(false);
	assert(test_semantics_bridge::g_recording.disconnected);
	assert(!test_semantics_bridge::g_recording.connected);
	assert(!accessibility_bridge_has_consumer());
	assert(accessibility_bridge_status() == AccessibilityBridgeStatus.DISABLED);
	accessibility_bridge_set_enabled(true);
	assert(test_semantics_bridge::g_recording.connected);
	assert(accessibility_bridge_has_consumer());
	assert(accessibility_bridge_status() == AccessibilityBridgeStatus.CONNECTED);
	assert(accessibility_bridge_adapter_name().compare_to("recording") == 0);
	accessibility_bridge_set_enabled(false);
	test_semantics_bridge::g_recording.fail_connect = true;
	accessibility_bridge_set_enabled(true);
	assert(!test_semantics_bridge::g_recording.connected);
	assert(!accessibility_bridge_has_consumer());
	assert(accessibility_bridge_status() == AccessibilityBridgeStatus.UNAVAILABLE);
	assert(accessibility_bridge_detail().contains("connect failed"));
	test_semantics_bridge::g_recording.fail_connect = false;
	assert(accessibility_bridge_set_adapter(adapter));
	assert(test_semantics_bridge::g_recording.connected);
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
		accessibility_bridge_reset_with_environment({ .no_at_bridge = false, .session_bus = true });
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
		Object*? caps_opt = root.get("capabilities");
		if (catch err = caps_opt)
		{
			test_support::fail("accessibility dump missing capabilities");
			return;
		}
		Object* caps_obj    = caps_opt;
		bool? semantic_tree = caps_obj.get_bool("semantic_tree");
		if (catch err = semantic_tree)
		{
			test_support::fail("accessibility dump missing semantic_tree capability");
			return;
		}
		assert(semantic_tree == accessibility_bridge_capabilities().semantic_tree);
		bool? atspi_cap = caps_obj.get_bool("atspi");
		if (catch err = atspi_cap)
		{
			test_support::fail("accessibility dump missing atspi capability");
			return;
		}
		assert(!atspi_cap);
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

fn void test_accessibility_bridge_reconnect_rejection_and_escaping()
{
	@pool()
	{
		test_support::reset_ui();
		defer test_support::reset_ui();
		accessibility_bridge_reset_with_environment({ .no_at_bridge = false, .session_bus = true });
		ui::interaction_reset();
		ui::WidgetId id             = ui::interaction_widget_id((uint)ui::InteractionLayer.PANEL, 52);
		Rect bounds                 = { 0.0f, 0.0f, 40.0f, 20.0f };
		ui::SemanticOptions options = ui::semantic_node_options(id, ui::SemanticRole.BUTTON, "Reconnect", bounds);
		options.key = "reconnect";
		options.actions = ui::SEMANTIC_ACTION_ACTIVATE;
		assert(ui::semantic_register(options));
		accessibility_bridge_sync();
		test_semantics_bridge::g_recording = { };
		AccessibilityAdapter first = test_semantics_bridge::recording_adapter(
			&test_semantics_bridge::g_recording,
			"first"
		);
		assert(accessibility_bridge_set_adapter(first));
		accessibility_bridge_sync();
		assert(test_semantics_bridge::g_recording.updates == 1);
		assert(test_semantics_bridge::g_recording.last_revision == 1);
		accessibility_bridge_clear_adapter();
		test_semantics_bridge::reset_recording(&test_semantics_bridge::g_recording);
		AccessibilityAdapter second = test_semantics_bridge::recording_adapter(
			&test_semantics_bridge::g_recording,
			"second"
		);
		assert(accessibility_bridge_set_adapter(second));
		accessibility_bridge_sync();
		assert(test_semantics_bridge::g_recording.updates == 1);
		assert(test_semantics_bridge::g_recording.last_revision == 2);
		assert(test_semantics_bridge::g_recording.last_nodes == 1);
		accessibility_bridge_clear_adapter();

		test_semantics_bridge::reset_recording(&test_semantics_bridge::g_recording);
		AccessibilityAdapter rejecting = test_semantics_bridge::recording_adapter(
			&test_semantics_bridge::g_recording,
			"rejecting"
		);
		test_semantics_bridge::g_recording.fail_update = true;
		assert(accessibility_bridge_set_adapter(rejecting));
		accessibility_bridge_sync();
		assert(test_semantics_bridge::g_recording.updates == 0);
		assert(test_semantics_bridge::g_recording.update_attempts == 1);
		assert(accessibility_bridge_rejected_update_count() == 1);
		accessibility_bridge_sync();
		assert(test_semantics_bridge::g_recording.update_attempts == 2);
		test_semantics_bridge::g_recording.fail_update = false;
		accessibility_bridge_sync();
		assert(test_semantics_bridge::g_recording.updates == 1);
		assert(test_semantics_bridge::g_recording.last_revision == 3);
		assert(accessibility_bridge_update_count() == 3);
		assert(accessibility_bridge_rejected_update_count() == 2);

		String adapter_name = "esc\"ape\\line\n";
		AccessibilityAdapter escaped = test_semantics_bridge::recording_adapter(
			&test_semantics_bridge::g_recording,
			adapter_name
		);
		assert(accessibility_bridge_set_adapter(escaped));
		accessibility_bridge_detail_set("detail \"q\" \\ \n");
		String dump     = accessibility_bridge_dump_json(tmem);
		Object*? parsed = json::parse(tmem, dump);
		if (catch err = parsed)
		{
			test_support::fail("escaped accessibility dump is not valid JSON");
			return;
		}
		Object* root        = parsed;
		String? parsed_name = root.get_string("adapter");
		if (catch err = parsed_name)
		{
			test_support::fail("escaped dump missing adapter");
			return;
		}
		assert(parsed_name.compare_to(adapter_name) == 0);
		String? parsed_detail = root.get_string("detail");
		if (catch err = parsed_detail)
		{
			test_support::fail("escaped dump missing detail");
			return;
		}
		assert(parsed_detail.compare_to("detail \"q\" \\ \n") == 0);
		accessibility_bridge_clear_adapter();
	};
}