module yun::mods;

import lua54::lua;
import raylib6::rl;
import std::collections::list;
import std::io;
import std::io::path;
import std::math;
import yun::notify;
import yun::ui;

fn bool require_render(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!runtime || !runtime.host || !runtime.host.allow_render)
	{
		(void)lua::l_error(l, "render capability is disabled (mods.allow_render)");
		return false;
	}
	if (!runtime.drawing)
	{
		(void)lua::l_error(l, "drawing is only allowed in on_draw");
		return false;
	}
	if (runtime.draw_calls >= MOD_DRAW_LIMIT)
	{
		(void)lua::l_error(l, "draw budget exceeded");
		return false;
	}
	runtime.draw_calls++;
	return true;
}

fn bool lua_number(LuaState* l, int index, ZString what, double* out)
{
	int is_number   = 0;
	LuaNumber value = lua::tonumberx(l, index, &is_number);
	if (!is_number || math::is_nan(value) || math::is_inf(value))
	{
		(void)lua::l_error(l, what);
		return false;
	}
	*out = value;
	return true;
}

fn float clamp_coordinate(double value)
{
	double clamped = value.clamp(-1000000.0, 1000000.0);
	return (float)clamped;
}

fn int color_byte(LuaState* l, int table, ZString field, int fallback)
{
	lua::getfield(l, table, field);
	int is_number    = 0;
	LuaInteger value = lua::tointegerx(l, -1, &is_number);
	lua::pop(l, 1);
	if (!is_number) return fallback;
	if (value < 0) return 0;
	if (value > 255) return 255;
	return (int)value;
}

fn RLColor color_arg(LuaState* l, int index)
{
	if (lua::type(l, index) == lua::TTABLE)
	{
		int table = lua::absindex(l, index);
		int r     = color_byte(l, table, "r", 255);
		int g     = color_byte(l, table, "g", 255);
		int b     = color_byte(l, table, "b", 255);
		int a     = color_byte(l, table, "a", 255);
		return { (char)r, (char)g, (char)b, (char)a };
	}
	int is_number     = 0;
	LuaInteger packed = lua::tointegerx(l, index, &is_number);
	if (!is_number)
	{
		(void)lua::l_error(l, "expected a color (0xRRGGBBAA or {r,g,b,a})");
		return { (char)255, (char)255, (char)255, (char)255 };
	}
	if (packed < 0) packed = 0;
	if (packed <= 0xFFFFFF)
	{
		return { (char)((packed >> 16) & 0xFF), (char)((packed >> 8) & 0xFF), (char)(packed & 0xFF), (char)255 };
	}
	return {
		(char)((packed >> 24) & 0xFF),
		(char)((packed >> 16) & 0xFF),
		(char)((packed >> 8) & 0xFF),
		(char)(packed & 0xFF),
	};
}

fn int api_set_overlay(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	LuaMod* mod         = runtime_mod(runtime);
	if (!mod) return 0;
	String layer = lua_string(l, 1, "yun.set_overlay expects 'above' or 'below'");
	if (layer.compare_to("above") == 0)
	{
		mod.overlay = ModOverlay.ABOVE;
	}
	else if (layer.compare_to("below") == 0)
	{
		mod.overlay = ModOverlay.BELOW;
	}
	else
	{
		(void)lua::l_error(l, "overlay layer must be 'above' or 'below'");
		return 0;
	}
	return 0;
}

fn int api_overlay(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	LuaMod* mod         = runtime_mod(runtime);
	lua::pushstring(l, mod && mod.overlay == ModOverlay.BELOW ? (ZString)"below" : (ZString)"above");
	return 1;
}

fn int api_screen_size(LuaState* l)
{
	lua::createtable(l, 0, 2);
	lua::pushinteger(l, rl::get_screen_width());
	lua::setfield(l, -2, "width");
	lua::pushinteger(l, rl::get_screen_height());
	lua::setfield(l, -2, "height");
	return 1;
}

