/**
 * The rainbow ribbon behind the hillside, drawn in a fragment shader.
 *
 * It is made of three sheets of light that follow slow sine paths. `energy`
 * (0..1) widens and brightens them while the dictation pill is recording.
 */
const VERTEX = `attribute vec2 p; varying vec2 uv;
void main() { uv = p * .5 + .5; gl_Position = vec4(p, 0., 1.); }`;

const FRAGMENT = `precision highp float;
varying vec2 uv;
uniform float time, energy;

float hash(float n) { return fract(sin(n) * 43758.5453); }
float noise(vec2 x) {
  vec2 i = floor(x), f = fract(x);
  f = f * f * (3. - 2. * f);
  float n = i.x + i.y * 57.;
  return mix(mix(hash(n), hash(n + 1.), f.x), mix(hash(n + 57.), hash(n + 58.), f.x), f.y);
}

// Gold, coral, pink, violet, sky, then back to gold.
vec3 rainbow(float t) {
  t = fract(t) * 5.;
  vec3 gold = vec3(1., .72, .20), coral = vec3(1., .40, .26), pink = vec3(1., .30, .62),
       violet = vec3(.56, .32, 1.), sky = vec3(.20, .66, 1.);
  vec3 c = mix(gold, coral, smoothstep(0., 1., t));
  c = mix(c, pink, smoothstep(1., 2., t));
  c = mix(c, violet, smoothstep(2., 3., t));
  c = mix(c, sky, smoothstep(3., 4., t));
  return mix(c, gold, smoothstep(4., 5., t));
}

// Height of the ribbon's centre: level at the sun, a crest, then a sweep up to the right.
float path(float x, float s) {
  float rise = .41 + .045 * x + .40 * smoothstep(.5, 1.12, x);
  float crest = .105 * exp(-pow((x - .47) / .17, 2.));
  float sway = .030 * sin(x * 5.2 - time * .42 + s * 1.7)
             + .016 * sin(x * 9.1 - time * .63 + s * 2.9)
             + .010 * sin(x * 3.1 + time * .27 + s);
  return rise + crest + sway * (.35 + x) * (1. + .55 * energy);
}

void main() {
  vec3 light = vec3(0.);
  float cover = 0.;
  for (int i = 0; i < 3; i++) {
    float s = float(i);
    float x = uv.x;
    float width = (.018 + .135 * smoothstep(.02, .95, x)) * (1. - .2 * s)
                * (1. + .16 * sin(x * 4.3 - time * .31 + s * 2.1) + .22 * energy);
    float centre = path(x, s) + (s - 1.) * .045 * (.25 + x) * sin(x * 3.6 - time * .24 + s * 2.4);
    float v = (uv.y - centre) / width;
    float body = exp(-v * v * 1.5);
    // Strands run along the ribbon and drift towards the viewer.
    float flow = x * 2.6 - time * .11;
    float bend = v + .45 * noise(vec2(flow, s * 7.));
    float strands = .55 * noise(vec2(flow * .8, bend * 4.2 + s * 13.))
                  + .45 * noise(vec2(flow * .5 + 9., bend * 13. + s * 5.));
    strands = smoothstep(.22, .86, strands);
    float thread = pow(strands, 5.) * body;
    vec3 tint = rainbow(v * .34 + x * .5 - time * .018 + s * .16 + .14);
    float a = body * (.42 + .62 * strands) * (.72 - .1 * s);
    light += tint * a + vec3(1., .95, .88) * thread * .34;
    cover += a;
  }
  // Emerges from the sun's haze on the left.
  float fade = smoothstep(.03, .34, uv.x) * (.86 + .2 * energy);
  vec3 colour = 1. - exp(-light * 1.25);
  float alpha = (1. - exp(-cover * 1.9)) * .94 * fade;
  gl_FragColor = vec4(colour * fade, alpha);
}`;

export interface Ribbon {
  draw(seconds: number, energy: number): void;
}

/** Returns null when WebGL is unavailable; the still image stays visible then. */
export function createRibbon(canvas: HTMLCanvasElement): Ribbon | null {
  const gl = canvas.getContext("webgl", {
    alpha: true,
    premultipliedAlpha: true,
    antialias: false,
    powerPreference: "low-power",
  });
  if (!gl) return null;

  const program = gl.createProgram();
  for (const [type, source] of [
    [gl.VERTEX_SHADER, VERTEX],
    [gl.FRAGMENT_SHADER, FRAGMENT],
  ] as const) {
    const shader = gl.createShader(type);
    if (!shader) return null;
    gl.shaderSource(shader, source);
    gl.compileShader(shader);
    gl.attachShader(program, shader);
  }
  gl.linkProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return null;
  gl.useProgram(program);

  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  const position = gl.getAttribLocation(program, "p");
  gl.enableVertexAttribArray(position);
  gl.vertexAttribPointer(position, 2, gl.FLOAT, false, 0, 0);
  const time = gl.getUniformLocation(program, "time");
  const energyAt = gl.getUniformLocation(program, "energy");

  return {
    draw(seconds, energy) {
      // The ribbon is soft, so it never needs full resolution.
      const width = Math.min(1280, Math.round(canvas.clientWidth * 0.75));
      const height = Math.round((width * 9) / 16);
      if (canvas.width !== width || canvas.height !== height) {
        canvas.width = width;
        canvas.height = height;
        gl.viewport(0, 0, width, height);
      }
      gl.uniform1f(time, seconds);
      gl.uniform1f(energyAt, energy);
      gl.drawArrays(gl.TRIANGLES, 0, 3);
    },
  };
}
