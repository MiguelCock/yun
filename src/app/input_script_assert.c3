module yun;

import std::math;

fn bool input_script_assert_matches(Allocator allocator, VisualSnapshot* snap, InputScriptCommand* cmd, String* error)
{
	*error = "";
	switch (cmd.kind)
	{
		case ASSERT_MODE:
			if (!input_script_equals_ci(snap.ui_mode, cmd.value))
			{
				*error = string::format(allocator, "mode expected '%s', got '%s'", cmd.value, snap.ui_mode);
				return false;
			}
			return true;
		case ASSERT_THEME:
			if (snap.theme.compare_to(cmd.value) != 0)
			{
				*error = string::format(allocator, "theme expected '%s', got '%s'", cmd.value, snap.theme);
				return false;
			}
			return true;
		case ASSERT_CONTENT:
			if (!snap.has_focused_buffer || !snap.focused_buffer)
			{
				*error = "content requires a focused buffer";
				return false;
			}
			{
				String actual = snap.focused_buffer.slice(0, snap.focused_buffer.length(), allocator);
				if (actual.compare_to(cmd.text) != 0)
				{
					*error = string::format(allocator, "content expected '%s', got '%s'", cmd.text, actual);
					return false;
				}
			}
			return true;
		case ASSERT_SELECTED:
			return input_script_assert_card_value(
				allocator,
				snap.selected,
				snap.selected_name,
				cmd.value,
				"selected",
				error
			);
		case ASSERT_FOCUSED:
			return input_script_assert_card_value(
				allocator,
				snap.focused,
				snap.focused_name,
				cmd.value,
				"focused",
				error
			);
		case ASSERT_OVERLAY:
			bool found = false;
			bool actual = input_script_snapshot_overlay(snap, cmd.name, &found);
			if (!found)
			{
				*error = string::format(allocator, "unknown overlay '%s'", cmd.name);
				return false;
			}
			if (actual != cmd.flag)
			{
				*error = string::format(
					allocator,
					"overlay '%s' expected %s, got %s",
					cmd.name,
					cmd.flag ? "on" : "off",
					actual ? "on" : "off"
				);
				return false;
			}
			return true;
		case ASSERT_STATE:
			if (input_script_equals_ci(cmd.name, "mode") || input_script_equals_ci(cmd.name, "ui_mode"))
			{
				if (!input_script_equals_ci(snap.ui_mode, cmd.value))
				{
					*error = string::format(allocator, "state mode expected '%s', got '%s'", cmd.value, snap.ui_mode);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "camera_mode") || input_script_equals_ci(cmd.name, "camera"))
			{
				if (!input_script_equals_ci(snap.camera_mode, cmd.value))
				{
					*error = string::format(
						allocator,
						"state camera_mode expected '%s', got '%s'",
						cmd.value,
						snap.camera_mode
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "theme"))
			{
				if (snap.theme.compare_to(cmd.value) != 0)
				{
					*error = string::format(allocator, "state theme expected '%s', got '%s'", cmd.value, snap.theme);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "topbar") || input_script_equals_ci(cmd.name, "topbar_position"))
			{
				if (snap.topbar_position.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state topbar_position expected '%s', got '%s'",
						cmd.value,
						snap.topbar_position
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "selected"))
			{
				return input_script_assert_int_value(allocator, snap.selected, cmd.value, "state selected", error);
			}
			if (input_script_equals_ci(cmd.name, "selected_count"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.selected_count,
					cmd.value,
					"state selected_count",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "focused"))
			{
				return input_script_assert_int_value(allocator, snap.focused, cmd.value, "state focused", error);
			}
			if (input_script_equals_ci(cmd.name, "cards"))
			{
				return input_script_assert_int_value(allocator, snap.cards, cmd.value, "state cards", error);
			}
			if (input_script_equals_ci(cmd.name, "folders"))
			{
				return input_script_assert_int_value(allocator, snap.folders, cmd.value, "state folders", error);
			}
			if (input_script_equals_ci(cmd.name, "notifications"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.notifications,
					cmd.value,
					"state notifications",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "focused_dirty"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.focused_dirty,
					cmd.value,
					"state focused_dirty",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "findbar_open"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.findbar_open,
					cmd.value,
					"state findbar_open",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "find_replace_field"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.find_replace_field,
					cmd.value,
					"state find_replace_field",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "find_query"))
			{
				if (snap.find_query.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state find_query expected '%s', got '%s'",
						cmd.value,
						snap.find_query
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "find_replace"))
			{
				if (snap.find_replace.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state find_replace expected '%s', got '%s'",
						cmd.value,
						snap.find_replace
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "find_current"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.find_current,
					cmd.value,
					"state find_current",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "find_total"))
			{
				return input_script_assert_int_value(allocator, snap.find_total, cmd.value, "state find_total", error);
			}
			if (input_script_equals_ci(cmd.name, "ai_sessions"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_sessions,
					cmd.value,
					"state ai_sessions",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_active_session"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_active_session,
					cmd.value,
					"state ai_active_session",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_entries"))
			{
				return input_script_assert_int_value(allocator, snap.ai_entries, cmd.value, "state ai_entries", error);
			}
			if (input_script_equals_ci(cmd.name, "ai_streaming"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_streaming,
					cmd.value,
					"state ai_streaming",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_permissions"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_permissions,
					cmd.value,
					"state ai_permissions",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_proposals"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_proposals,
					cmd.value,
					"state ai_proposals",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_diff"))
			{
				return input_script_assert_bool_value(allocator, snap.ai_diff_open, cmd.value, "state ai_diff", error);
			}
			if (input_script_equals_ci(cmd.name, "ai_slash_open"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_slash_open,
					cmd.value,
					"state ai_slash_open",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_chooser_open"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_chooser_open,
					cmd.value,
					"state ai_chooser_open",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_context_menu_open"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_context_menu_open,
					cmd.value,
					"state ai_context_menu_open",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_renaming"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_renaming,
					cmd.value,
					"state ai_renaming",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_model"))
			{
				if (snap.ai_model.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state ai_model expected '%s', got '%s'",
						cmd.value,
						snap.ai_model
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "ai_variant"))
			{
				if (snap.ai_variant.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state ai_variant expected '%s', got '%s'",
						cmd.value,
						snap.ai_variant
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "selected_name"))
			{
				if (snap.selected_name.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state selected_name expected '%s', got '%s'",
						cmd.value,
						snap.selected_name
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "focused_name"))
			{
				if (snap.focused_name.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state focused_name expected '%s', got '%s'",
						cmd.value,
						snap.focused_name
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "vim_mode"))
			{
				if (!input_script_equals_ci(snap.vim_mode, cmd.value))
				{
					*error = string::format(
						allocator,
						"state vim_mode expected '%s', got '%s'",
						cmd.value,
						snap.vim_mode
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "vim_cursor"))
			{
				return input_script_assert_int_value(allocator, snap.vim_cursor, cmd.value, "state vim_cursor", error);
			}
			if (input_script_equals_ci(cmd.name, "vim_text"))
			{
				String actual_text = (String)snap.vim_text[0:snap.vim_text_len];
				if (actual_text.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state vim_text expected '%s', got '%s'",
						cmd.value,
						actual_text
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_visible"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.vim_bar_visible,
					cmd.value,
					"state vim_bar_visible",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_mode"))
			{
				return input_script_assert_text_value(
					allocator,
					&snap.vim_bar_mode[0],
					snap.vim_bar_mode_len,
					cmd.value,
					"state vim_bar_mode",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_pending"))
			{
				return input_script_assert_text_value(
					allocator,
					&snap.vim_bar_pending[0],
					snap.vim_bar_pending_len,
					cmd.value,
					"state vim_bar_pending",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_prompt"))
			{
				return input_script_assert_text_value(
					allocator,
					&snap.vim_bar_prompt[0],
					snap.vim_bar_prompt_len,
					cmd.value,
					"state vim_bar_prompt",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "vim_bar_message"))
			{
				return input_script_assert_text_value(
					allocator,
					&snap.vim_bar_message[0],
					snap.vim_bar_message_len,
					cmd.value,
					"state vim_bar_message",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_ghost"))
			{
				return input_script_assert_bool_value(
					allocator,
					snap.ai_ghost_visible,
					cmd.value,
					"state ai_ghost",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_ghost_cursor"))
			{
				return input_script_assert_int_value(
					allocator,
					snap.ai_ghost_cursor,
					cmd.value,
					"state ai_ghost_cursor",
					error
				);
			}
			if (input_script_equals_ci(cmd.name, "ai_ghost_text"))
			{
				String actual_ghost = (String)snap.ai_ghost_text[0:snap.ai_ghost_text_len];
				if (actual_ghost.compare_to(cmd.value) != 0)
				{
					*error = string::format(
						allocator,
						"state ai_ghost_text expected '%s', got '%s'",
						cmd.value,
						actual_ghost
					);
					return false;
				}
				return true;
			}
			if (input_script_equals_ci(cmd.name, "zoom"))
			{
				float expected = 0.0f;
				if (!input_script_parse_number_float(cmd.value, &expected))
				{
					*error = string::format(allocator, "state zoom expected finite number, got '%s'", cmd.value);
					return false;
				}
				if (math::abs(snap.zoom - expected) > 0.0005f)
				{
					*error = string::format(
						allocator,
						"state zoom expected %.3f, got %.3f",
						(double)expected,
						(double)snap.zoom
					);
					return false;
				}
				return true;
			}
			*error = string::format(allocator, "unknown state key '%s'", cmd.name);
			return false;
		default:
			*error = "not an assertion command";
			return false;
	}
}