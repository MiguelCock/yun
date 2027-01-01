module yun::ui;

fn bool semantic_descendant_of(WidgetId node_id, WidgetId ancestor_id)
{
	if (node_id == 0 || ancestor_id == 0) return false;
	WidgetId current = node_id;
	for (int depth = 0; depth < SEMANTIC_MAX_NODES; depth++)
	{
		if (current == ancestor_id) return true;
		if (current == 0) return false;
		int index = semantic_node_index(current);
		if (index < 0) return false;
		WidgetId parent = g_semantic_nodes[index].parent;
		if (parent == current) return false;
		current = parent;
	}
	return false;
}

fn void semantic_propagate_inert()
{
	bool changed = true;
	while (changed)
	{
		changed = false;
		for (int i = 0; i < g_semantic_count; i++)
		{
			SemanticNode* node = &g_semantic_nodes[i];
			if (!node.active || node.derived_inert) continue;
			if (node.states & SEMANTIC_STATE_INERT)
			{
				node.derived_inert = false;
				continue;
			}
			int parent_index = semantic_node_index(node.parent);
			if (parent_index < 0) continue;
			SemanticNode* parent = &g_semantic_nodes[parent_index];
			if ((parent.states & SEMANTIC_STATE_INERT) != 0 || parent.derived_inert)
			{
				node.derived_inert = true;
				changed = true;
			}
		}
	}
}

fn void semantic_apply_modal_gating()
{
	bool[SEMANTIC_MAX_NODES] modal_root = { };
	bool has_modal                      = false;
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active || (node.states & SEMANTIC_STATE_MODAL) == 0) continue;
		if (semantic_node_has_blocking_state(node)) continue;
		modal_root[i] = true;
		has_modal = true;
	}
	if (!has_modal) return;
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active || modal_root[i]) continue;
		bool related = false;
		for (int m = 0; m < g_semantic_count; m++)
		{
			if (!modal_root[m]) continue;
			WidgetId modal_id = g_semantic_nodes[m].id;
			if (node.id == modal_id || semantic_descendant_of(
				modal_id,
				node.id
			) || semantic_descendant_of(node.id, modal_id))
			{
				related = true;
				break;
			}
		}
		if (!related) node.derived_inert = true;
	}
	semantic_propagate_inert();
}

fn void semantic_finalize()
{
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active) continue;
		node.derived_inert = false;
		node.states &= ~(SEMANTIC_STATE_FOCUSED | SEMANTIC_STATE_HOVERED | SEMANTIC_STATE_PRESSED
			| SEMANTIC_STATE_DRAGGING);
	}
	semantic_propagate_inert();
	semantic_apply_modal_gating();
	WidgetId focus_id = interaction_focused();
	for (int i = 0; i < g_semantic_count; i++)
	{
		SemanticNode* node = &g_semantic_nodes[i];
		if (!node.active) continue;
		uint effective = semantic_node_effective_states(node);
		bool blocked   = (effective & (SEMANTIC_STATE_INERT | SEMANTIC_STATE_HIDDEN)) != 0;
		if (!blocked)
		{
			if (focus_id != 0 && node.id == focus_id) node.states |= SEMANTIC_STATE_FOCUSED;
			if (interaction_is_hovered(node.id)) node.states |= SEMANTIC_STATE_HOVERED;
			if (interaction_is_pressed(node.id)) node.states |= SEMANTIC_STATE_PRESSED;
			if (interaction_pointer_captured_by(node.id)) node.states |= SEMANTIC_STATE_DRAGGING;
		}
		if ((node.states & SEMANTIC_STATE_MODAL) != 0)
		{
			if (blocked)
			{
				node.states &= ~SEMANTIC_STATE_ACTIVE;
			}
			else
			{
				node.states |= SEMANTIC_STATE_ACTIVE;
			}
		}
	}
	semantic_pending_prune();
}