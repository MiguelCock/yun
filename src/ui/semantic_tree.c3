module yun::ui;

import std::math::geometry;

fn int semantic_node_index(WidgetId id)
{
	if (id == 0) return -1;
	for (int i = 0; i < g_semantic_count; i++)
	{
		if (g_semantic_nodes[i].active && g_semantic_nodes[i].id == id) return i;
	}
	return -1;
}

fn SemanticNode* semantic_node_at(int index)
{
	if (index < 0 || index >= g_semantic_count) return null;
	if (!g_semantic_nodes[index].active) return null;
	return &g_semantic_nodes[index];
}

fn void semantic_reset()
{
	for (int i = 0; i < g_semantic_count; i++) g_semantic_nodes[i] = { };
	g_semantic_count = 0;
	for (int i = 0; i < g_semantic_pending_count; i++) g_semantic_pending[i] = { };
	g_semantic_pending_count = 0;
	g_semantic_frame = 0;
}

fn void semantic_begin_frame()
{
	for (int i = 0; i < g_semantic_count; i++) g_semantic_nodes[i] = { };
	g_semantic_count = 0;
	g_semantic_frame++;
	semantic_pending_expire();
}

fn int semantic_node_compare(SemanticNode* a, SemanticNode* b)
{
	if (a.order != b.order) return a.order < b.order ? -1 : 1;
	if (a.id != b.id) return a.id < b.id ? -1 : 1;
	return 0;
}

fn bool semantic_register(SemanticOptions options)
{
	if (options.id == 0 || options.role == SemanticRole.NONE) return false;
	int existing = semantic_node_index(options.id);
	int index    = existing;
	if (index < 0)
	{
		if (g_semantic_count >= SEMANTIC_MAX_NODES) return false;
		index = g_semantic_count;
		g_semantic_count++;
		g_semantic_nodes[index] = { };
	}
	SemanticNode* node = &g_semantic_nodes[index];
	node.active = true;
	node.id = options.id;
	node.scope = interaction_focus_scope();
	node.parent = options.parent == options.id ? 0 : options.parent;
	node.label_for = options.label_for == options.id ? 0 : options.label_for;
	node.controls = options.controls == options.id ? 0 : options.controls;
	node.order = options.order;
	node.role = options.role;
	node.states = options.states;
	node.actions = options.default_actions ? semantic_default_actions(options.role) : options.actions;
	node.derived_inert = false;
	node.bounds = options.bounds;
	node.world_space = options.world_space;
	char[32] fallback_key = { };
	String key            = options.key;
	if (key.len == 0 && existing >= 0 && node.key_len > 0) key = semantic_node_text(&node.key[0], node.key_len);
	if (key.len == 0) key = interaction_widget_name(options.id);
	if (key.len == 0) key = semantic_default_key(options.id, &fallback_key[0], 32);
	semantic_node_set_text(&node.key[0], &node.key_len, SEMANTIC_KEY_MAX, key);
	semantic_node_set_text(&node.name[0], &node.name_len, SEMANTIC_NAME_MAX, options.name);
	semantic_node_set_text(&node.value[0], &node.value_len, SEMANTIC_VALUE_MAX, options.value);
	semantic_node_set_text(&node.hint[0], &node.hint_len, SEMANTIC_HINT_MAX, options.hint);
	return true;
}

fn bool semantic_register_node(WidgetId id, SemanticRole role, String name, Rect bounds)
{
	SemanticOptions options = semantic_node_options(id, role, name, bounds);
	return semantic_register(options);
}

fn uint semantic_node_effective_states(SemanticNode* node)
{
	if (node == null || !node.active) return 0;
	uint states = node.states;
	if (node.derived_inert) states |= SEMANTIC_STATE_INERT;
	return states;
}

fn bool semantic_node_has_blocking_state(SemanticNode* node)
{
	uint states = semantic_node_effective_states(node);
	return (states & (SEMANTIC_STATE_DISABLED | SEMANTIC_STATE_INERT | SEMANTIC_STATE_HIDDEN | SEMANTIC_STATE_LOADING))
		!= 0;
}

fn uint semantic_effective_actions(SemanticNode* node)
{
	if (node == null || !node.active || semantic_node_has_blocking_state(node)) return 0;
	return node.actions;
}

fn void semantic_node_copy(SemanticNode* out, SemanticNode* node)
{
	*out = *node;
	out.states = semantic_node_effective_states(node);
	out.derived_inert = false;
	out.actions = semantic_effective_actions(node);
}

fn bool semantic_find(WidgetId id, SemanticNode* out)
{
	semantic_finalize();
	int index = semantic_node_index(id);
	if (index < 0) return false;
	if (out != null) semantic_node_copy(out, &g_semantic_nodes[index]);
	return true;
}

fn bool semantic_key_matches(SemanticNode* node, String key)
{
	if (node.key_len > 0 && semantic_node_text(&node.key[0], node.key_len).compare_to(key) == 0) return true;
	String target = interaction_widget_name(node.id);
	return target.len > 0 && target.compare_to(key) == 0;
}

