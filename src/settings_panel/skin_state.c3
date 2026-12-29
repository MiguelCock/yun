module yun::settings_panel;

import std::core::dstring;
import std::math;
import yun::config;
import yun::notify;
import yun::settings;
import yun::skin;
import yun::ui;

fn settings::SettingLayer Panel.skin_source(&self, SkinItem item, config::Config* config)
{
	switch (item)
	{
		case SkinItem.PRESET:
			return skin::preset_source();
		case SkinItem.CARD_STYLE:
			return skin::card_style_source();
		case SkinItem.FOLDER_STYLE:
			return skin::folder_style_source();
		case SkinItem.CLOSED_HEIGHT:
			return skin::closed_height_source();
		case SkinItem.LANGUAGE_COLORS:
			return skin::language_colors_source();
		case SkinItem.IMAGE_SCOPE:
			return skin::image_scope_source();
		case SkinItem.CARD_LAYOUT:
			if (config == null) return settings::SettingLayer.DEFAULT;
			return config.settings.source(settings::SettingId.CANVAS_CARD_LAYOUT);
		case SkinItem.SURFACE:
			return skin::surface_source_any(self.skin_surface);
		case SkinItem.BROWSE:
			return settings::SettingLayer.DEFAULT;
		case SkinItem.IMAGE:
		case SkinItem.FIT:
		case SkinItem.OPACITY:
		case SkinItem.TINT:
		case SkinItem.SCRIM:
		case SkinItem.SPEED:
		case SkinItem.FPS:
			{
				int field = skin_field_for(item);
				if (field < 0) return settings::SettingLayer.DEFAULT;
				return skin::surface_source(self.skin_surface, (skin::SurfaceField)field);
			}
		case SkinItem.RELOAD:
		case SkinItem.RESET:
		case SkinItem.COUNT:
			return settings::SettingLayer.DEFAULT;
	}
}

fn void Panel.skin_value_text(&self, DString* out, SkinItem item, config::Config* config)
{
	skin::SurfaceConfig surface = skin::surface(self.skin_surface);
	switch (item)
	{
		case SkinItem.PRESET:
			out.append_string(skin::preset());
		case SkinItem.CARD_STYLE:
			out.append_string(skin::card_style_name(skin::card_style()));
		case SkinItem.FOLDER_STYLE:
			out.append_string(skin::folder_style_name(skin::folder_style()));
		case SkinItem.CLOSED_HEIGHT:
			(void)out.appendf("%.0f", (double)skin::closed_height());
		case SkinItem.LANGUAGE_COLORS:
			out.append_string(skin::language_colors() ? "On" : "Off");
		case SkinItem.IMAGE_SCOPE:
			out.append_string(skin::image_scope_name(skin::image_scope()));
		case SkinItem.CARD_LAYOUT:
			if (config != null) out.append_string(config.settings.get_string(settings::SettingId.CANVAS_CARD_LAYOUT));
		case SkinItem.SURFACE:
			out.append_string(skin::surface_name(self.skin_surface));
		case SkinItem.IMAGE:
			if (surface.image.len > 0)
			{
				out.append_string(surface.image);
			}
			else
			{
				out.append_string("(none)");
			}
		case SkinItem.BROWSE:
			out.append_string("Enter");
		case SkinItem.FIT:
			out.append_string(skin::fit_name(surface.fit));
		case SkinItem.OPACITY:
			(void)out.appendf("%.2f", (double)surface.opacity);
		case SkinItem.TINT:
			skin::append_color(out, surface.tint);
		case SkinItem.SCRIM:
			skin::append_color(out, surface.scrim);
		case SkinItem.SPEED:
			(void)out.appendf("%.2f", (double)surface.speed);
		case SkinItem.FPS:
			(void)out.appendf("%.0f", (double)surface.fps);
		case SkinItem.RELOAD:
			out.append_string("Enter");
		case SkinItem.RESET:
			out.append_string("Enter");
		case SkinItem.COUNT:
			break;
	}
}

fn void Panel.start_skin_edit(&self, config::Config* config)
{
	int index = self.selected_skin();
	if (index < 0) return;
	SkinItem item = (SkinItem)index;
	if (!skin_item_is_text(item)) return;
	DString text;
	text.init(tmem, 64);
	skin::SurfaceConfig surface = skin::surface(self.skin_surface);
	if (item == SkinItem.IMAGE) text.append_string(surface.image);
	if (item == SkinItem.TINT) skin::append_color(&text, surface.tint);
	if (item == SkinItem.SCRIM) skin::append_color(&text, surface.scrim);
	String value = text.str_view();
	usz count    = ui::utf8_prefix_len(value, SKIN_EDIT_MAX);
	for (usz i = 0; i < count; i++) self.skin_edit_buf[i] = value[i];
	self.skin_edit_len = (int)count;
	self.skin_edit_buf[self.skin_edit_len] = 0;
	self.skin_edit_item = item;
	self.skin_editing = true;
	self.editing = false;
	text.free();
}

