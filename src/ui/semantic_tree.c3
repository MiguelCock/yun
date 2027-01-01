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
}
fn void semantic_begin_frame()
{
	for (int i = 0; i < g_semantic_count; i++) g_semantic_nodes[i] = { };
	g_semantic_count = 0;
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
	node.parent = options.parent == options.id ? 0 : options.parent;
	node.label_for = options.label_for == options.id ? 0 : options.label_for;
	node.controls = options.controls == options.id ? 0 : options.controls;
	node.order = options.order;
	node.role = options.role;
	node.states = options.states;
	node.actions = options.actions != 0 ? options.actions : semantic_default_actions(options.role);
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
fn uint semantic_effective_actions(SemanticNode* node)
{
	if (node == null || !node.active || semantic_node_has_blocking_state(node)) return 0;
	return node.actions;
}
fn void semantic_node_copy(SemanticNode* out, SemanticNode* node)
{
	*out = *node;
	out.actions = semantic_effective_actions(node);
}
fn bool semantic_find(WidgetId id, SemanticNode* out)
{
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
fn bool semantic_node_has_blocking_state(SemanticNode* node)
{
	return (node.states
		& (SEMANTIC_STATE_DISABLED | SEMANTIC_STATE_INERT | SEMANTIC_STATE_HIDDEN | SEMANTIC_STATE_LOADING))
		!= 0;
}
fn bool semantic_node_actionable(SemanticNode* node)
{
	return semantic_effective_actions(node) != 0;
}
fn void semantic_finalize()
{
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active) continue;
		if (interaction_focused_on(node.id)) node.states |= SEMANTIC_STATE_FOCUSED;
		if (interaction_is_hovered(node.id)) node.states |= SEMANTIC_STATE_HOVERED;
		if (interaction_is_pressed(node.id)) node.states |= SEMANTIC_STATE_PRESSED;
		if (interaction_pointer_captured_by(node.id)) node.states |= SEMANTIC_STATE_DRAGGING;
		if (node.states & SEMANTIC_STATE_MODAL)
		{
			if (interaction_focus_scope() != 0) node.states |= SEMANTIC_STATE_ACTIVE;
		}
	}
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
fn int semantic_focus_order(WidgetId* out, int max_out)
{
	semantic_finalize();
	if (out == null || max_out <= 0) return 0;
	int[SEMANTIC_MAX_NODES] order;
	int count = 0;
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active) continue;
		if (!semantic_node_actionable(node)) continue;
		if ((semantic_effective_actions(node) & SEMANTIC_ACTION_FOCUS) == 0) continue;
		order[count] = i;
		count++;
	}
	for (int i = 1; i < count; i++)
	{
		int current = order[i];
		int j       = i - 1;
		while (j >= 0 && semantic_node_compare(&g_semantic_nodes[current], &g_semantic_nodes[order[j]]) < 0)
		{
			order[j + 1] = order[j];
			j--;
		}
		order[j + 1] = current;
	}
	int written = 0;
	for (int i = 0; i < count && written < max_out; i++)
	{
		out[written] = g_semantic_nodes[order[i]].id;
		written++;
	}
	return written;
}
fn int semantic_focus_order_count()
{
	semantic_finalize();
	int count = 0;
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active || !semantic_node_actionable(node)) continue;
		if ((semantic_effective_actions(node) & SEMANTIC_ACTION_FOCUS) != 0) count++;
	}
	return count;
}
fn WidgetId semantic_focus_next(bool backward = false)
{
	WidgetId[SEMANTIC_MAX_NODES] order;
	int count = semantic_focus_order(&order[0], SEMANTIC_MAX_NODES);
	if (count <= 0) return 0;
	WidgetId current =  interaction_focused();
	int index        = -1;
	for (int i = 0; i < count; i++)
	{
		if (order[i] == current)
		{
			index = i;
			break;
		}
	}
	int next;
	if (index < 0)
	{
		next = backward ? count - 1 : 0;
	}
	else if (backward)
	{
		next = index == 0 ? count - 1 : index - 1;
	}
	else
	{
		next = index + 1 >= count ? 0 : index + 1;
	}
	interaction_focus_set(order[next]);
	return order[next];
}
fn bool semantic_action_validate(SemanticNode* node, uint action)
{
	if (!semantic_node_actionable(node)) return false;
	return (semantic_effective_actions(node) & action) != 0;
}
fn void semantic_pending_enqueue(WidgetId id, uint action)
{
	for (int i = 0; i < g_semantic_pending_count; i++)
	{
		if (g_semantic_pending[i].id == id && g_semantic_pending[i].action == action) return;
	}
	if (g_semantic_pending_count >= SEMANTIC_MAX_PENDING)
	{
		for (int i = 1; i < g_semantic_pending_count; i++)
		{
			g_semantic_pending[i - 1] = g_semantic_pending[i];
		}
		g_semantic_pending_count--;
	}
	g_semantic_pending[g_semantic_pending_count] = { .id = id, .action = action };
	g_semantic_pending_count++;
}
fn bool semantic_perform_action(WidgetId id, uint action)
{
	if (action == 0 || (action & (action - 1)) != 0) return false;
	semantic_finalize();
	int index = semantic_node_index(id);
	if (index < 0) return false;
	SemanticNode* node = &g_semantic_nodes[index];
	if (!semantic_action_validate(node, action)) return false;
	if (action == SEMANTIC_ACTION_FOCUS)
	{
		interaction_focus_set(id);
		return true;
	}
	if (action == SEMANTIC_ACTION_COPY)
	{
		String value = semantic_node_text(&node.value[0], node.value_len);
		if (value.len == 0) return false;
		return clipboard_copy_text(value);
	}
	semantic_pending_enqueue(id, action);
	return true;
}
fn bool semantic_perform_action_key(String key, uint action)
{
	WidgetId id;
	if (!semantic_find_key_id(key, &id)) return false;
	return semantic_perform_action(id, action);
}
fn void semantic_consume_actions(WidgetId id, uint mask)
{
	int write = 0;
	for (int i = 0; i < g_semantic_pending_count; i++)
	{
		if (g_semantic_pending[i].id == id && (g_semantic_pending[i].action & mask) != 0) continue;
		if (write != i) g_semantic_pending[write] = g_semantic_pending[i];
		write++;
	}
	for (int i = write; i < g_semantic_pending_count; i++) g_semantic_pending[i] = { };
	g_semantic_pending_count = write;
}
fn bool semantic_take_action(WidgetId id, uint mask)
{
	if (id == 0 || mask == 0) return false;
	for (int i = 0; i < g_semantic_pending_count; i++)
	{
		if (g_semantic_pending[i].id != id || (g_semantic_pending[i].action & mask) == 0) continue;
		uint action = g_semantic_pending[i].action;
		for (int j = i + 1; j < g_semantic_pending_count; j++)
		{
			g_semantic_pending[j - 1] = g_semantic_pending[j];
		}
		g_semantic_pending_count--;
		g_semantic_pending[g_semantic_pending_count] = { };
		(void)action;
		return true;
	}
	return false;
}
fn int semantic_pending_action_count()
{
	return g_semantic_pending_count;
}
fn bool semantic_node_has_state(SemanticNode* node, uint state)
{
	return node != null && (node.states & state) != 0;
}
fn bool semantic_node_has_action(SemanticNode* node, uint action)
{
	return (semantic_effective_actions(node) & action) != 0;
}
fn ulong semantic_tree_signature()
{
	semantic_finalize();
	ulong hash = 14695981039346656037;
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active) continue;
		hash = (hash ^ (ulong)node.id) * 1099511628211;
		hash = (hash ^ (ulong)node.parent) * 1099511628211;
		hash = (hash ^ (ulong)node.label_for) * 1099511628211;
		hash = (hash ^ (ulong)node.controls) * 1099511628211;
		hash = (hash ^ (ulong)(int)node.role) * 1099511628211;
		hash = (hash ^ (ulong)node.states) * 1099511628211;
		hash = (hash ^ (ulong)node.actions) * 1099511628211;
		hash = (hash ^ (ulong)node.order) * 1099511628211;
		hash = (hash ^ (ulong)(node.world_space ? 1 : 0)) * 1099511628211;
		hash = (hash ^ (ulong)(long)(node.bounds.x * 16.0f)) * 1099511628211;
		hash = (hash ^ (ulong)(long)(node.bounds.y * 16.0f)) * 1099511628211;
		hash = (hash ^ (ulong)(long)(node.bounds.width * 16.0f)) * 1099511628211;
		hash = (hash ^ (ulong)(long)(node.bounds.height * 16.0f)) * 1099511628211;
		for (int k = 0; k < node.key_len; k++) hash = (hash ^ (ulong)(int)(node.key[k] & 0xFF)) * 1099511628211;
		for (int k = 0; k < node.name_len; k++) hash = (hash ^ (ulong)(int)(node.name[k] & 0xFF)) * 1099511628211;
		for (int k = 0; k < node.value_len; k++) hash = (hash ^ (ulong)(int)(node.value[k] & 0xFF)) * 1099511628211;
		for (int k = 0; k < node.hint_len; k++) hash = (hash ^ (ulong)(int)(node.hint[k] & 0xFF)) * 1099511628211;
	}
	return hash;
}