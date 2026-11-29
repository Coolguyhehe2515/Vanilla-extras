/*
Plant detection and wave motion adapted from Newb X Legacy.

MIT License

Copyright (c) 2024 devendrn

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the “Software”), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
*/
#ifndef VE_WAVING_SH
#define VE_WAVING_SH

// ---- settings --------------------------------------------------------------
#define VE_PLANT_WAVE 0.05        // sway distance in blocks
#define VE_PLANT_WAVE_SPEED 2.8
#define VE_WATER_WAVE 0.06        // water surface dip in blocks
#define VE_WATER_WAVE_SPEED 1.6
#define VE_UNDERWATER_WAVE 0.04   // underwater block wobble in blocks
#define VE_UNDERWATER_WAVE_SPEED 1.7
#define VE_WAVE_RANGE 13.0        // blocks; further away stays still (water: 2x)
#define VE_WAVE_TINTED            // also wave tinted grass/leaves, vines and crops
//#define VE_DEBUG_WAVE           // red = matched by texN, blue = other rules, green = water

// texN assumes a terrain atlas of 64 x 32 tiles (vanilla 1024x512).
#define VE_ATLAS_COLS 64.0
#define VE_ATLAS_ROWS 32.0

float veNoise1D(float x) {
  float x0 = floor(x);
  float f = x - x0;
  f *= f*(3.0 - 2.0*f);
  return mix(fract(sin(x0)*84.85), fract(sin(x0 + 1.0)*84.85), f);
}

float veRand(vec2 n) {
  return fract(37.45*sin(dot(n, vec2(4.36, 8.28))));
}

// texN values are for 1.26.50 vanilla textures.
void veTexNPlants(inout bool shouldWave, inout bool byTexN, vec2 uv0, bool isTop) {
  // tiles are counted left to right, top to bottom, starting at 0
  int texN = 64*int(uv0.y*VE_ATLAS_ROWS) + int(uv0.x*VE_ATLAS_COLS);

  if ( // full
    (texN>=18 && texN<=21) || // Azeala Leaves and Flowering Azeala Leaves (Fixed)
    (texN>=180 && texN<=183) || // Cave Vines (Fixed)
    (texN>=189 && texN<=190) || // Cherry Leaves (Fixed) 
    (texN>=449 && texN<=461) || (texN==687) || // tall flowers/plants top (Fixed)
    (texN>=780 && texN<=781) || // Orange Poplar Leaves (New)
    (texN>=810 && texN<=811) || // Pale Hanging Moss (Fixed)
    (texN>=817 && texN<=818) || // Pale Oak Leaves (Fixed)
    (texN>=846 && texN<=849) || (texN>=852 && texN<=853) || // Pitcher Plant (Fixed)
    (texN>=940 && texN<=941) || // Red Poplar Leaves (New)
    (texN>=1226 && texN<=1227) // Yellow Poplar Leaves (New)
  ) {
    shouldWave = true;
    byTexN = true;
  } else if ( // top only
    (texN==6) || // Acacia Sappling
    (texN==8) || // Allium 
    (texN==25) || // Azure Bluet
    (texN==85) || // Birch sappling
    (texN==111) || // Blue Orchid (Fixed)
    (texN==148) || // Cactus Flower (Fixed)
    (texN==195) || // Cherry Blossom Sapling (Fixed)
    (texN==226) || // Closed Eyeblossom (Fixed)
    (texN==339) || // Cornflower (Fixed)
    (texN==391) || // Dandelion (Fixed)
    (texN==394) || // Dark Oak Sappling (Fixed)
    (texN==400) || // Dead Bush (Fixed)
    // (texN>449 && texN<461) || // tall flowers/plants bottom (Fixed)
    (texN>=534 && texN<=535) || // Firefly Bush (Fixed)
    (texN==568) || // Golden Dandelion (Fixed)
    (texN==649) || // Jungle Sappling (Fixed)
    (texN==688) || // Lily of the Valley (Fixed)
    (texN>=726 && texN<=728) || // Mangrove Propagule (Fixed)
    (texN==764) || // Oak Sappling (Fixed)
    (texN>=773 && texN<=775) || // Open Eyeblossom (Fixed)
    (texN==786) || // Orange Tulip (Fixed)
    (texN==788) || // Oxeye Daisy (Fixed)
    (texN==822) || // Pale Oak Sappling (Fixed)
    (texN==838) || // Pink Tulip (Fixed)
    (texN==881) || // Poplar Sapling (New)
    (texN==883) || // Poppy (Fixed)
    (texN==937) || // Red Tulip (Fixed)
    (texN==938) || // White Tulip (Fixed)
    (texN==943) || // Red Shrub (New)
    (texN==973) ||  // Spruce Sappling (Fixed)
    (texN==1040) || // Spore Blossom Petal (Fixed)
    (texN>=1111 && texN<=1114) || // Sweet Berries Bush (Fixed)
    (texN==1116) || // Tall Dry Grass (Fixed)
    (texN>=1121 && texN<=1123) || // Torch Flowers (Fixed)
    (texN==1220) // Wither Rose (Fixed)
  ) {
    shouldWave = isTop;
    byTexN = true;
  } else if ( // bottom only
    (texN==23 || texN==551) ||  // Azalea (Fixed)
    (texN==617) // Hanging Roots (Fixed)
  ) { 
    shouldWave = !isTop;
    byTexN = true;
  }
}

