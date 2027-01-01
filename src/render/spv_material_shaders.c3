module yun::render;

const int RENDER_SPV_MATERIAL_ROUNDED_FRAG_WORDS      = 1184;
const int RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_WORDS = 1373;

fn void render_spv_material_rounded_frag_fill(uint* out)
{
	usz offset = 0;
	foreach (word : RENDER_SPV_MATERIAL_ROUNDED_FRAG_0) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_ROUNDED_FRAG_1) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_ROUNDED_FRAG_2) out[offset++] = word;
}

fn void render_spv_material_inner_shadow_frag_fill(uint* out)
{
	usz offset = 0;
	foreach (word : RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_0) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_1) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_2) out[offset++] = word;
	foreach (word : RENDER_SPV_MATERIAL_INNER_SHADOW_FRAG_3) out[offset++] = word;
}