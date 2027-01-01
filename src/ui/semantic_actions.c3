module yun::ui;

const ulong SEMANTIC_FNV_OFFSET = 14695981039346656037;
const ulong SEMANTIC_FNV_PRIME  = 1099511628211;

fn ulong semantic_hash_uint(ulong hash, ulong value)
{
	hash = (hash ^ value) * SEMANTIC_FNV_PRIME;
	return hash;
}

fn ulong semantic_hash_bytes(ulong hash, char* bytes, int len)
{
	hash = semantic_hash_uint(hash, (ulong)len);
	for (int i = 0; i < len; i++)
	{
		hash = (hash ^ (ulong)((int)bytes[i] & 0xFF)) * SEMANTIC_FNV_PRIME;
	}
	return hash;
}

fn ulong semantic_node_identity_hash(SemanticNode* node)
{
	ulong hash = SEMANTIC_FNV_OFFSET;
	hash = semantic_hash_uint(hash, (ulong)(int)node.role);
	hash = semantic_hash_bytes(hash, &node.key[0], node.key_len);
	hash = semantic_hash_bytes(hash, &node.name[0], node.name_len);
	hash = semantic_hash_bytes(hash, &node.value[0], node.value_len);
	hash = semantic_hash_bytes(hash, &node.hint[0], node.hint_len);
	return hash;
}

fn ulong semantic_identity_values(SemanticRole role, String key, String name, String value, String hint)
{
	char[SEMANTIC_KEY_MAX] key_buf     = { };
	char[SEMANTIC_NAME_MAX] name_buf   = { };
	char[SEMANTIC_VALUE_MAX] value_buf = { };
	char[SEMANTIC_HINT_MAX] hint_buf   = { };
	int key_len                        = semantic_copy_clean(&key_buf[0], SEMANTIC_KEY_MAX, key);
	int name_len                       = semantic_copy_clean(&name_buf[0], SEMANTIC_NAME_MAX, name);
	int value_len                      = semantic_copy_clean(&value_buf[0], SEMANTIC_VALUE_MAX, value);
	int hint_len                       = semantic_copy_clean(&hint_buf[0], SEMANTIC_HINT_MAX, hint);
	ulong hash                         = SEMANTIC_FNV_OFFSET;
	hash = semantic_hash_uint(hash, (ulong)(int)role);
	hash = semantic_hash_bytes(hash, &key_buf[0], key_len);
	hash = semantic_hash_bytes(hash, &name_buf[0], name_len);
	hash = semantic_hash_bytes(hash, &value_buf[0], value_len);
	hash = semantic_hash_bytes(hash, &hint_buf[0], hint_len);
	return hash;
}

fn void semantic_pending_remove_at(int index)
{
	for (int j = index + 1; j < g_semantic_pending_count; j++)
	{
		g_semantic_pending[j - 1] = g_semantic_pending[j];
	}
	g_semantic_pending_count--;
	g_semantic_pending[g_semantic_pending_count] = { };
}

fn void semantic_pending_expire()
{
	int write = 0;
	for (int i = 0; i < g_semantic_pending_count; i++)
	{
		SemanticPendingAction pending = g_semantic_pending[i];
		if (pending.frame + 1 < g_semantic_frame) continue;
		if (write != i) g_semantic_pending[write] = pending;
		write++;
	}
	for (int i = write; i < g_semantic_pending_count; i++) g_semantic_pending[i] = { };
	g_semantic_pending_count = write;
}

fn bool semantic_pending_valid_for_node(SemanticPendingAction* pending, SemanticNode* node)
{
	if (node == null || !node.active) return false;
	if (pending.frame + 1 < g_semantic_frame) return false;
	if (pending.revision != semantic_node_identity_hash(node)) return false;
	String key         = semantic_node_text(&node.key[0], node.key_len);
	String pending_key = semantic_node_text(&pending.key[0], pending.key_len);
	if (key.compare_to(pending_key) != 0) return false;
	if (!semantic_node_actionable(node)) return false;
	return (semantic_effective_actions(node) & pending.action) != 0;
}

