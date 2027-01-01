module yun::ui;

import std::math::geometry;

import std::core::dstring;

fn void _semantic_json_string(DString* out, String s)
{
	out.append_char('"');
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		switch (c)
		{
			case '"':
				out.append_string("\\\"");
			case '\\':
				out.append_string("\\\\");
			case '\n':
				out.append_string("\\n");
			case '\r':
				out.append_string("\\r");
			case '\t':
				out.append_string("\\t");
			default:
				if ((int)c < 32 || (int)c == 127)
				{
					(void)out.appendf("\\u%04x", (int)(int)c);
				}
				else
				{
					out.append_char(c);
				}
		}
	}
	out.append_char('"');
}

fn bool semantic_is_root_node(int index)
{
	SemanticNode* node = &g_semantic_nodes[index];
	if (node.parent == 0) return true;
	return semantic_node_index(node.parent) < 0;
}

fn void semantic_collect_children(WidgetId parent, bool* visited, int* order, int* count)
{
	while (true)
	{
		int best = -1;
		for (int i = 0; i < g_semantic_count; i++)
		{
			SemanticNode* node = &g_semantic_nodes[i];
			if (!node.active || visited[i]) continue;
			bool matches;
			if (parent == 0)
			{
				matches = semantic_is_root_node(i);
			}
			else
			{
				matches = node.parent == parent;
			}
			if (!matches) continue;
			if (best < 0 || semantic_node_compare(node, &g_semantic_nodes[best]) < 0) best = i;
		}
		if (best < 0) return;
		visited[best] = true;
		if (*count < SEMANTIC_MAX_NODES)
		{
			order[*count] = best;
			(*count)++;
		}
		semantic_collect_children(g_semantic_nodes[best].id, visited, order, count);
	}
}

fn int semantic_collect_tree_order(int* order)
{
	semantic_finalize();
	bool[SEMANTIC_MAX_NODES] visited = { };
	int count                        = 0;
	semantic_collect_children(0, &visited[0], order, &count);
	int[SEMANTIC_MAX_NODES] rest;
	int rest_count = 0;
	for (int i = 0; i < g_semantic_count; i++)
	{
		if (visited[i] || !g_semantic_nodes[i].active) continue;
		visited[i] = true;
		rest[rest_count] = i;
		rest_count++;
	}
	for (int i = 1; i < rest_count; i++)
	{
		int current = rest[i];
		int j       = i - 1;
		while (j >= 0 && semantic_node_compare(&g_semantic_nodes[current], &g_semantic_nodes[rest[j]]) < 0)
		{
			rest[j + 1] = rest[j];
			j--;
		}
		rest[j + 1] = current;
	}
	for (int i = 0; i < rest_count && count < SEMANTIC_MAX_NODES; i++)
	{
		order[count] = rest[i];
		count++;
	}
	return count;
}

fn ulong semantic_tree_signature()
{
	semantic_finalize();
	int[SEMANTIC_MAX_NODES] order;
	int count  = semantic_collect_tree_order(&order[0]);
	ulong hash = SEMANTIC_FNV_OFFSET;
	hash = semantic_hash_uint(hash, (ulong)count);
	for (int n = 0; n < count; n++)
	{
		SemanticNode* node = &g_semantic_nodes[order[n]];
		hash = semantic_hash_uint(hash, node.id);
		hash = semantic_hash_uint(hash, node.scope);
		hash = semantic_hash_uint(hash, node.parent);
		hash = semantic_hash_uint(hash, node.label_for);
		hash = semantic_hash_uint(hash, node.controls);
		hash = semantic_hash_uint(hash, (ulong)(int)node.role);
		hash = semantic_hash_uint(hash, (ulong)semantic_node_effective_states(node));
		hash = semantic_hash_uint(hash, (ulong)semantic_effective_actions(node));
		hash = semantic_hash_uint(hash, (ulong)(long)node.order);
		hash = semantic_hash_uint(hash, (ulong)(node.world_space ? 1 : 0));
		hash = semantic_hash_uint(hash, (ulong)(long)(node.bounds.x * 16.0f));
		hash = semantic_hash_uint(hash, (ulong)(long)(node.bounds.y * 16.0f));
		hash = semantic_hash_uint(hash, (ulong)(long)(node.bounds.width * 16.0f));
		hash = semantic_hash_uint(hash, (ulong)(long)(node.bounds.height * 16.0f));
		hash = semantic_hash_bytes(hash, &node.key[0], node.key_len);
		hash = semantic_hash_bytes(hash, &node.name[0], node.name_len);
		hash = semantic_hash_bytes(hash, &node.value[0], node.value_len);
		hash = semantic_hash_bytes(hash, &node.hint[0], node.hint_len);
	}
	return hash;
}

fn String semantic_node_key(SemanticNode* node)
{
	if (node.key_len > 0) return semantic_node_text(&node.key[0], node.key_len);
	String target = interaction_widget_name(node.id);
	return target;
}