fn bool semantic_find_key(String key, SemanticNode* out)
{
	semantic_finalize();
	if (key.len == 0) return false;
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active) continue;
		if (!semantic_key_matches(node, key)) continue;
		if (out != null) semantic_node_copy(out, node);
		return true;
	}
	return false;
}

fn bool semantic_key_exists(String key)
{
	if (key.len == 0) return false;
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active) continue;
		if (semantic_key_matches(node, key)) return true;
	}
	return false;
}

fn bool semantic_find_key_id(String key, WidgetId* out_id)
{
	semantic_finalize();
	if (key.len == 0) return false;
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active) continue;
		if (!semantic_key_matches(node, key)) continue;
		if (out_id != null) *out_id = node.id;
		return true;
	}
	return false;
}

fn void semantic_unregister(WidgetId id)
{
	int index = semantic_node_index(id);
	if (index < 0) return;
	for (int i = index + 1; i < g_semantic_count; i++)
	{
		g_semantic_nodes[i - 1] = g_semantic_nodes[i];
	}
	g_semantic_count--;
	g_semantic_nodes[g_semantic_count] = { };
}

fn bool semantic_node_prefix_matches(SemanticNode* node, String prefix)
{
	if (prefix.len == 0) return true;
	if (node.key_len > 0)
	{
		String key = semantic_node_text(&node.key[0], node.key_len);
		if (key.len >= prefix.len && key[0:prefix.len].compare_to(prefix) == 0) return true;
	}
	String target = interaction_widget_name(node.id);
	return target.len >= prefix.len && target[0:prefix.len].compare_to(prefix) == 0;
}

fn void semantic_unregister_prefix(String prefix)
{
	int write = 0;
	for (int i = 0; i < g_semantic_count; i++)
	{
		if (g_semantic_nodes[i].active && semantic_node_prefix_matches(&g_semantic_nodes[i], prefix)) continue;
		if (write != i) g_semantic_nodes[write] = g_semantic_nodes[i];
		write++;
	}
	for (int i = write; i < g_semantic_count; i++) g_semantic_nodes[i] = { };
	g_semantic_count = write;
}

fn int semantic_count()
{
	int count = 0;
	for (int i = 0; i < g_semantic_count; i++)
	{
		if (g_semantic_nodes[i].active) count++;
	}
	return count;
}

fn bool semantic_node_actionable(SemanticNode* node)
{
	return semantic_effective_actions(node) != 0;
}

fn int semantic_actionable_count()
{
	semantic_finalize();
	int count = 0;
	for (int i = 0; i < g_semantic_count; i++)
	{
		if (g_semantic_nodes[i].active && semantic_node_actionable(&g_semantic_nodes[i])) count++;
	}
	return count;
}

fn bool semantic_state_has(WidgetId id, uint state)
{
	semantic_finalize();
	SemanticNode node;
	if (!semantic_find(id, &node)) return false;
	return (node.states & state) != 0;
}

fn void semantic_set_state(WidgetId id, uint state, bool enabled)
{
	int index = semantic_node_index(id);
	if (index < 0) return;
	if (enabled)
	{
		g_semantic_nodes[index].states |= state;
	}
	else
	{
		g_semantic_nodes[index].states &= ~state;
	}
}

fn void semantic_set_value(WidgetId id, String value)
{
	int index = semantic_node_index(id);
	if (index < 0) return;
	semantic_node_set_text(
		&g_semantic_nodes[index].value[0],
		&g_semantic_nodes[index].value_len,
		SEMANTIC_VALUE_MAX,
		value
	);
}

fn void semantic_set_subtree_state(WidgetId root, uint state, bool enabled)
{
	if (root == 0 || state == 0) return;
	bool[SEMANTIC_MAX_NODES] marked = { };
	for (int i = 0; i < g_semantic_count; i++)
	{
		if (g_semantic_nodes[i].active && g_semantic_nodes[i].id == root)
		{
			marked[i] = true;
			break;
		}
	}
	bool changed = true;
	while (changed)
	{
		changed = false;
		for (int i = 0; i < g_semantic_count; i++)
		{
			if (!marked[i] || !g_semantic_nodes[i].active) continue;
			WidgetId child_parent = g_semantic_nodes[i].id;
			for (int j = 0; j < g_semantic_count; j++)
			{
				if (marked[j] || !g_semantic_nodes[j].active) continue;
				if (g_semantic_nodes[j].parent != child_parent) continue;
				marked[j] = true;
				changed = true;
			}
		}
	}
	for (int i = 0; i < g_semantic_count; i++)
	{
		if (!marked[i]) continue;
		if (enabled)
		{
			g_semantic_nodes[i].states |= state;
		}
		else
		{
			g_semantic_nodes[i].states &= ~state;
		}
	}
}

fn bool semantic_node_has_state(SemanticNode* node, uint state)
{
	return node != null && (semantic_node_effective_states(node) & state) != 0;
}

fn bool semantic_node_has_action(SemanticNode* node, uint action)
{
	return (semantic_effective_actions(node) & action) != 0;
}