fn int api_mouse(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!mod_input_allowed(runtime)) return 0;
	RLVector2 position = rl::get_mouse_position();
	lua::createtable(l, 0, 8);
	lua::pushnumber(l, position[0]);
	lua::setfield(l, -2, "x");
	lua::pushnumber(l, position[1]);
	lua::setfield(l, -2, "y");
	lua::pushnumber(l, rl::get_mouse_wheel_move());
	lua::setfield(l, -2, "wheel");
	lua::pushboolean(l, (int)(rl::is_mouse_button_down(rl::RLMouseButton.LEFT)));
	lua::setfield(l, -2, "left");
	lua::pushboolean(l, (int)(rl::is_mouse_button_down(rl::RLMouseButton.RIGHT)));
	lua::setfield(l, -2, "right");
	lua::pushboolean(l, (int)(rl::is_mouse_button_down(rl::RLMouseButton.MIDDLE)));
	lua::setfield(l, -2, "middle");
	lua::pushboolean(l, (int)(rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT)));
	lua::setfield(l, -2, "left_pressed");
	lua::pushboolean(l, (int)(rl::is_mouse_button_pressed(rl::RLMouseButton.RIGHT)));
	lua::setfield(l, -2, "right_pressed");
	return 1;
}

fn int key_from_arg(LuaState* l, int index)
{
	if (lua::type(l, index) == lua::TNUMBER)
	{
		int is_number    = 0;
		LuaInteger value = lua::tointegerx(l, index, &is_number);
		if (is_number) return value >= 0 && value < 512 ? (int)value : -1;
	}
	String name = lua_string(l, index, "key must be a name string or a raylib key code");
	if (name.len == 1)
	{
		char c = name[0];
		if (c >= 'a' && c <= 'z') return (int)c - 32;
		if (c >= 'A' && c <= 'Z') return (int)c;
		if (c >= '0' && c <= '9') return (int)c;
	}
	if (name.compare_to("space") == 0) return (int)rl::RLKeyboardKey.SPACE;
	if (name.compare_to("escape") == 0) return (int)rl::RLKeyboardKey.ESCAPE;
	if (name.compare_to("enter") == 0) return (int)rl::RLKeyboardKey.ENTER;
	if (name.compare_to("tab") == 0) return (int)rl::RLKeyboardKey.TAB;
	if (name.compare_to("backspace") == 0) return (int)rl::RLKeyboardKey.BACKSPACE;
	if (name.compare_to("delete") == 0) return (int)rl::RLKeyboardKey.DELETE;
	if (name.compare_to("insert") == 0) return (int)rl::RLKeyboardKey.INSERT;
	if (name.compare_to("home") == 0) return (int)rl::RLKeyboardKey.HOME;
	if (name.compare_to("end") == 0) return (int)rl::RLKeyboardKey.END;
	if (name.compare_to("page_up") == 0) return (int)rl::RLKeyboardKey.PAGE_UP;
	if (name.compare_to("page_down") == 0) return (int)rl::RLKeyboardKey.PAGE_DOWN;
	if (name.compare_to("left") == 0) return (int)rl::RLKeyboardKey.LEFT;
	if (name.compare_to("right") == 0) return (int)rl::RLKeyboardKey.RIGHT;
	if (name.compare_to("up") == 0) return (int)rl::RLKeyboardKey.UP;
	if (name.compare_to("down") == 0) return (int)rl::RLKeyboardKey.DOWN;
	if (name.compare_to("left_shift") == 0) return (int)rl::RLKeyboardKey.LEFT_SHIFT;
	if (name.compare_to("right_shift") == 0) return (int)rl::RLKeyboardKey.RIGHT_SHIFT;
	if (name.compare_to("left_control") == 0) return (int)rl::RLKeyboardKey.LEFT_CONTROL;
	if (name.compare_to("right_control") == 0) return (int)rl::RLKeyboardKey.RIGHT_CONTROL;
	if (name.compare_to("left_alt") == 0) return (int)rl::RLKeyboardKey.LEFT_ALT;
	if (name.compare_to("right_alt") == 0) return (int)rl::RLKeyboardKey.RIGHT_ALT;
	if (name.len >= 2 && name.len <= 3 && (name[0] == 'f' || name[0] == 'F'))
	{
		int number  = 0;
		bool digits = true;
		for (usz i = 1; i < name.len; i++)
		{
			char c = name[i];
			if (c < '0' || c > '9') digits = false;
			number = number * 10 + (int)(c - '0');
		}
		if (digits && number >= 1 && number <= 12) return (int)rl::RLKeyboardKey.F1 + number - 1;
	}
	return -1;
}

