// Flutter port of engine.ts (bodyShape, bevel, rim and refraction) and GlassLens.
// https://github.com/bilalgursen/liquid-glass/tree/ce60ac1563d41a28db965233eeb793e6608b7774
// Copyright (c) 2026 Bilal Abdullah Gürşen. MIT, see licenses/liquid_glass/LICENSE.
#include <flutter/runtime_effect.glsl>

uniform vec2 uTextureSize;
uniform vec2 uCenter;
uniform vec2 uHalf;
uniform vec2 uDrop; // x relative to lens, radius
uniform float uTravel;
uniform float uDark;
uniform float uPixel;
uniform sampler2D uLabels;
out vec4 fragColor;

// A single distance field keeps the neck continuous, including its normals.
float bodyShape(vec2 p) {
  vec2 q = vec2(max(abs(p.x) - (uHalf.x - uHalf.y), 0.0), p.y);
  float body = length(q) - uHalf.y;
  if (uDrop.y > 0.0) {
    float d = length(p - vec2(uDrop.x, 0.0)) - uDrop.y;
    float k = uDrop.y * 1.35;
    float h = clamp(0.5 + 0.5 * (d - body) / k, 0.0, 1.0);
    body = mix(d, body, h) - k * h * (1.0 - h);
  }
  return body;
}

void main() {
  vec2 pos = FlutterFragCoord().xy;
  vec2 p = pos - uCenter;
  float dist = bodyShape(p);
  float shadow = 1.0 - smoothstep(-1.5, 6.5, bodyShape(p - vec2(0.0, 2.0)));
  vec4 glass = vec4(0.0, 0.0, 0.0, 1.0) * shadow * mix(0.11, 0.44, uDark);
  vec2 at = pos;
  if (dist < uPixel) {
    vec2 dx = vec2(0.45, 0.0);
    vec2 grad = vec2(bodyShape(p + dx) - bodyShape(p - dx),
                     bodyShape(p + dx.yx) - bodyShape(p - dx.yx));
    vec2 dir = grad / max(length(grad), 0.001);
    float bevel = uHalf.y * 0.45;
    float edge = 1.0 - smoothstep(0.0, bevel, -dist);
    float mask = 1.0 - smoothstep(-0.68 * uPixel, 0.68 * uPixel, dist);
    // Refract only the moving lens. Keep type sharp at rest and along the seam.
    float bend = uHalf.y * 0.14 * edge * edge;
    vec2 magnify = vec2(clamp(p.x, -uHalf.y, uHalf.y), p.y) * 0.106;
    at -= (magnify + dir * bend) * uTravel * smoothstep(0.0, 3.5, -dist);

    float lightCos = dot(dir, vec2(-0.55, -0.835));
    float facing = max(lightCos, 0.0);
    float away = max(-lightCos, 0.0);
    float aimed = facing * facing * 0.90 + away * away * 0.55;
    float rimW = max(0.55, uPixel * 0.8);
    float rimLine = 1.0 - smoothstep(0.0, rimW * 1.6, abs(dist + rimW * 1.8));
    float hx = (dist + bevel * 0.45) / (bevel * 0.26);
    float ring = exp(-hx * hx);
    float ny = p.y / uHalf.y;
    float baseLum = mix(0.97, 0.26, uDark);
    float topSheen = (1.0 - smoothstep(-0.9, 0.35, ny)) * mix(0.03, 0.10, uDark);
    float bevelShade = edge * mix(0.105, 0.08, uDark)
                     + ring * (mix(0.018, 0.025, uDark) + mix(0.042, 0.045, uDark) * away);
    float specular = (rimLine * aimed + pow(edge, 6.0) * facing * 0.50) * mix(0.62, 0.58, uDark);
    float caustic = smoothstep(0.58, 1.0, ny) * mix(0.08, 0.10, uDark);
    float outerHairline = (1.0 - smoothstep(0.0, rimW * 1.4, abs(dist + rimW * 0.4)))
                        * mix(0.075, 0.0, uDark);
    float lum = clamp(baseLum + topSheen - bevelShade + specular + caustic - outerHairline, 0.0, 1.0);
    vec3 tint = vec3(lum);
    float alpha = clamp(
      mix(mix(0.76, 0.52, uTravel), mix(0.56, 0.38, uTravel), uDark)
        + edge * mix(0.20, 0.26, uDark),
      0.0,
      1.0
    );
    glass = mix(glass, vec4(tint * alpha, alpha), mask);
  }
  vec4 label = texture(uLabels, at / uTextureSize);
  fragColor = label + glass * (1.0 - label.a);
}
