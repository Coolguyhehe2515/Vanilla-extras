#ifndef VE_REFLECTION_SH
#define VE_REFLECTION_SH

// ---- settings --------------------------------------------------------------
#define VE_SUN_REFLECTION          // comment out to turn off
#define VE_SUN_REFLECT_STRENGTH 0.9
#define VE_SUN_REFLECT_SIZE 0.3    // half width of the sun image on the sky
#define VE_SUN_DIRECTION 1.0       // use -1.0 if it shows up opposite the real sun

// Light to add to a water pixel. viewDir points from the camera to the pixel,
// timeOfDay is 0 at noon and 0.25 at sunset.
vec3 veSunReflection(vec3 viewDir, float timeOfDay) {
  float angle = 6.28318530718*timeOfDay;
  // rises in the east (+x), sets in the west (-x)
  vec3 sunDir = vec3(-VE_SUN_DIRECTION*sin(angle), cos(angle), 0.0);

  vec3 refl = vec3(viewDir.x, -viewDir.y, viewDir.z);
  float facing = dot(refl, sunDir);
  if (facing <= 0.0 || sunDir.y <= -0.1) {
    return vec3_splat(0.0);
  }

  // project the reflected ray onto the square the sun is drawn on
  vec3 side = vec3(0.0, 0.0, 1.0);
  vec3 up = vec3(-sunDir.y, sunDir.x, 0.0);
  vec2 uv = vec2(dot(refl, side), dot(refl, up))/(facing*2.0*VE_SUN_REFLECT_SIZE) + vec2_splat(0.5);
  if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
    return vec3_splat(0.0);
  }

  float horizonFade = smoothstep(-0.1, 0.15, sunDir.y);
  // stronger at grazing angles
  float fresnel = 0.5 + 0.5*(1.0 - clamp(-viewDir.y, 0.0, 1.0));
  return texture2DLod(s_SunTexture, uv, 0.0).rgb*(VE_SUN_REFLECT_STRENGTH*horizonFade*fresnel);
}

#endif
