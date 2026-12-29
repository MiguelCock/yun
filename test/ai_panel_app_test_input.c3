module yun @test;

import raylib6::rl;
import yun::input;
import yun::ai;
import yun::config;
import yun::editor;
import yun::notify;
import yun::project;
import yun::settings;
import yun::test_support;

fn void test_ai_panel_app_diff_modal_prompt_block_and_reopen()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-diff-modal");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		String base = "module a;\nfn int one() { return 1; }\n";
		String next = "module a;\nfn int one() { return 2; }\n";
		int a_idx   = test_support::project_add_file(&project, &tmp, "a.c3", base);
		project.focus(a_idx);
		project.cards[a_idx].open = true;
		editor::ensure_buffer(&project.cards[a_idx], project.allocator);
		project.set_editor_metrics(editor::default_metrics());
		config::Config config;
		config.init(mem);
		defer config.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		bool content_changed = false;
		App app = {
			.project = &project,
			.config = &config,
			.notifier = &notifier,
			.metrics = editor::default_metrics(),
			.content_changed = &content_changed,
			.ai = &service,
			.ai_panel = &panel,
		};
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat") == 0);
		AiPanelSession* session = panel.active_session();
		AiProposal proposal;
		proposal.init(panel.allocator);
		ai::ai_proposal_add_file(panel.allocator, &proposal, "a.c3", base, next);
		assert(panel.add_proposal(session.id, "Fix", proposal) == 0);
		assert(panel.show_diff);
		panel.prompt_set("base");
		test_support::input_type_text("z");
		assert(ai_panel_handle_keyboard(&app, 1.0));
		assert(panel.prompt.compare_to("base") == 0);
		assert(panel.show_diff);
		assert(panel.proposals.get(0).status == AiProposalStatus.PENDING);

		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(ai_panel_handle_keyboard(&app, 1.1));
		assert(!panel.show_diff);
		assert(panel.proposals.len() == 1);
		assert(panel.proposals.get(0).status == AiProposalStatus.PENDING);
		assert(!project.cards[a_idx].dirty);

		test_support::input_type_text("q");
		assert(ai_panel_handle_keyboard(&app, 1.2));
		assert(panel.prompt.compare_to("baseq") == 0);

		test_support::input_press_key(rl::RLKeyboardKey.D, true, true, false);
		assert(ai_panel_handle_keyboard(&app, 1.3));
		assert(panel.show_diff);
		assert(panel.selected_proposal == 0);

		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(ai_panel_handle_keyboard(&app, 1.4));
		assert(!panel.show_diff);
		s.set_bool(settings::SettingId.AI_ENABLED, false, settings::SettingLayer.GLOBAL);
		service.apply_settings(&s, (String)project.root);
		ai_panel_after_service_update(&panel, &service, 1500);
		assert(!service.enabled());
		panel.show_diff = true;
		test_support::input_press_key(rl::RLKeyboardKey.ENTER);
		assert(!ai_panel_handle_keyboard(&app, 2.0));
		assert(!panel.show_diff);
		assert(panel.proposals.get(0).status == AiProposalStatus.PENDING);
		assert(project.cards[a_idx].buffer.slice(0, project.cards[a_idx].buffer.length(), tmem).compare_to(base) == 0);
		assert(!ai_panel_apply_proposal(&app, 0, 2.1));
		assert(!ai_panel_undo_proposal(&app, 0, 2.2));
		assert(panel.proposals.get(0).status == AiProposalStatus.PENDING);

		AcpPermissionRequest* request = ai::acp_permission_new(panel.allocator);
		request.rpc_id.number = 123;
		ai::ai_str_set(&request.title, panel.allocator, "Disabled permission");
		panel.permissions.push({ .id = 123, .request = request, .session_id = session.id });
		panel.permission_selected = 0;
		assert(!panel.respond_selected_permission(&service, AiPermissionChoice.ALLOW_ONCE, 2300));
		assert(panel.permissions.len() == 1);
		ai_panel_command_stop(&app, 2.4);
		assert(panel.permissions.len() == 0);
		assert(!panel.show_diff);
		assert(panel.proposals.len() == 1);
	};
}

fn void test_ai_panel_app_outside_click_unfocuses_without_consuming()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_ui();
		AiPanel panel;
		panel.init(tmem);
		defer panel.destroy();
		panel.visible = true;
		panel.focused = true;
		App app = { .ai_panel = &panel };
		InputState previous;
		InputState current;
		previous.reset();
		current.reset();
		assert(current.move_mouse(500.0f, 500.0f));
		assert(current.set_mouse_button(rl::RLMouseButton.LEFT, true));
		InputSnapshot snapshot = input::input_snapshot_from_state(&current, &previous);
		input::virtual_begin_frame(snapshot);
		ai_panel_update_focused(&app, 1.0);
		assert(!panel.focused);
		assert(!panel.consumed);
	};
}