fn int api_is_key_down(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!mod_input_allowed(runtime))
	{
		lua::pushboolean(l, 0);
		return 1;
	}
	int key = key_from_arg(l, 1);
	lua::pushboolean(l, (int)(key >= 0 && rl::is_key_down((rl::RLKeyboardKey)key)));
	return 1;
}

fn int api_is_key_pressed(LuaState* l)
{
	ModRuntime* runtime = current_runtime(l);
	if (!mod_input_allowed(runtime))
	{
		lua::pushboolean(l, 0);
		return 1;
	}
	int key = key_from_arg(l, 1);
	lua::pushboolean(l, (int)(key >= 0 && rl::is_key_pressed((rl::RLKeyboardKey)key)));
	return 1;
}

fn bool valid_asset_path(String path)
{
	if (path.len == 0) return false;
	if (path[0] == '/' || path[0] == '\\') return false;
	for (usz i = 0; i < path.len; i++)
	{
		char c = path[i];
		if (c == ':') return false;
		if (c == '.' && i + 1 < path.len && path[i + 1] == '.')
		{
			bool left  = i == 0 || path[i - 1] == '/' || path[i - 1] == '\\';
			bool right = i + 2 >= path.len || path[i + 2] == '/' || path[i + 2] == '\\';
			if (left && right) return false;
		}
	}
	return true;
}

fn RLTexture2D* texture_for(LuaState* l, ModRuntime* runtime, LuaMod* mod, int path_index)
{
	String requested = lua_string(l, path_index, "asset path must be a string");
	if (!valid_asset_path(requested))
	{
		(void)lua::l_error(l, "asset path must stay inside the mod folder");
		return null;
	}
	Path? resolved = ((Path)mod.dir).append(runtime.host.allocator, requested);
	if (catch err = resolved)
	{
		(void)lua::l_error(l, "invalid asset path");
		return null;
	}
	String full = (String)resolved;
	for (sz i = 0; i < mod.textures.len(); i++)
	{
		if (mod.textures[i].path.compare_to(full) == 0)
		{
			full.free(runtime.host.allocator);
			return &mod.textures[i].texture;
		}
	}
	if (mod.textures.len() >= (sz)MOD_MAX_TEXTURES)
	{
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "too many mod textures");
		return null;
	}
	if (!path::is_file((Path)full))
	{
		full.free(runtime.host.allocator);
		(void)lua::l_error(l, "asset not found");
		return null;
	}
	@pool()
	{
		RLTexture2D texture = rl::load_texture(full.zstr_tcopy());
		if (!texture.is_valid())
		{
			full.free(runtime.host.allocator);
			(void)lua::l_error(l, "could not load asset");
			return null;
		}
		texture.set_filter(RLTextureFilter.BILINEAR);
		mod.textures.push({ .path = full, .texture = texture });
	};
	return &mod.textures[mod.textures.len() - 1].texture;
}

fn Rect rect_args(LuaState* l, bool* ok)
{
	*ok = false;
	double x, y, w, h;
	if (!lua_number(l, 1, "x must be a number", &x)) return { };
	if (!lua_number(l, 2, "y must be a number", &y)) return { };
	if (!lua_number(l, 3, "width must be a number", &w)) return { };
	if (!lua_number(l, 4, "height must be a number", &h)) return { };
	if (w < 0)
	{
		x += w;
		w = -w;
	}
	if (h < 0)
	{
		y += h;
		h = -h;
	}
	*ok = true;
	return {
		.x = clamp_coordinate(x),
		.y = clamp_coordinate(y),
		.width = clamp_coordinate(w),
		.height = clamp_coordinate(h)
	};
}

fn int api_draw_clear(LuaState* l)
{
	if (!require_render(l)) return 0;
	RLColor color = color_arg(l, 1);
	rl::draw_rectangle(0, 0, rl::get_screen_width(), rl::get_screen_height(), color);
	return 0;
}

