/*
Adapted from AvaloniaSilkEffects Lumiere / Folia light-field renderer.
MIT License

Copyright (c) 2026 Linsxyx

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

#version 460 core
#include <flutter/runtime_effect.glsl>
out vec4 finalColor;

#define MAX_BEAMS 6

uniform float uAlpha;
uniform vec4 uBeamA0;
uniform vec4 uBeamA1;
uniform vec4 uBeamA2;
uniform vec4 uBeamA3;
uniform vec4 uBeamA4;
uniform vec4 uBeamA5; // ox, oy, dx, dy
uniform vec4 uBeamB0;
uniform vec4 uBeamB1;
uniform vec4 uBeamB2;
uniform vec4 uBeamB3;
uniform vec4 uBeamB4;
uniform vec4 uBeamB5; // halfWidth, tanSpread, softness, length
uniform vec4 uBeamC0;
uniform vec4 uBeamC1;
uniform vec4 uBeamC2;
uniform vec4 uBeamC3;
uniform vec4 uBeamC4;
uniform vec4 uBeamC5; // intensity, streaks, streakFreq, streakPhase
uniform vec4 uBeamD0;
uniform vec4 uBeamD1;
uniform vec4 uBeamD2;
uniform vec4 uBeamD3;
uniform vec4 uBeamD4;
uniform vec4 uBeamD5; // r, g, b, core
uniform vec4 uBeamE0;
uniform vec4 uBeamE1;
uniform vec4 uBeamE2;
uniform vec4 uBeamE3;
uniform vec4 uBeamE4;
uniform vec4 uBeamE5; // gobo: pattern, frequency, duty, phase
uniform vec4 uBeamF0;
uniform vec4 uBeamF1;
uniform vec4 uBeamF2;
uniform vec4 uBeamF3;
uniform vec4 uBeamF4;
uniform vec4 uBeamF5; // spectrum, reach, 0, 0
uniform vec4 uFrame;            // width, height, time, beamCount
uniform vec4 uFogA;             // density, tyndallBase, scale, warp
uniform vec4 uFogB;             // driftX, driftY, ambient, octaves
uniform vec3 uFogColor;
uniform vec4 uGlare;            // x, y, radius, intensity
uniform vec4 uGlareB;           // streak, 0, 0, 0
uniform vec3 uGlareColor;
uniform vec4 uDark;             // premultiplied dark field rgb, alpha
uniform vec4 uCaustic;          // scale, speed, inBeam, enabled
uniform vec4 uCausticFloor;     // cx, cy, rx, ry (height units)
uniform vec4 uCausticB;         // floor strength, 0, 0, 0
uniform vec4 uWave;             // mode, frequency, speed, strength
uniform vec4 uWaveB;            // cx, cy, radius, separation (height units)
uniform vec4 uShield;           // text region cx, cy, rx, ry (height units)
uniform vec4 uShieldB;          // x: how much fringes dim in the text region

vec4 beamA(int i) {
    if (i == 0) return uBeamA0;
    if (i == 1) return uBeamA1;
    if (i == 2) return uBeamA2;
    if (i == 3) return uBeamA3;
    if (i == 4) return uBeamA4;
    return uBeamA5;
}

vec4 beamB(int i) {
    if (i == 0) return uBeamB0;
    if (i == 1) return uBeamB1;
    if (i == 2) return uBeamB2;
    if (i == 3) return uBeamB3;
    if (i == 4) return uBeamB4;
    return uBeamB5;
}

vec4 beamC(int i) {
    if (i == 0) return uBeamC0;
    if (i == 1) return uBeamC1;
    if (i == 2) return uBeamC2;
    if (i == 3) return uBeamC3;
    if (i == 4) return uBeamC4;
    return uBeamC5;
}

vec4 beamD(int i) {
    if (i == 0) return uBeamD0;
    if (i == 1) return uBeamD1;
    if (i == 2) return uBeamD2;
    if (i == 3) return uBeamD3;
    if (i == 4) return uBeamD4;
    return uBeamD5;
}

vec4 beamE(int i) {
    if (i == 0) return uBeamE0;
    if (i == 1) return uBeamE1;
    if (i == 2) return uBeamE2;
    if (i == 3) return uBeamE3;
    if (i == 4) return uBeamE4;
    return uBeamE5;
}

vec4 beamF(int i) {
    if (i == 0) return uBeamF0;
    if (i == 1) return uBeamF1;
    if (i == 2) return uBeamF2;
    if (i == 3) return uBeamF3;
    if (i == 4) return uBeamF4;
    return uBeamF5;
}

float hash11(float x) {
    float p = fract(x * 0.1031);
    p *= p + 33.33;
    p *= p + p;
    return fract(p);
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float valueNoise1(float x) {
    float i = floor(x);
    float f = x - i;
    float u = f * f * (3.0 - 2.0 * f);
    return mix(hash11(i), hash11(i + 1.0), u);
}

float valueNoise2(vec2 p) {
    vec2 i = floor(p);
    vec2 f = p - i;
    vec2 u = f * f * (3.0 - 2.0 * f);
    float a = hash12(i);
    float b = hash12(i + vec2(1.0, 0.0));
    float c = hash12(i + vec2(0.0, 1.0));
    float d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p, float octaves) {
    float sum = 0.0;
    float amp = 0.5;
    float norm = 0.0;
    mat2 rot = mat2(0.8, -0.6, 0.6, 0.8);
    for (int i = 0; i < 6; i++) {
        if (float(i) >= octaves) break;
        sum += amp * valueNoise2(p);
        norm += amp;
        p = rot * p * 2.03 + vec2(17.1, 9.2);
        amp *= 0.5;
    }
    return sum / max(norm, 1e-4);
}

float fog(vec2 p, float t) {
    vec2 drift = uFogB.xy * t;
    vec2 q = (p - drift) * uFogA.z;
    float octaves = uFogB.w;
    if (octaves < 3.0) {
        return smoothstep(0.28, 0.82, fbm(q, 2.0));
    }
    vec2 w = vec2(
        fbm(q + vec2(0.0, t * 0.07), 3.0),
        fbm(q + vec2(5.2, 1.3) - vec2(t * 0.05, 0.0), 3.0)
    );
    float n = fbm(q + uFogA.w * (w - 0.5) * 2.0, octaves);
    return smoothstep(0.28, 0.82, n);
}

float band(float x, float duty) {
    float f = fract(x);
    return min(1.0, 1.0 - smoothstep(duty - 0.06, duty + 0.06, f) + smoothstep(0.94, 1.0, f));
}

float goboPattern(vec4 E, float u, float v) {
    float pattern = E.x;
    if (pattern < 1.5) return band(u * E.y * 0.5 + E.w, E.z);
    if (pattern < 2.5) return smoothstep(E.z * 0.5, E.z * 0.5 + 0.08, abs(u));
    if (pattern < 3.5) return band(u * E.y * 0.5 + v * E.y * 0.8 + E.w, E.z) * band(u * E.y * 0.5 - v * E.y * 0.8 - E.w, E.z);
    return smoothstep(E.z - 0.12, E.z + 0.12, valueNoise2(vec2(u * E.y, v * E.y * 0.6 + E.w)));
}

float goboMask(vec4 E, float u, float v) {
    if (E.x < 0.5) return 1.0;
    return 0.12 + 0.88 * goboPattern(E, u, v);
}

vec2 beamMask(vec4 A, vec4 B, vec4 C, float coreAmount, vec4 E, float reach, vec2 p) {
    vec2 d = p - A.xy;
    float along = dot(d, A.zw);
    if (along <= 0.0) return vec2(0.0);
    float signedPerp = d.x * -A.w + d.y * A.z;
    float half_ = abs(B.x + along * B.y) + 1e-4;
    float s = abs(signedPerp) / half_;
    float edge = (1.0 - smoothstep(1.0 - max(B.z, 0.02), 1.0, s));
    if (edge <= 0.0) return vec2(0.0);
    float signedS = s * sign(signedPerp);
    float streak = 1.0 - C.y + C.y * valueNoise1(signedS * C.z + C.w);
    float core = 1.0 - coreAmount + coreAmount * (1.0 - s * s);
    float falloff = exp(-along / max(B.w, 0.001));
    float reachMask = reach > 0.0 ? 1.0 - smoothstep(reach - max(0.04, half_ * 2.5), reach, along) : 1.0;
    float start = smoothstep(0.0, abs(B.x) * 2.0 + 0.01, along);
    return vec2(edge * streak * core * falloff * goboMask(E, signedS, along) * reachMask * start * C.x, signedS);
}

vec3 spectrumColor(float u) {
    float h = clamp(0.5 + 0.5 * u, 0.0, 1.0) * 0.8;
    vec3 k = clamp(abs(fract(vec3(h) + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
    return mix(vec3(1.0), k, 0.85);
}

float causticField(vec2 p, float t) {
    vec2 q = p * uCaustic.x * 6.2831853 - 250.0;
    vec2 i = q;
    float c = 1.0;
    float inten = 0.005;
    for (int n = 0; n < 4; n++) {
        float tt = t * (1.0 - (3.5 / float(n + 1)));
        i = q + vec2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
        c += 1.0 / length(vec2(q.x / (sin(i.x + tt) / inten), q.y / (cos(i.y + tt) / inten)));
    }
    c /= 4.0;
    c = 1.17 - pow(c, 1.4);
    return clamp(pow(abs(c), 8.0), 0.0, 3.0);
}

float wavePattern(vec2 p, float t) {
    vec2 d = p - uWaveB.xy;
    float radius = max(uWaveB.z, 1e-3);
    float r = length(d) / radius;
    float mask = (1.0 - smoothstep(0.55, 1.0, r));
    float mode = uWave.x;
    float f = uWave.y;
    float phase = t * uWave.z;
    float v;
    if (mode < 1.5) {
        v = 0.5 + 0.5 * cos(r * r * f * 6.0 - phase);
    } else if (mode < 2.5) {
        float x = d.x / radius;
        float y = d.y / radius;
        float xc = x * (1.0 + 0.35 * y * y);
        v = pow(cos(xc * f * 3.0 - phase * 0.3), 2.0) * exp(-xc * xc * 2.5);
        mask = (1.0 - smoothstep(0.25, 1.0, length(vec2(x * 0.85, y * 1.5))));
    } else if (mode < 3.5) {
        vec2 s1 = vec2(-uWaveB.w * 0.5, 0.0);
        float d1 = length(d - s1);
        float d2 = length(d + s1);
        v = (0.5 + 0.5 * cos((d1 - d2) * f * 20.0)) * (0.5 + 0.5 * cos((d1 + d2) * f * 6.0 - phase));
    } else {
        float x = r * f * 4.0 + 1e-3;
        float sc = sin(x) / x;
        v = min(sc * sc * 4.0, 1.5);
    }
    vec2 q = (p - uShield.xy) / max(uShield.zw, vec2(1e-3));
    float shield = 1.0 - uShieldB.x * (1.0 - smoothstep(0.35, 1.0, length(q)));
    return v * mask * shield * uWave.w;
}

void main(void) {
    float H = uFrame.y;
    float t = uFrame.z;
    vec2 p = FlutterFragCoord().xy / H;

    float density = fog(p, t);
    float tyndall = uFogA.y + (1.0 - uFogA.y) * density * uFogA.x;

    float caustic = uCaustic.w > 0.5 ? causticField(p, t * uCaustic.y + 23.0) : 0.0;
    float causticLift = mix(1.0, 0.25 + 1.5 * caustic, uCaustic.w > 0.5 ? uCaustic.z : 0.0);

    vec3 light = vec3(0.0);
    int count = int(uFrame.w + 0.5);
    for (int i = 0; i < MAX_BEAMS; i++) {
        if (i >= count) break;
        vec4 D = beamD(i);
        vec2 m = beamMask(beamA(i), beamB(i), beamC(i), D.w, beamE(i), beamF(i).y, p);
        vec3 color = D.rgb;
        float spectrum = beamF(i).x;
        if (spectrum > 0.0) color = mix(color, spectrumColor(m.y) * max(max(color.r, color.g), color.b), spectrum);
        light += color * m.x;
    }
    light *= tyndall * causticLift;

    if (uCaustic.w > 0.5 && uCausticB.x > 0.0) {
        vec2 e = (p - uCausticFloor.xy) / max(uCausticFloor.zw, vec2(1e-3));
        light += uFogColor * caustic * uCausticB.x * (1.0 - smoothstep(0.6, 1.0, length(e)));
    }
    if (uWave.x > 0.5) light += uFogColor * wavePattern(p, t);

    light += uFogColor * density * uFogB.z;

    if (uGlare.w > 0.0) {
        vec2 g = p - uGlare.xy;
        float r = max(uGlare.z, 1e-3);
        float dist = length(g);
        float glare = exp(-dist / r) * 0.55 + exp(-(dist * dist) / (r * r * 0.03));
        float streak = exp(-abs(g.y) / (r * 0.035)) * exp(-abs(g.x) / (r * 7.0)) * uGlareB.x;
        light += uGlareColor * (glare + streak) * uGlare.w;
    }

    // Hue-preserving compression on the max channel; only the very brightest whitens slightly.
    float peak = max(max(light.r, light.g), light.b);
    float mapped = 1.0 - exp(-peak);
    vec3 c = peak > 1e-5 ? light / peak * mapped : vec3(0.0);
    c = mix(c, vec3(mapped), 0.3 * mapped * mapped * mapped);
    c += (hash12(FlutterFragCoord().xy) - 0.5) / 255.0;
    c = clamp(c, 0.0, 1.0);
    float a = max(max(c.r, c.g), c.b);

    vec3 rgb = c + uDark.rgb * (1.0 - a);
    float alpha = a + uDark.a * (1.0 - a);
    finalColor = vec4(rgb, alpha) * uAlpha;
}

