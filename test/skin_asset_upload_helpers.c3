module yun::skin::asset_upload_helpers;

import yun::render;
import yun::skin;

render::RenderTexture[8] g_created;
int g_created_count;
int g_create_count;
int g_create_fail_at;
int g_upload_count;
int g_upload_fail_at;

fn void reset()
{
	g_created_count = 0;
	g_create_count = 0;
	g_create_fail_at = 0;
	g_upload_count = 0;
	g_upload_fail_at = 0;
}

fn void set_create_fail_at(int call)
{
	g_create_fail_at = call;
}

fn void set_upload_fail_at(int call)
{
	g_upload_fail_at = call;
}

fn int created_count()
{
	return g_created_count;
}

fn bool all_created_destroyed()
{
	for (int i = 0; i < g_created_count; i++)
	{
		if (render::render_texture_live(g_created[i])) return false;
	}
	return true;
}

fn render::RenderTexture hook_create(render::RenderTextureDesc desc, render::RenderError* error)
{
	g_create_count++;
	if (g_create_fail_at > 0 && g_create_count == g_create_fail_at)
	{
		render::render_error_set(error, render::RenderErrorKind.LIMIT, "injected texture create failure");
		return 0;
	}
	render::RenderTexture texture = render::render_texture_create(desc, error);
	if (texture != 0 && g_created_count < 8)
	{
		g_created[g_created_count] = texture;
		g_created_count++;
	}
	return texture;
}

fn bool hook_upload(render::RenderTexture texture, render::RenderTextureUpload upload, render::RenderError* error)
{
	g_upload_count++;
	if (g_upload_fail_at > 0 && g_upload_count == g_upload_fail_at)
	{
		render::render_error_set(error, render::RenderErrorKind.BACKEND_FAILURE, "injected texture upload failure");
		return false;
	}
	return render::render_texture_upload(texture, upload, error);
}

fn bool hook_live_true(render::RenderTexture texture)
{
	(void)texture;
	return true;
}

fn bool hook_destroy_false(render::RenderTexture texture)
{
	(void)texture;
	return false;
}

fn skin::RenderAssetOps create_upload_ops()
{
	return {
		.create_texture = &hook_create,
		.upload_texture = &hook_upload,
	};
}

fn skin::RenderAssetOps refused_destroy_ops()
{
	return {
		.live_texture = &hook_live_true,
		.destroy_texture = &hook_destroy_false,
	};
}