fn int api_draw_rect(LuaState* l)
{
	if (!require_render(l)) return 0;
	bool ok;
	Rect rect = rect_args(l, &ok);
	if (!ok) return 0;
	RLColor color = color_arg(l, 5);
	bool filled   = lua::gettop(l) >= 6 ? lua::toboolean(l, 6) != 0 : true;
	if (filled)
	{
		rl::draw_rectangle_rec(rect, color);
	}
	else
	{
		rl::draw_rectangle_lines_ex(rect, 1.0f, color);
	}
	return 0;
}

fn int api_draw_rect_lines(LuaState* l)
{
	if (!require_render(l)) return 0;
	bool ok;
	Rect rect = rect_args(l, &ok);
	if (!ok) return 0;
	RLColor color    = color_arg(l, 5);
	double thickness = 1.0;
	if (lua::gettop(l) >= 6 && !lua_number(l, 6, "thickness must be a number", &thickness)) return 0;
	float line = math::max(0.1f, clamp_coordinate(thickness));
	rl::draw_rectangle_lines_ex(rect, line, color);
	return 0;
}

fn int api_draw_line(LuaState* l)
{
	if (!require_render(l)) return 0;
	double x1, y1, x2, y2;
	if (!lua_number(l, 1, "x1 must be a number", &x1)) return 0;
	if (!lua_number(l, 2, "y1 must be a number", &y1)) return 0;
	if (!lua_number(l, 3, "x2 must be a number", &x2)) return 0;
	if (!lua_number(l, 4, "y2 must be a number", &y2)) return 0;
	RLColor color    = color_arg(l, 5);
	double thickness = 1.0;
	if (lua::gettop(l) >= 6 && !lua_number(l, 6, "thickness must be a number", &thickness)) return 0;
	float line = math::max(0.1f, clamp_coordinate(thickness));
	rl::draw_line_ex(
		{ clamp_coordinate(x1), clamp_coordinate(y1) },
		{ clamp_coordinate(x2), clamp_coordinate(y2) },
		line,
		color
	);
	return 0;
}

fn int api_draw_circle(LuaState* l)
{
	if (!require_render(l)) return 0;
	double x, y, radius;
	if (!lua_number(l, 1, "x must be a number", &x)) return 0;
	if (!lua_number(l, 2, "y must be a number", &y)) return 0;
	if (!lua_number(l, 3, "radius must be a number", &radius)) return 0;
	RLColor color = color_arg(l, 4);
	bool filled   = lua::gettop(l) >= 5 ? lua::toboolean(l, 5) != 0 : true;
	float r       = math::max(0.0f, clamp_coordinate(radius));
	if (filled)
	{
		rl::draw_circle_v({ clamp_coordinate(x), clamp_coordinate(y) }, r, color);
	}
	else
	{
		rl::draw_circle_lines_v({ clamp_coordinate(x), clamp_coordinate(y) }, r, color);
	}
	return 0;
}

fn int api_draw_text(LuaState* l)
{
	if (!require_render(l)) return 0;
	usz len;
	ZString raw = lua::tolstring(l, 1, &len);
	if (!raw)
	{
		(void)lua::l_error(l, "text must be a string");
		return 0;
	}
	if (len > MOD_TEXT_LIMIT)
	{
		(void)lua::l_error(l, "text is too long");
		return 0;
	}
	double x, y, size;
	if (!lua_number(l, 2, "x must be a number", &x)) return 0;
	if (!lua_number(l, 3, "y must be a number", &y)) return 0;
	if (!lua_number(l, 4, "size must be a number", &size)) return 0;
	RLColor color   = color_arg(l, 5);
	float font_size = (float)size.clamp(4.0, 256.0);
	@pool()
	{
		rl::draw_text_ex(
			ui::font(),
			((String)raw[0:len]).zstr_tcopy(),
			{ clamp_coordinate(x), clamp_coordinate(y) },
			(float)font_size,
			0.0f,
			color
		);
	};
	return 0;
}

