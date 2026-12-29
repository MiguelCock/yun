module yun::skin;

import std::collections::object;
import std::math;
import yun::settings;

fn void apply_surface_override(SurfaceOverride* over, Object* value)
{
	if (!value.is_map()) return;
	if (try image = value.get_string("image"))
	{
		if (over.image.len) over.image.free(g_allocator);
		over.image = image.copy(g_allocator);
		over.image_set = true;
	}
	if (try fit = value.get_string("fit"))
	{
		over.fit = fit_for_name(fit);
		over.fit_set = true;
	}
	if (try opacity = value.get_float("opacity"))
	{
		over.opacity = clamp_surface_opacity((float)opacity);
		over.opacity_set = true;
	}
	if (try tint = value.get_string("tint"))
	{
		if (color_valid(tint))
		{
			over.tint = parse_color(tint, { 255, 255, 255, 255 });
			over.tint_set = true;
		}
	}
	if (try scrim = value.get_string("scrim"))
	{
		if (color_valid(scrim))
		{
			over.scrim = parse_color(scrim, { 0, 0, 0, 0 });
			over.scrim_set = true;
		}
	}
	if (try speed = value.get_float("speed"))
	{
		over.speed = math::max(0.0f, (float)speed);
		over.speed_set = true;
	}
	if (try fps = value.get_float("fps"))
	{
		over.fps = clamp_surface_fps((float)fps);
		over.fps_set = true;
	}
}

fn void apply_object(Object* obj, String base, settings::SettingLayer layer)
{
	if (!g_state_ready || !obj.is_map()) return;
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	set_layer_base(target, base);
	if (try preset = obj.get_string("preset"))
	{
		String chosen = preset_name_for(preset);
		if (target.preset.len) target.preset.free(g_allocator);
		target.preset = chosen.copy(g_allocator);
		target.preset_set = true;
	}
	if (try scope = obj.get_string("image_scope"))
	{
		target.image_scope = image_scope_for_name(scope);
		target.image_scope_set = true;
	}
	if (obj.has_key("surfaces"))
	{
		Object*? surfaces = obj.get("surfaces");
		if (try list = surfaces)
		{
			if (list.is_map())
			{
				list.@each_entry(; String key, Object* value)
				{
					int id = surface_from_name(key);
					if (id >= 0)
					{
						apply_surface_override(&target.surfaces[id], value);
					}
				};
			}
		}
	}
	if (try cards = obj.get("cards"))
	{
		if (cards.is_map())
		{
			if (try style = cards.get_string("style"))
			{
				target.card_style = card_style_for_name(style);
				target.card_style_set = true;
			}
			if (try closed = cards.get_float("closed_height"))
			{
				target.closed_height = math::clamp((float)closed, MIN_CLOSED_HEIGHT, MAX_CLOSED_HEIGHT);
				target.closed_height_set = true;
			}
			if (try language = cards.get_bool("language_colors"))
			{
				target.language_colors = language;
				target.language_colors_set = true;
			}
		}
	}
	if (try folders = obj.get("folders"))
	{
		if (folders.is_map())
		{
			if (try style = folders.get_string("style"))
			{
				target.folder_style = folder_style_for_name(style);
				target.folder_style_set = true;
			}
		}
	}
	rebuild();
}

fn void append_json_string(DString* out, String text)
{
	out.append_char('"');
	for (usz i = 0; i < text.len; i++)
	{
		char c = text[i];
		if (c == '"' || c == '\\') out.append_char('\\');
		out.append_char(c);
	}
	out.append_char('"');
}

fn bool layer_has_output(SkinLayer* layer)
{
	if (layer.preset_set || layer.card_style_set || layer.folder_style_set || layer.closed_height_set
		|| layer.language_colors_set
		|| layer.image_scope_set) return true;
	for (int i = 0; i < (int)SurfaceId.COUNT; i++)
	{
		if (surface_override_any(&layer.surfaces[i])) return true;
	}
	return false;
}

fn bool has_output(settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return false;
	return layer_has_output(target);
}