fn bool Panel.commit_skin_edit(
	&self,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	if (!self.skin_editing) return false;
	if (config == null) return false;
	SkinItem item                = self.skin_edit_item;
	String value                 = (String)self.skin_edit_buf[0:self.skin_edit_len];
	settings::SettingLayer layer = self.scope;
	if (!project_open) layer = settings::SettingLayer.GLOBAL;
	if (item == SkinItem.IMAGE)
	{
		if (value.len > 0 && !image_path_supported(value))
		{
			if (notifier != null) notifier.push("Use a PNG, JPG, JPEG, GIF, or BMP image");
			return false;
		}
		skin::set_surface_image(self.skin_surface, value, layer);
	}
	else if (item == SkinItem.TINT || item == SkinItem.SCRIM)
	{
		if (value.len == 0)
		{
			skin::clear_surface_field(
				self.skin_surface,
				item == SkinItem.TINT ? skin::SurfaceField.TINT : skin::SurfaceField.SCRIM,
				layer
			);
		}
		else if (!skin::color_valid(value))
		{
			if (notifier != null) notifier.push("Use #rrggbb or #rrggbbaa");
			return false;
		}
		else if (item == SkinItem.TINT)
		{
			skin::set_surface_tint(self.skin_surface, skin::parse_color(value, { 255, 255, 255, 255 }), layer);
		}
		else
		{
			skin::set_surface_scrim(self.skin_surface, skin::parse_color(value, { 0, 0, 0, 0 }), layer);
		}
	}
	else
	{
		return false;
	}
	self.skin_editing = false;
	self.persist(config, project_open, project_root);
	return true;
}

fn void Panel.change_skin(
	&self,
	config::Config* config,
	int dir,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	if (dir == 0) return;
	int index = self.selected_skin();
	if (index < 0) return;
	SkinItem item = (SkinItem)index;
	if (skin_item_is_text(item))
	{
		self.start_skin_edit(config);
		return;
	}
	settings::SettingLayer layer = self.scope;
	if (!project_open) layer = settings::SettingLayer.GLOBAL;
	switch (item)
	{
		case SkinItem.PRESET:
			skin::set_preset(enum_next(skin::PRESET_NAMES, skin::preset(), dir), layer);
		case SkinItem.CARD_STYLE:
			skin::set_card_style(
				skin::card_style_for_name(
					enum_next(skin::CARD_STYLE_NAMES, skin::card_style_name(skin::card_style()), dir)
				),
				layer
			);
		case SkinItem.FOLDER_STYLE:
			skin::set_folder_style(
				skin::folder_style_for_name(
					enum_next(skin::FOLDER_STYLE_NAMES, skin::folder_style_name(skin::folder_style()), dir)
				),
				layer
			);
		case SkinItem.CLOSED_HEIGHT:
			skin::set_closed_height(
				math::clamp(skin::closed_height() + (float)dir * SKIN_CLOSED_STEP, 40.0f, 240.0f),
				layer
			);
		case SkinItem.LANGUAGE_COLORS:
			skin::set_language_colors(!skin::language_colors(), layer);
		case SkinItem.IMAGE_SCOPE:
			skin::set_image_scope(
				skin::image_scope_for_name(
					enum_next(skin::IMAGE_SCOPE_NAMES, skin::image_scope_name(skin::image_scope()), dir)
				),
				layer
			);
		case SkinItem.CARD_LAYOUT:
			if (config == null) return;
			config.settings.set_string(
				settings::SettingId.CANVAS_CARD_LAYOUT,
				enum_next(
					settings::setting_options(settings::SettingId.CANVAS_CARD_LAYOUT),
					config.settings.get_string(settings::SettingId.CANVAS_CARD_LAYOUT),
					dir
				),
				layer
			);
		case SkinItem.SURFACE:
			{
				int count = (int)skin::SurfaceId.COUNT;
				int next  = ((int)self.skin_surface + dir + count) % count;
				self.skin_surface = (skin::SurfaceId)next;
				return;
			}
		case SkinItem.IMAGE:
		case SkinItem.TINT:
		case SkinItem.SCRIM:
			self.start_skin_edit(config);
			return;
		case SkinItem.BROWSE:
			self.open_image_picker(project_open, project_root);
			return;
		case SkinItem.FIT:
			{
				skin::SurfaceConfig surface = skin::surface(self.skin_surface);
				skin::set_surface_fit(
					self.skin_surface,
					skin::fit_for_name(enum_next(skin::FIT_NAMES, skin::fit_name(surface.fit), dir)),
					layer
				);
				break;
			}
		case SkinItem.OPACITY:
			{
				skin::SurfaceConfig surface = skin::surface(self.skin_surface);
				skin::set_surface_opacity(
					self.skin_surface,
					math::clamp(
						surface.opacity + (float)dir * SKIN_OPACITY_STEP,
						skin::SURFACE_OPACITY_MIN,
						skin::SURFACE_OPACITY_MAX
					),
					layer
				);
				break;
			}
		case SkinItem.SPEED:
			{
				skin::SurfaceConfig surface = skin::surface(self.skin_surface);
				skin::set_surface_speed(
					self.skin_surface,
					math::clamp(surface.speed + (float)dir * SKIN_SPEED_STEP, 0.0f, 10.0f),
					layer
				);
				break;
			}
		case SkinItem.FPS:
			{
				skin::SurfaceConfig surface = skin::surface(self.skin_surface);
				skin::set_surface_fps(
					self.skin_surface,
					math::clamp(
						surface.fps + (float)dir * SKIN_FPS_STEP,
						skin::SURFACE_FPS_MIN,
						skin::SURFACE_FPS_MAX
					),
					layer
				);
				break;
			}
		case SkinItem.RELOAD:
			if (config == null) return;
			config.reload_skin(project_root);
			if (notifier != null) notifier.push("Skin reloaded");
			return;
		case SkinItem.RESET:
			skin::clear_layer(layer);
			self.persist(config, project_open, project_root);
			if (notifier != null) notifier.push("Skin reset");
			return;
		case SkinItem.COUNT:
			return;
	}
	self.persist(config, project_open, project_root);
}

fn void Panel.activate_skin(
	&self,
	config::Config* config,
	bool project_open,
	String project_root,
	notify::Notifier* notifier
)
{
	int index = self.selected_skin();
	if (index < 0) return;
	if (skin_item_is_text((SkinItem)index))
	{
		self.start_skin_edit(config);
		return;
	}
	self.change_skin(config, 1, project_open, project_root, notifier);
}