module yun::ui;

alias InteractionScope = WidgetId;

fn InteractionScope interaction_focus_scope()
{
	if (g_interaction.scope_count <= 0) return 0;
	return g_interaction.scopes[g_interaction.scope_count - 1].token;
}

fn WidgetId interaction_focused()
{
	return g_interaction.focused;
}

fn bool interaction_focused_on(WidgetId id)
{
	return id != 0 && g_interaction.focused == id;
}

fn void interaction_focus_set(WidgetId id)
{
	g_interaction.focused = id;
	g_interaction.semantic_focus = false;
}

fn void interaction_focus_set_semantic(WidgetId id)
{
	g_interaction.focused = id;
	g_interaction.semantic_focus = true;
}

fn bool interaction_take_semantic_focus()
{
	bool value = g_interaction.semantic_focus;
	g_interaction.semantic_focus = false;
	return value;
}

fn void interaction_focus_clear()
{
	g_interaction.focused = 0;
	g_interaction.semantic_focus = false;
}

fn void interaction_focus_register(WidgetId id, int order = 0)
{
	if (id == 0) return;
	InteractionScope scope = interaction_focus_scope();
	for (int i = 0; i < g_interaction.focus_count; i++)
	{
		if (g_interaction.focus_entries[i].id == id)
		{
			g_interaction.focus_entries[i].scope = scope;
			g_interaction.focus_entries[i].order = order;
			return;
		}
	}
	if (g_interaction.focus_count >= INTERACTION_MAX_FOCUS) return;
	g_interaction.focus_entries[g_interaction.focus_count] = {
		.id = id,
		.scope = scope,
		.order = order,
	};
	g_interaction.focus_count++;
}

fn void interaction_focus_unregister(WidgetId id)
{
	int write = 0;
	for (int i = 0; i < g_interaction.focus_count; i++)
	{
		if (g_interaction.focus_entries[i].id == id) continue;
		if (write != i) g_interaction.focus_entries[write] = g_interaction.focus_entries[i];
		write++;
	}
	g_interaction.focus_count = write;
}

fn bool interaction_focus_before(InteractionFocusEntry a, InteractionFocusEntry b)
{
	if (a.order != b.order) return a.order < b.order;
	return a.id < b.id;
}

fn WidgetId interaction_focus_next(bool backward = false)
{
	InteractionScope scope =  interaction_focus_scope();
	int current            = -1;
	for (int i = 0; i < g_interaction.focus_count; i++)
	{
		if (g_interaction.focus_entries[i].scope == scope && g_interaction.focus_entries[i].id == g_interaction.focused)
		{
			current = i;
			break;
		}
	}
	int pick = -1;
	if (current < 0)
	{
		for (int i = 0; i < g_interaction.focus_count; i++)
		{
			if (g_interaction.focus_entries[i].scope != scope) continue;
			if (pick < 0)
			{
				pick = i;
			}
			else if (backward)
			{
				if (interaction_focus_before(g_interaction.focus_entries[pick], g_interaction.focus_entries[i]))
				{
					pick = i;
				}
			}
			else if (interaction_focus_before(g_interaction.focus_entries[i], g_interaction.focus_entries[pick]))
			{
				pick = i;
			}
		}
	}
	if (current >= 0)
	{
		InteractionFocusEntry cur = g_interaction.focus_entries[current];
		for (int i = 0; i < g_interaction.focus_count; i++)
		{
			if (i == current || g_interaction.focus_entries[i].scope != scope) continue;
			InteractionFocusEntry entry = g_interaction.focus_entries[i];
			if (!backward)
			{
				if (!interaction_focus_before(cur, entry)) continue;
				if (pick < 0 || interaction_focus_before(entry, g_interaction.focus_entries[pick])) pick = i;
			}
			else
			{
				if (!interaction_focus_before(entry, cur)) continue;
				if (pick < 0 || interaction_focus_before(g_interaction.focus_entries[pick], entry)) pick = i;
			}
		}
		if (pick < 0)
		{
			for (int i = 0; i < g_interaction.focus_count; i++)
			{
				if (g_interaction.focus_entries[i].scope != scope) continue;
				if (pick < 0)
				{
					pick = i;
				}
				else if (backward)
				{
					if (interaction_focus_before(g_interaction.focus_entries[pick], g_interaction.focus_entries[i]))
					{
						pick = i;
					}
				}
				else if (interaction_focus_before(g_interaction.focus_entries[i], g_interaction.focus_entries[pick]))
				{
					pick = i;
				}
			}
		}
	}
	if (pick >= 0)
	{
		g_interaction.focused = g_interaction.focus_entries[pick].id;
		g_interaction.semantic_focus = false;
	}
	return g_interaction.focused;
}

fn WidgetId interaction_focus_activation()
{
	if (!g_interaction.input.enter_pressed) return 0;
	return g_interaction.focused;
}

fn bool interaction_focus_handle_input()
{
	if (g_interaction.input.escape_pressed && g_interaction.scope_count > 0)
	{
		InteractionScope token = g_interaction.scopes[g_interaction.scope_count - 1].token;
		interaction_focus_release(token);
		return true;
	}
	if (g_interaction.input.tab_pressed)
	{
		interaction_focus_next(g_interaction.input.shift_down);
		return true;
	}
	return interaction_focus_activation() != 0;
}

fn InteractionScope interaction_focus_capture_overlay()
{
	if (g_interaction.scope_count >= INTERACTION_MAX_SCOPES) return 0;
	ulong token = g_interaction.next_scope_token + 1;
	if (token == 0) token = 1;
	g_interaction.next_scope_token = token;
	g_interaction.scopes[g_interaction.scope_count] = {
		.token = token,
		.saved_focus = g_interaction.focused,
	};
	g_interaction.scope_count++;
	g_interaction.focused = 0;
	g_interaction.semantic_focus = false;
	g_interaction.hovered = 0;
	g_interaction.hovered_order = INTERACTION_DEFAULT_ORDER;
	g_interaction.captured = 0;
	g_interaction.capture_button = 0;
	g_interaction.press_origin = 0;
	g_interaction.click_target = 0;
	return token;
}

fn void interaction_focus_release(InteractionScope token)
{
	if (token == 0 || g_interaction.scope_count <= 0) return;
	int index = -1;
	for (int i = 0; i < g_interaction.scope_count; i++)
	{
		if (g_interaction.scopes[i].token == token)
		{
			index = i;
			break;
		}
	}
	if (index < 0) return;
	InteractionScopeEntry entry = g_interaction.scopes[index];
	g_interaction.semantic_focus = false;
	if (index == g_interaction.scope_count - 1)
	{
		g_interaction.scope_count--;
		g_interaction.focused = entry.saved_focus;
	}
	else
	{
		g_interaction.scopes[index + 1].saved_focus = entry.saved_focus;
		for (int i = index + 1; i < g_interaction.scope_count; i++)
		{
			g_interaction.scopes[i - 1] = g_interaction.scopes[i];
		}
		g_interaction.scope_count--;
	}
	int write = 0;
	for (int i = 0; i < g_interaction.focus_count; i++)
	{
		if (g_interaction.focus_entries[i].scope == token) continue;
		if (write != i) g_interaction.focus_entries[write] = g_interaction.focus_entries[i];
		write++;
	}
	g_interaction.focus_count = write;
}