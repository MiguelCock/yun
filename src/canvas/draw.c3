module yun::canvas;

import raylib6::rl;
import std::math;
import yun::render;
import yun::skin;
import yun::style;
import yun::theme;
import yun::ui;

fn void Canvas.draw_crosshair(&self)
{
	if (self.camera_mode != CameraMode.FREE || self.camera_manual) return;
	Rect usable = self.usable_rect();
	if (usable.width <= 0.0f || usable.height <= 0.0f) return;
	float cx     = usable.x + usable.width * 0.5f;
	float cy     = usable.y + usable.height * 0.5f;
	float gap    = ui::pxf(4.0f);
	float arm    = ui::pxf(12.0f);
	float thin   = ui::pxf(2.0f);
	float halo   = thin + ui::pxf(2.0f);
	RLColor ring = theme::current().focus_ring;
	RLColor dark = { 0, 0, 0, 170 };
	for (int pass = 0; pass < 2; pass++)
	{
		float thickness = pass == 0 ? halo : thin;
		RLColor color   = pass == 0 ? dark : ring;
		render::render_workspace_line({ cx - gap - arm, cy }, { cx - gap, cy }, thickness, color);
		render::render_workspace_line({ cx + gap, cy }, { cx + gap + arm, cy }, thickness, color);
		render::render_workspace_line({ cx, cy - gap - arm }, { cx, cy - gap }, thickness, color);
		render::render_workspace_line({ cx, cy + gap }, { cx, cy + gap + arm }, thickness, color);
	}
	render::render_workspace_circle({ cx, cy }, ui::pxf(1.5f), ring);
}

fn void Canvas.draw(&self)
{
	style::sync_chrome();
	Rect screen = {
		.x = 0.0f,
		.y = 0.0f,
		.width = (float)rl::get_screen_width(),
		.height = (float)rl::get_screen_height(),
	};
	render::render_workspace_rounded_rect(screen, 0.0f, theme::current().window_bg);
	if (skin::surface_ready(skin::SurfaceId.APP))
	{
		render::render_workspace_legacy_begin();
		(void)skin::draw_screen(skin::SurfaceId.APP, screen, 0.0f);
		render::render_workspace_legacy_end();
	}
	if (g_canvas_settings.grid && g_canvas_settings.grid_style == GridStyle.CROSSES)
	{
		self.draw_grid_crosses();
	}
	else
	{
		RenderCamera2D camera = {
			.offset = self.camera.offset,
			.target = self.camera.target,
			.rotation_radians = math::deg_to_rad(self.camera.rotation),
			.zoom = self.camera.zoom,
		};
		render::render_workspace_push_camera(camera);
		self.draw_grid();
		render::render_workspace_pop_transform();
	}
}