fn void write_json(DString* out, settings::SettingLayer layer)
{
	SkinLayer* target = layer_for(layer);
	if (target == null) return;
	out.append_char('{');
	bool first = true;
	if (target.preset_set)
	{
		append_json_string(out, "preset");
		out.append_char(':');
		append_json_string(out, target.preset);
		first = false;
	}
	if (target.image_scope_set)
	{
		if (!first) out.append_char(',');
		first = false;
		append_json_string(out, "image_scope");
		out.append_char(':');
		append_json_string(out, image_scope_name(target.image_scope));
	}
	if (target.card_style_set || target.closed_height_set || target.language_colors_set)
	{
		if (!first) out.append_char(',');
		first = false;
		out.append_string("\"cards\":{");
		bool card_first = true;
		if (target.card_style_set)
		{
			append_json_string(out, "style");
			out.append_char(':');
			append_json_string(out, card_style_name(target.card_style));
			card_first = false;
		}
		if (target.closed_height_set)
		{
			if (!card_first) out.append_char(',');
			card_first = false;
			append_json_string(out, "closed_height");
			(void)out.appendf(":%.1f", (double)target.closed_height);
		}
		if (target.language_colors_set)
		{
			if (!card_first) out.append_char(',');
			append_json_string(out, "language_colors");
			out.append_string(target.language_colors ? ":true" : ":false");
		}
		out.append_char('}');
	}
	if (target.folder_style_set)
	{
		if (!first) out.append_char(',');
		first = false;
		out.append_string("\"folders\":{");
		append_json_string(out, "style");
		out.append_char(':');
		append_json_string(out, folder_style_name(target.folder_style));
		out.append_char('}');
	}
	bool surfaces_any = false;
	for (int i = 0; i < (int)SurfaceId.COUNT; i++)
	{
		if (surface_override_any(&target.surfaces[i]))
		{
			surfaces_any = true;
			break;
		}
	}
	if (surfaces_any)
	{
		if (!first) out.append_char(',');
		out.append_string("\"surfaces\":{");
		bool surface_first = true;
		for (int i = 0; i < (int)SurfaceId.COUNT; i++)
		{
			SurfaceOverride* over = &target.surfaces[i];
			if (!surface_override_any(over)) continue;
			if (!surface_first) out.append_char(',');
			surface_first = false;
			append_json_string(out, SURFACE_NAMES[i]);
			out.append_string(":{");
			bool field_first = true;
			if (over.image_set)
			{
				append_json_string(out, "image");
				out.append_char(':');
				append_json_string(out, over.image);
				field_first = false;
			}
			if (over.fit_set)
			{
				if (!field_first) out.append_char(',');
				field_first = false;
				append_json_string(out, "fit");
				out.append_char(':');
				append_json_string(out, fit_name(over.fit));
			}
			if (over.opacity_set)
			{
				if (!field_first) out.append_char(',');
				field_first = false;
				append_json_string(out, "opacity");
				(void)out.appendf(":%.3f", (double)over.opacity);
			}
			if (over.tint_set)
			{
				if (!field_first) out.append_char(',');
				field_first = false;
				append_json_string(out, "tint");
				out.append_char(':');
				out.append_char('"');
				append_color(out, over.tint);
				out.append_char('"');
			}
			if (over.scrim_set)
			{
				if (!field_first) out.append_char(',');
				field_first = false;
				append_json_string(out, "scrim");
				out.append_char(':');
				out.append_char('"');
				append_color(out, over.scrim);
				out.append_char('"');
			}
			if (over.speed_set)
			{
				if (!field_first) out.append_char(',');
				field_first = false;
				append_json_string(out, "speed");
				(void)out.appendf(":%.3f", (double)over.speed);
			}
			if (over.fps_set)
			{
				if (!field_first) out.append_char(',');
				field_first = false;
				append_json_string(out, "fps");
				(void)out.appendf(":%.3f", (double)over.fps);
			}
			out.append_char('}');
		}
		out.append_char('}');
	}
	out.append_char('}');
}