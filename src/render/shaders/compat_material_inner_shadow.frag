#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
in vec2 fragPos;
uniform sampler2D texture0;
uniform vec4 u_rect;
uniform float u_radius;
uniform float u_top_only;
uniform vec4 u_color;
uniform float u_fade;
out vec4 finalColor;
void main() {
  if (u_rect.z <= 0.0 || u_rect.w <= 0.0) discard;
  vec2 halfSize = u_rect.zw * 0.5;
  vec2 p = fragPos - u_rect.xy - halfSize;
  if (abs(p.x) > halfSize.x || abs(p.y) > halfSize.y) discard;
  if (u_radius > 0.0) {
    if (u_top_only > 0.5) {
      float r = min(u_radius, min(halfSize.x, halfSize.y * 2.0));
      vec2 corner = vec2(halfSize.x - r, -(halfSize.y - r));
      float edge_y = u_top_only < 1.5 ? p.y : -p.y;
      vec2 tp = vec2(abs(p.x), edge_y);
      if (r > 0.0 && tp.x > corner.x && tp.y < corner.y && distance(tp, corner) > r) discard;
    } else {
      vec2 q = abs(p) - (halfSize - vec2(u_radius));
      float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - u_radius;
      if (d > 0.0) discard;
    }
  }
  float fade = clamp(u_fade, 0.0001, min(halfSize.x, halfSize.y));
  float edge = min(halfSize.x - p.x, halfSize.y - p.y);
  float t = clamp(edge / fade, 0.0, 1.0);
  float falloff = (1.0 - t) * (1.0 - t);
  float alpha = u_color.a * falloff;
  if (alpha <= 0.0) discard;
  finalColor = vec4(u_color.rgb, alpha);
}