fn int draw_texture_args(LuaState* l)
{
	if (!require_render(l)) return 0;
	ModRuntime* runtime = current_runtime(l);
	LuaMod* mod         = runtime_mod(runtime);
	if (!mod) return 0;
	RLTexture2D* texture = texture_for(l, runtime, mod, 1);
	if (!texture) return 0;
	double x, y, w, h;
	if (!lua_number(l, 2, "x must be a number", &x)) return 0;
	if (!lua_number(l, 3, "y must be a number", &y)) return 0;
	if (!lua_number(l, 4, "width must be a number", &w)) return 0;
	if (!lua_number(l, 5, "height must be a number", &h)) return 0;
	RLColor tint = { (char)255, (char)255, (char)255, (char)255 };
	if (lua::gettop(l) >= 6) tint = color_arg(l, 6);
	Rect dest = {
		.x = clamp_coordinate(x),
		.y = clamp_coordinate(y),
		.width = clamp_coordinate(w),
		.height = clamp_coordinate(h),
	};
	if (dest.width <= 0.0f || dest.height <= 0.0f) return 0;
	rl::draw_texture_pro(
		*texture,
		{ .x = 0.0f, .y = 0.0f, .width = (float)texture.width, .height = (float)texture.height },
		dest,
		{ 0.0f, 0.0f },
		0.0f,
		tint
	);
	return 0;
}

fn int api_draw_image(LuaState* l)
{
	return draw_texture_args(l);
}
fn int api_draw_texture(LuaState* l)
{
	return draw_texture_args(l);
}

fn void push_input_table(LuaState* l)
{
	lua::createtable(l, 0, 10);
	RLVector2 mouse = rl::get_mouse_position();
	lua::createtable(l, 0, 2);
	lua::pushnumber(l, mouse[0]);
	lua::setfield(l, -2, "x");
	lua::pushnumber(l, mouse[1]);
	lua::setfield(l, -2, "y");
	lua::setfield(l, -2, "mouse");
	lua::pushnumber(l, rl::get_mouse_wheel_move());
	lua::setfield(l, -2, "wheel");
	lua::pushboolean(l, (int)(rl::is_mouse_button_down(rl::RLMouseButton.LEFT)));
	lua::setfield(l, -2, "left_down");
	lua::pushboolean(l, (int)(rl::is_mouse_button_down(rl::RLMouseButton.RIGHT)));
	lua::setfield(l, -2, "right_down");
	lua::pushboolean(l, (int)(rl::is_mouse_button_pressed(rl::RLMouseButton.LEFT)));
	lua::setfield(l, -2, "left_pressed");
	lua::pushboolean(l, (int)(rl::is_mouse_button_pressed(rl::RLMouseButton.RIGHT)));
	lua::setfield(l, -2, "right_pressed");
}

fn void Mods.draw(&self, ModOverlay layer)
{
	if (!self.enabled || !self.allow_render || self.in_dispatch) return;
	self.in_dispatch = true;
	defer self.in_dispatch = false;
	for (sz m = 0; m < self.mods.len(); m++)
	{
		LuaMod* mod = self.mods[m];
		if (!self.mod_ready(mod) || mod.overlay != layer) continue;
		if (mod.frame_skip > 0)
		{
			mod.frame_skip--;
			continue;
		}
		double start = rl::get_time();
		mod.runtime.draw_calls = 0;
		mod.runtime.drawing = true;
		sz handler_count = mod.handlers.len();
		for (sz i = 0; i < handler_count; i++)
		{
			if (mod.handlers[i].event != ModEvent.DRAW) continue;
			self.invoke(mod, mod.handlers[i].ref, 0, "on_draw", self.frame_instruction_budget);
			if (mod.disabled) break;
		}
		mod.runtime.drawing = false;
		if (rl::get_time() - start > MOD_FRAME_TIME_BUDGET && !mod.disabled)
		{
			mod.over_budget++;
			mod.frame_skip = 2;
			@pool()
			{
				io::printfn(
					"mod %s: on_draw over frame budget (%.2f ms)",
					mod.name.zstr_tcopy(),
					(rl::get_time() - start) * 1000.0
				);
			};
			if (mod.over_budget == 1 && self.host.notifier)
			{
				@pool()
				{
					self.host.notifier.push(string::format(tmem, "Mod %s is over its frame budget", mod.name));
				};
			}
			if (mod.over_budget >= MOD_FRAME_OVER_LIMIT) self.disable_mod(mod, "repeated frame overruns");
		}
	}
}