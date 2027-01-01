module yun::ui;

fn bool semantic_focus_entry_for(WidgetId id, WidgetId* out_scope)
{
	for (int i = 0; i < g_interaction.focus_count; i++)
	{
		if (g_interaction.focus_entries[i].id != id) continue;
		if (out_scope != null) *out_scope = g_interaction.focus_entries[i].scope;
		return true;
	}
	return false;
}

fn bool semantic_focus_eligible(int index)
{
	if (index < 0 || index >= g_semantic_count) return false;
	SemanticNode* node = &g_semantic_nodes[index];
	if (!node.active || !semantic_node_actionable(node)) return false;
	if ((semantic_effective_actions(node) & SEMANTIC_ACTION_FOCUS) == 0) return false;
	WidgetId current_scope = interaction_focus_scope();
	if (node.scope != current_scope) return false;
	WidgetId scope;
	if (semantic_focus_entry_for(node.id, &scope))
	{
		if (scope != current_scope) return false;
	}
	return true;
}

fn bool semantic_focus_eligible_id(WidgetId id)
{
	return semantic_focus_eligible(semantic_node_index(id));
}

fn void semantic_focus_apply(WidgetId id)
{
	int index = semantic_node_index(id);
	if (index < 0) return;
	int order = g_semantic_nodes[index].order;
	WidgetId scope;
	if (!semantic_focus_entry_for(id, &scope) || scope != interaction_focus_scope())
	{
		interaction_focus_register(id, order);
	}
	interaction_focus_set_semantic(id);
}

fn int semantic_focus_order(WidgetId* out, int max_out)
{
	semantic_finalize();
	if (out == null || max_out <= 0) return 0;
	int[SEMANTIC_MAX_NODES] order;
	int count = 0;
	for (int i = 0; i < g_semantic_count; i++)
	{
		if (!semantic_focus_eligible(i)) continue;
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
		if (semantic_focus_eligible(i)) count++;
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
	semantic_focus_apply(order[next]);
	return order[next];
}