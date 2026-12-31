var e=[{name:`recording`,seconds:6},{name:`transcribing`,seconds:1.6},{name:`done`,seconds:4}],t=e.reduce((e,t)=>e+t.seconds,0),n=e=>document.querySelector(e),r=n(`[data-hero]`),i=n(`[data-ribbon]`),a=n(`[data-pill]`),o=n(`[data-timer]`),s=n(`[data-motion]`),c=[...a.querySelectorAll(`[data-bar]`)],l=function(e){let t=e.getContext(`webgl`,{alpha:!0,premultipliedAlpha:!0,antialias:!1,powerPreference:`low-power`});if(!t)return null;let n=t.createProgram();for(let[e,r]of[[t.VERTEX_SHADER,`attribute vec2 p; varying vec2 uv;
void main() { uv = p * .5 + .5; gl_Position = vec4(p, 0., 1.); }`],[t.FRAGMENT_SHADER,`precision highp float;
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
}`]]){let i=t.createShader(e);if(!i)return null;t.shaderSource(i,r),t.compileShader(i),t.attachShader(n,i)}if(t.linkProgram(n),!t.getProgramParameter(n,t.LINK_STATUS))return null;t.useProgram(n),t.bindBuffer(t.ARRAY_BUFFER,t.createBuffer()),t.bufferData(t.ARRAY_BUFFER,new Float32Array([-1,-1,3,-1,-1,3]),t.STATIC_DRAW);let r=t.getAttribLocation(n,`p`);t.enableVertexAttribArray(r),t.vertexAttribPointer(r,2,t.FLOAT,!1,0,0);let i=t.getUniformLocation(n,`time`),a=t.getUniformLocation(n,`energy`);return{draw(n,r){let o=Math.min(1280,Math.round(e.clientWidth*.75)),s=Math.round(o*9/16);(e.width!==o||e.height!==s)&&(e.width=o,e.height=s,t.viewport(0,0,o,s)),t.uniform1f(i,n),t.uniform1f(a,r),t.drawArrays(t.TRIANGLES,0,3)}}}(i);l&&(r.dataset.live=``);var u=matchMedia(`(prefers-reduced-motion: reduce)`),d=!u.matches,f=!0,p=0,m=0,h=2.4,g=.6;function _(n){let r=h%t,i=e[0];for(i of e){if(r<i.seconds)break;r-=i.seconds}a.dataset.stage!==i.name&&(a.dataset.stage=i.name);let s=i.name===`recording`;s&&(o.textContent=`0:0${Math.floor(r)}`,c.forEach((e,t)=>{let n=.5+.3*Math.sin(h*7.1+t*1.3)+.2*Math.sin(h*11.3+t*2.7);e.style.transform=`scaleY(${(.18+.82*n*n).toFixed(3)})`})),g+=(+!!s-g)*(1-Math.exp(-n*.9)),l?.draw(h+20,g)}function v(e){let t=Math.min(.05,(e-m)/1e3);m=e,h+=t,_(t),p=requestAnimationFrame(v)}function y(){cancelAnimationFrame(p),s.setAttribute(`aria-label`,d?`Pause animation`:`Play animation`),s.dataset.playing=String(d),d&&f&&!document.hidden&&(m=performance.now(),p=requestAnimationFrame(v))}s.addEventListener(`click`,()=>{d=!d,y()}),u.addEventListener(`change`,()=>{d=!u.matches,y()}),document.addEventListener(`visibilitychange`,y),addEventListener(`resize`,()=>_(0)),new IntersectionObserver(([e])=>{f=e.isIntersecting,y()}).observe(r),_(0),y();