fn void semantic_pending_prune()
{
	int write = 0;
	for (int i = 0; i < g_semantic_pending_count; i++)
	{
		SemanticPendingAction pending = g_semantic_pending[i];
		if (pending.frame < g_semantic_frame) continue;
		int index          = semantic_node_index(pending.id);
		SemanticNode* node = index >= 0 ? &g_semantic_nodes[index] : null;
		if (!semantic_pending_valid_for_node(&pending, node)) continue;
		if (write != i) g_semantic_pending[write] = pending;
		write++;
	}
	for (int i = write; i < g_semantic_pending_count; i++) g_semantic_pending[i] = { };
	g_semantic_pending_count = write;
}

fn bool semantic_action_validate(SemanticNode* node, uint action)
{
	if (!semantic_node_actionable(node)) return false;
	return (semantic_effective_actions(node) & action) != 0;
}

fn void semantic_pending_enqueue(WidgetId id, uint action, ulong revision, String key)
{
	for (int i = 0; i < g_semantic_pending_count; i++)
	{
		if (g_semantic_pending[i].id == id && g_semantic_pending[i].action == action)
		{
			g_semantic_pending[i].revision = revision;
			g_semantic_pending[i].frame = g_semantic_frame;
			semantic_node_set_text(
				&g_semantic_pending[i].key[0],
				&g_semantic_pending[i].key_len,
				SEMANTIC_KEY_MAX,
				key
			);
			return;
		}
	}
	if (g_semantic_pending_count >= SEMANTIC_MAX_PENDING)
	{
		semantic_pending_remove_at(0);
	}
	SemanticPendingAction pending = {
		.id = id,
		.action = action,
		.revision = revision,
		.frame = g_semantic_frame,
	};
	semantic_node_set_text(&pending.key[0], &pending.key_len, SEMANTIC_KEY_MAX, key);
	g_semantic_pending[g_semantic_pending_count] = pending;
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
		if (!semantic_focus_eligible(index)) return false;
		semantic_focus_apply(id);
		return true;
	}
	if (action == SEMANTIC_ACTION_COPY)
	{
		String value = semantic_node_text(&node.value[0], node.value_len);
		if (value.len == 0) return false;
		return clipboard_copy_text(value);
	}
	String key = semantic_node_text(&node.key[0], node.key_len);
	semantic_pending_enqueue(id, action, semantic_node_identity_hash(node), key);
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

fn bool semantic_pending_take_validated(SemanticPendingAction* pending, ulong identity, ulong frame)
{
	if (pending.frame + 1 < frame) return false;
	return pending.revision == identity;
}

fn bool semantic_take_action(WidgetId id, uint mask)
{
	if (id == 0 || mask == 0) return false;
	for (int i = 0; i < g_semantic_pending_count; i++)
	{
		SemanticPendingAction pending = g_semantic_pending[i];
		if (pending.id != id || (pending.action & mask) == 0) continue;
		int index          = semantic_node_index(id);
		SemanticNode* node = index >= 0 ? &g_semantic_nodes[index] : null;
		if (!semantic_pending_valid_for_node(&pending, node))
		{
			semantic_pending_remove_at(i);
			return false;
		}
		semantic_pending_remove_at(i);
		return true;
	}
	return false;
}

fn bool semantic_take_action_identity(
	WidgetId id,
	uint mask,
	SemanticRole role,
	String key,
	String name,
	String value,
	String hint,
	uint* out_action = null
)
{
	if (id == 0 || mask == 0 || g_semantic_pending_count == 0) return false;
	ulong identity = semantic_identity_values(role, key, name, value, hint);
	for (int i = 0; i < g_semantic_pending_count; i++)
	{
		SemanticPendingAction pending = g_semantic_pending[i];
		if (pending.id != id || (pending.action & mask) == 0) continue;
		if (!semantic_pending_take_validated(&pending, identity, g_semantic_frame))
		{
			semantic_pending_remove_at(i);
			return false;
		}
		if (out_action != null) *out_action = pending.action;
		semantic_pending_remove_at(i);
		return true;
	}
	return false;
}

fn int semantic_pending_action_count()
{
	return g_semantic_pending_count;
}