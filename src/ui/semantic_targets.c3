module yun::ui;

import std::math::geometry;

fn void interaction_unregister_target(String name)
{
	for (int i = 0; i < g_interaction.target_count; i++)
	{
		if (!interaction_target_name_matches(&g_interaction.targets[i], name)) continue;
		WidgetId removed = g_interaction.targets[i].id;
		for (int j = i + 1; j < g_interaction.target_count; j++)
		{
			g_interaction.targets[j - 1] = g_interaction.targets[j];
		}
		g_interaction.target_count--;
		semantic_unregister(removed);
		return;
	}
}

fn bool interaction_target_prefix_matches(InteractionTarget* target, String prefix)
{
	if (prefix.len == 0) return true;
	if ((usz)target.name_len < prefix.len) return false;
	return ((String)target.name[0:prefix.len]).compare_to(prefix) == 0;
}

fn void interaction_unregister_target_prefix(String prefix)
{
	int write = 0;
	for (int i = 0; i < g_interaction.target_count; i++)
	{
		if (interaction_target_prefix_matches(&g_interaction.targets[i], prefix)) continue;
		if (write != i) g_interaction.targets[write] = g_interaction.targets[i];
		write++;
	}
	g_interaction.target_count = write;
	semantic_unregister_prefix(prefix);
}

fn bool interaction_target_at(int index, WidgetId* out_id, String* out_name, Rect* out_bounds)
{
	if (index < 0 || index >= g_interaction.target_count) return false;
	InteractionTarget* target = &g_interaction.targets[index];
	if (out_id != null) *out_id = target.id;
	if (out_name != null) *out_name = (String)target.name[0:(usz)target.name_len];
	if (out_bounds != null) *out_bounds = target.bounds;
	return true;
}