fn void test_ai_panel_app_pending_proposal_cycle_and_reopen()
{
	@pool()
	{
		defer input::virtual_activate(false);
		defer test_support::reset_lsp();
		defer test_support::reset_editor();
		defer test_support::reset_ui();
		test_support::TempDir tmp = test_support::temp_dir(tmem, "ai-panel-cycle");
		defer test_support::temp_dir_cleanup(&tmp);
		project::Project project;
		test_support::init_project(&project, mem, tmp.path);
		defer project.destroy();
		String base = "module a;\nfn int one() { return 1; }\n";
		int a_idx   = test_support::project_add_file(&project, &tmp, "a.c3", base);
		project.focus(a_idx);
		project.cards[a_idx].open = true;
		editor::ensure_buffer(&project.cards[a_idx], project.allocator);
		project.set_editor_metrics(editor::default_metrics());
		config::Config config;
		config.init(mem);
		defer config.destroy();
		settings::Settings s;
		s.init(mem);
		defer s.destroy();
		s.set_bool(settings::SettingId.AI_ENABLED, true, settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_PROVIDER, "openai-compatible", settings::SettingLayer.GLOBAL);
		s.set_string(settings::SettingId.AI_MODEL, "local-test", settings::SettingLayer.GLOBAL);
		AiService service;
		service.init(mem);
		defer service.destroy();
		service.apply_settings(&s, (String)project.root);
		AiPanel panel;
		panel.init(mem);
		defer panel.destroy();
		panel.open();
		notify::Notifier notifier;
		notifier.init(mem);
		defer notifier.destroy();
		bool content_changed = false;
		App app = {
			.project = &project,
			.config = &config,
			.notifier = &notifier,
			.metrics = editor::default_metrics(),
			.content_changed = &content_changed,
			.ai = &service,
			.ai_panel = &panel,
		};
		assert(panel.new_session(service.runtime_config(), AiPanelMode.MODEL, "Chat") == 0);
		AiPanelSession* session = panel.active_session();
		AiProposal first;
		first.init(panel.allocator);
		ai::ai_proposal_add_file(panel.allocator, &first, "a.c3", base, "module a;\nfn int one() { return 2; }\n");
		assert(panel.add_proposal(session.id, "First", first) == 0);
		AiProposal second;
		second.init(panel.allocator);
		ai::ai_proposal_add_file(panel.allocator, &second, "a.c3", base, "module a;\nfn int one() { return 3; }\n");
		assert(panel.add_proposal(session.id, "Second", second) == 1);
		assert(panel.selected_proposal == 1);
		assert(panel.show_diff);

		test_support::input_press_key(rl::RLKeyboardKey.ESCAPE);
		assert(ai_panel_handle_keyboard(&app, 1.0));
		assert(!panel.show_diff);
		assert(panel.selected_proposal == 1);

		test_support::input_press_key(rl::RLKeyboardKey.D, true, true, false);
		assert(ai_panel_handle_keyboard(&app, 1.1));
		assert(panel.show_diff && panel.selected_proposal == 1);
		assert(panel.active_proposal().title.compare_to("Second") == 0);

		test_support::input_press_key(rl::RLKeyboardKey.D, true, true, false);
		assert(ai_panel_handle_keyboard(&app, 1.2));
		assert(panel.show_diff && panel.selected_proposal == 0);
		assert(panel.active_proposal().title.compare_to("First") == 0);

		test_support::input_press_key(rl::RLKeyboardKey.D, true, true, false);
		assert(ai_panel_handle_keyboard(&app, 1.3));
		assert(panel.show_diff && panel.selected_proposal == 1);

		assert(ai_panel_reject_proposal(&app, 1));
		assert(panel.proposals.get(1).status == AiProposalStatus.REJECTED);
		assert(!panel.show_diff);
		test_support::input_press_key(rl::RLKeyboardKey.D, true, true, false);
		assert(ai_panel_handle_keyboard(&app, 1.4));
		assert(panel.show_diff && panel.selected_proposal == 0);
		assert(panel.active_proposal().status == AiProposalStatus.PENDING);

		assert(ai_panel_apply_proposal(&app, 0, 1.5));
		assert(panel.proposals.get(0).status == AiProposalStatus.APPLIED);
		assert(ai_panel_undo_proposal(&app, 0, 1.6));
		assert(panel.proposals.get(0).status == AiProposalStatus.UNDONE);
		panel.show_diff = false;
		ai_panel_open_latest_proposal(&panel);
		assert(panel.show_diff && panel.active_proposal() != null);
		assert(panel.selected_proposal == 1);
		assert(panel.proposals.get(panel.selected_proposal).status == AiProposalStatus.REJECTED);
	};
}