fn void semantic_json_string_list(DString* out, uint mask)
{
	out.append_char('[');
	bool first = true;
	for (int bit = 0; bit < 32; bit++)
	{
		uint value = 1u << (uint)bit;
		if ((mask & value) == 0) continue;
		String name = semantic_action_name(value);
		if (name.len == 0)
		{
			name = semantic_state_name_for_bit(value);
		}
		if (name.len == 0) continue;
		if (!first) out.append_string(", ");
		first = false;
		_semantic_json_string(out, name);
	}
	out.append_char(']');
}

fn String semantic_state_name_for_bit(uint bit)
{
	if (bit == SEMANTIC_STATE_FOCUSED) return "focused";
	if (bit == SEMANTIC_STATE_HOVERED) return "hovered";
	if (bit == SEMANTIC_STATE_PRESSED) return "pressed";
	if (bit == SEMANTIC_STATE_SELECTED) return "selected";
	if (bit == SEMANTIC_STATE_TOGGLED) return "toggled";
	if (bit == SEMANTIC_STATE_DISABLED) return "disabled";
	if (bit == SEMANTIC_STATE_EXPANDED) return "expanded";
	if (bit == SEMANTIC_STATE_EDITABLE) return "editable";
	if (bit == SEMANTIC_STATE_MULTILINE) return "multiline";
	if (bit == SEMANTIC_STATE_REQUIRED) return "required";
	if (bit == SEMANTIC_STATE_INVALID) return "invalid";
	if (bit == SEMANTIC_STATE_LOADING) return "loading";
	if (bit == SEMANTIC_STATE_READ_ONLY) return "read_only";
	if (bit == SEMANTIC_STATE_MODAL) return "modal";
	if (bit == SEMANTIC_STATE_INERT) return "inert";
	if (bit == SEMANTIC_STATE_HIDDEN) return "hidden";
	if (bit == SEMANTIC_STATE_ACTIVE) return "active";
	if (bit == SEMANTIC_STATE_DRAGGING) return "dragging";
	return "";
}

fn void semantic_json_state_list(DString* out, uint states)
{
	out.append_char('[');
	bool first = true;
	for (int bit = 0; bit < 32; bit++)
	{
		uint value = 1u << (uint)bit;
		if ((states & value) == 0) continue;
		String name = semantic_state_name_for_bit(value);
		if (name.len == 0) continue;
		if (!first) out.append_string(", ");
		first = false;
		_semantic_json_string(out, name);
	}
	out.append_char(']');
}

fn void semantic_json_rect(DString* out, Rect r)
{
	(void)out.appendf(
		"{\"x\": %.3f, \"y\": %.3f, \"width\": %.3f, \"height\": %.3f}",
		(double)r.x,
		(double)r.y,
		(double)r.width,
		(double)r.height
	);
}

fn void semantic_json_key_or_null(DString* out, WidgetId id)
{
	if (id == 0)
	{
		out.append_string("null");
		return;
	}
	int index = semantic_node_index(id);
	if (index >= 0)
	{
		_semantic_json_string(out, semantic_node_key(&g_semantic_nodes[index]));
		return;
	}
	String target = interaction_widget_name(id);
	if (target.len > 0)
	{
		_semantic_json_string(out, target);
		return;
	}
	(void)out.appendf("\"w:%d:%d\"", (long)interaction_widget_layer(id), (long)interaction_widget_local(id));
}