// cPos is the chunk-local vertex position. All wave phases repeat every 16
// blocks, so neighbouring chunks stay joined.
void vePlantWave(
  inout vec3 worldPos, inout vec4 color, vec3 cPos, vec4 vertexColor, vec2 uv0,
  float skyLight, float camDist, float t
) {
  if (camDist > VE_WAVE_RANGE) {
    return;
  }

  vec3 bPos = fract(cPos);
  bool isTop = fract(uv0.y*VE_ATLAS_ROWS) < 0.5;
  bool isColored = vertexColor.r != vertexColor.g || vertexColor.r != vertexColor.b;

  bool shouldWave = false;
  bool byTexN = false;
  bool isLeaves = false;
  bool isVines = false;
  bool isGrass = false;

#ifdef VE_WAVE_TINTED
  vec2 bPosC = abs(bPos.xz - 0.5);
  vec2 bPosH = fract(bPos.xz*2.0);
  isLeaves = (isColored && (bPos.x + bPos.y + bPos.z) < 0.001) || vertexColor.a == 0.0;
  #ifdef SEASONS
  isLeaves = true;
  #endif
  isGrass = vertexColor.r < 1.9*vertexColor.g;
  isVines = (bPosC.x == 0.453125 && bPos.z == 0.0) || (bPosC.y == 0.453125 && bPos.x == 0.0);
  bool isFarmPlant = bPos.y == 0.9375 && (bPosC.x == 0.25 || bPosC.y == 0.25);
  bool isLeafLitter = bPos.y == 0.015625 && (bPosH.x + bPosH.y) == 0.0;
  shouldWave = ((isLeaves || isGrass || isVines) && isColored && !isLeafLitter) || (isFarmPlant && isTop);
#endif

  veTexNPlants(shouldWave, byTexN, uv0, isTop);

  if (!shouldWave) {
    return;
  }

  float fade = 2.0*max((camDist/VE_WAVE_RANGE) - 0.5, 0.0);
  float wave = VE_PLANT_WAVE*skyLight*skyLight*veNoise1D(t*0.36)*(1.0 - fade*fade);
  vec3 tiled = fract(cPos*0.0625);

  if (isLeaves) {
    wave *= 0.5;
  } else if (isVines) {
    wave *= fract(0.01 + tiled.y*0.5);
  } else if (isGrass && isColored && !isTop) {
    // keeps the base of grass nearly still
    wave *= bPos.y > 0.0 ? bPos.y - 1.0 : 0.0;
  }

  float phase = dot(cPos, vec3_splat(0.7853981634)) + veRand(tiled.xz + vec2_splat(tiled.y));
  wave *= 1.0 + sin(t*VE_PLANT_WAVE_SPEED + phase);
  worldPos -= vec3(wave, wave*wave*0.5, wave);

#if defined(VE_DEBUG_WAVE) && !defined(SEASONS)
  color.rgb = byTexN ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 0.3, 1.0);
#endif
}

// Same test as Newb X Legacy: underwater fog starts at the camera and is blue or green.
bool veIsUnderwater(vec3 fogColor, vec2 fogControl) {
  return fogControl.x == 0.0 && fogControl.y < 0.8 && (fogColor.b > fogColor.r || fogColor.g > fogColor.r);
}

// Wobbles every terrain vertex. Frequencies are multiples of PI/8, so the offset
// repeats every 16 blocks and blocks stay joined, including across chunks.
void veUnderwaterWave(inout vec3 worldPos, vec3 cPos, float camDist, float t) {
  vec3 phase = vec3(
    dot(cPos.yz, vec2(0.7853981634, 1.1780972451)),
    dot(cPos.xz, vec2(1.1780972451, 0.7853981634)),
    dot(cPos.xy, vec2(0.7853981634, 1.1780972451))
  );
  // weaker right next to the camera
  float strength = VE_UNDERWATER_WAVE*clamp(0.5*camDist, 0.0, 1.0);
  worldPos += strength*sin(phase + vec3_splat(t*VE_UNDERWATER_WAVE_SPEED));
}

void veWaterWave(inout vec3 worldPos, inout vec4 color, vec3 cPos, float camDist, float t) {
  // only surface vertices, which sit between block heights
  if (fract(cPos.y) < 0.01) {
    return;
  }

  float fade = 1.0 - smoothstep(VE_WAVE_RANGE, 2.0*VE_WAVE_RANGE, camDist);
  float s = sin(cPos.x*0.7853981634 + t*VE_WATER_WAVE_SPEED)
          * sin(cPos.z*1.1780972451 + t*VE_WATER_WAVE_SPEED*1.3);
  // only moves downwards, so water never rises into the block above
  worldPos.y -= VE_WATER_WAVE*(0.5 + 0.5*s)*fade;

#ifdef VE_DEBUG_WAVE
  color.rgb = vec3(0.0, 1.0, 0.0);
#endif
}

#endif
