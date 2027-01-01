#version 330
in vec2 fragTexCoord;
in vec4 fragColor;
in vec2 fragPos;
uniform sampler2D texture0;
uniform vec4 u_rect;
uniform float u_radius;
uniform float u_top_only;
uniform vec4 u_color;
uniform float u_blur;
uniform float u_refraction;
uniform float u_edge;
uniform vec3 u_edge_color;
out vec4 finalColor;

void main() {
  if (u_rect.z <= 0.0 || u_rect.w <= 0.0) discard;
  vec2 halfSize = u_rect.zw * 0.5;
  vec2 p = fragPos - u_rect.xy - halfSize;
  if (abs(p.x) > halfSize.x || abs(p.y) > halfSize.y) discard;
  float radius = max(u_radius, 0.0);
  float dist = 0.0;
  if (radius > 0.0) {
    if (u_top_only > 0.5) {
      float r = min(radius, min(halfSize.x, halfSize.y * 2.0));
      vec2 corner = vec2(halfSize.x - r, -(halfSize.y - r));
      float edge_y = u_top_only < 1.5 ? p.y : -p.y;
      vec2 tp = vec2(abs(p.x), edge_y);
      if (r > 0.0 && tp.x > corner.x && tp.y < corner.y && distance(tp, corner) > r) discard;
      vec2 q = abs(p) - (halfSize - vec2(min(radius, min(halfSize.x, halfSize.y))));
      dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - min(radius, min(halfSize.x, halfSize.y));
    } else {
      vec2 q = abs(p) - (halfSize - vec2(radius));
      dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
      if (dist > 0.0) discard;
    }
  } else {
    vec2 q = abs(p) - halfSize;
    dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0);
    if (dist > 0.0) discard;
  }
  vec2 size = max(u_rect.zw, vec2(1.0));
  float rimWidth = max(1.0, min(halfSize.x, halfSize.y) * 0.18);
  float rim = clamp(1.0 + dist / rimWidth, 0.0, 1.0);
  rim = rim * rim * (3.0 - 2.0 * rim);
  vec2 normalizedP = p / max(halfSize, vec2(1.0));
  vec2 direction = normalizedP;
  if (dot(direction, direction) > 1.0) direction = normalize(direction);
  vec2 uv = fragTexCoord;
  float blur = clamp(u_blur, 0.0, 16.0);
  float refraction = clamp(u_refraction, 0.0, 8.0);
  if (refraction > 0.0) {
    vec2 n = normalize(direction + vec2(0.0001, 0.0001));
    uv += n * (refraction * rim) / size;
  }
  vec3 blurred;
  if (blur > 0.0) {
    vec2 blurStep = min(vec2(blur) / size, vec2(0.25));
    vec2 axis = blurStep;
    blurred = texture(texture0, uv).rgb * 0.36;
    blurred += texture(texture0, uv + vec2(axis.x, 0.0)).rgb * 0.16;
    blurred += texture(texture0, uv - vec2(axis.x, 0.0)).rgb * 0.16;
    blurred += texture(texture0, uv + vec2(0.0, axis.y)).rgb * 0.16;
    blurred += texture(texture0, uv - vec2(0.0, axis.y)).rgb * 0.16;
  } else {
    blurred = texture(texture0, uv).rgb;
  }
  vec3 tint = u_color.rgb;
  float strength = clamp(u_color.a, 0.0, 1.0);
  vec3 color = mix(blurred, tint, strength);
  vec3 highlight = mix(tint, vec3(1.0), 0.55);
  if (u_edge_color.r + u_edge_color.g + u_edge_color.b > 0.001) {
    highlight = u_edge_color;
  }
  float edge = clamp(u_edge, 0.0, 1.0);
  color = mix(color, highlight, rim * edge * 0.6);
  finalColor = vec4(color * fragColor.rgb, fragColor.a);
}