fn String semantic_dump_json(Allocator allocator)
{
	semantic_finalize();
	int[SEMANTIC_MAX_NODES] order;
	int count = semantic_collect_tree_order(&order[0]);
	DString out;
	out.init(allocator, 2048);
	out.append_string("{\n  \"version\": 1,\n");
	(void)out.appendf("  \"node_count\": %d,\n", (long)semantic_count());
	(void)out.appendf("  \"actionable_count\": %d,\n", (long)semantic_actionable_count());
	int focus_count = semantic_focus_order_count();
	(void)out.appendf("  \"focus_order_count\": %d,\n", (long)focus_count);
	out.append_string("  \"focused\": ");
	WidgetId focused = interaction_focused();
	if (focused == 0)
	{
		out.append_string("null");
	}
	else
	{
		int index = semantic_node_index(focused);
		if (index >= 0)
		{
			_semantic_json_string(&out, semantic_node_key(&g_semantic_nodes[index]));
		}
		else
		{
			String target = interaction_widget_name(focused);
			if (target.len > 0)
			{
				_semantic_json_string(&out, target);
			}
			else
			{
				(void)out.appendf(
					"\"w:%d:%d\"",
					(long)interaction_widget_layer(focused),
					(long)interaction_widget_local(focused)
				);
			}
		}
	}
	(void)out.appendf(",\n  \"focus_scope\": %s,\n", interaction_focus_scope() != 0 ? "true" : "false");
	out.append_string("  \"focus_order\": [");
	WidgetId[SEMANTIC_MAX_NODES] focus_ids;
	int order_count = semantic_focus_order(&focus_ids[0], SEMANTIC_MAX_NODES);
	for (int i = 0; i < order_count; i++)
	{
		if (i > 0) out.append_string(", ");
		int index = semantic_node_index(focus_ids[i]);
		if (index >= 0)
		{
			_semantic_json_string(&out, semantic_node_key(&g_semantic_nodes[index]));
		}
		else
		{
			_semantic_json_string(&out, interaction_widget_name(focus_ids[i]));
		}
	}
	out.append_string("],\n  \"nodes\": [\n");
	for (int n = 0; n < count; n++)
	{
		SemanticNode* node = &g_semantic_nodes[order[n]];
		out.append_string("    {\n      \"key\": ");
		_semantic_json_string(&out, semantic_node_key(node));
		out.append_string(",\n      \"role\": ");
		_semantic_json_string(&out, semantic_role_name(node.role));
		out.append_string(",\n      \"name\": ");
		_semantic_json_string(&out, semantic_node_text(&node.name[0], node.name_len));
		out.append_string(",\n      \"value\": ");
		_semantic_json_string(&out, semantic_node_text(&node.value[0], node.value_len));
		out.append_string(",\n      \"hint\": ");
		_semantic_json_string(&out, semantic_node_text(&node.hint[0], node.hint_len));
		out.append_string(",\n      \"states\": ");
		semantic_json_state_list(&out, semantic_node_effective_states(node));
		out.append_string(",\n      \"actions\": ");
		semantic_json_string_list(&out, semantic_effective_actions(node));
		(void)out.appendf(
			",\n      \"actionable\": %s,\n      \"order\": %d,\n      \"world\": %s,\n      \"bounds\": ",
			semantic_node_actionable(node) ? "true" : "false",
			node.order,
			node.world_space ? "true" : "false"
		);
		semantic_json_rect(&out, node.bounds);
		out.append_string(",\n      \"parent\": ");
		semantic_json_key_or_null(&out, node.parent);
		out.append_string(",\n      \"label_for\": ");
		semantic_json_key_or_null(&out, node.label_for);
		out.append_string(",\n      \"controls\": ");
		semantic_json_key_or_null(&out, node.controls);
		out.append_string("\n    }");
		if (n + 1 < count) out.append_char(',');
		out.append_char('\n');
	}
	out.append_string("  ]\n}\n");
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}

fn void _semantic_text_escape(DString* out, String s)
{
	for (usz i = 0; i < s.len; i++)
	{
		char c = s[i];
		switch (c)
		{
			case '\\':
				out.append_string("\\\\");
			case '"':
				out.append_string("\\\"");
			case '\n':
				out.append_string("\\n");
			case '\r':
				out.append_string("\\r");
			case '\t':
				out.append_string("\\t");
			default:
				if ((int)c < 32 || (int)c == 127)
				{
					(void)out.appendf("\\x%02x", (int)(int)c & 0xFF);
				}
				else
				{
					out.append_char(c);
				}
		}
	}
}

fn String semantic_dump_text(Allocator allocator)
{
	semantic_finalize();
	int[SEMANTIC_MAX_NODES] order;
	int count = semantic_collect_tree_order(&order[0]);
	DString out;
	out.init(allocator, 1024);
	(void)out.appendf("semantics: %d node(s)\n", (long)semantic_count());
	for (int n = 0; n < count; n++)
	{
		SemanticNode* node = &g_semantic_nodes[order[n]];
		String key         = semantic_node_key(node);
		String name        = semantic_node_text(&node.name[0], node.name_len);
		String value       = semantic_node_text(&node.value[0], node.value_len);
		String hint        = semantic_node_text(&node.hint[0], node.hint_len);
		out.append_string(semantic_node_actionable(node) ? "* " : "  ");
		_semantic_text_escape(&out, key);
		out.append_string(" [");
		out.append_string(semantic_role_name(node.role));
		out.append_string("] \"");
		_semantic_text_escape(&out, name);
		out.append_char('"');
		if (value.len > 0)
		{
			out.append_string(" value=\"");
			_semantic_text_escape(&out, value);
			out.append_char('"');
		}
		if (hint.len > 0)
		{
			out.append_string(" hint=\"");
			_semantic_text_escape(&out, hint);
			out.append_char('"');
		}
		uint states = semantic_node_effective_states(node);
		if ((states & SEMANTIC_STATE_INERT) != 0) out.append_string(" inert");
		if ((states & SEMANTIC_STATE_DISABLED) != 0) out.append_string(" disabled");
		if ((states & SEMANTIC_STATE_HIDDEN) != 0) out.append_string(" hidden");
		if ((states & SEMANTIC_STATE_LOADING) != 0) out.append_string(" loading");
		if ((states & SEMANTIC_STATE_FOCUSED) != 0) out.append_string(" focused");
		if ((states & SEMANTIC_STATE_SELECTED) != 0) out.append_string(" selected");
		out.append_char('\n');
	}
	String result = out.str_view().copy(allocator);
	out.free();
	return result;
}