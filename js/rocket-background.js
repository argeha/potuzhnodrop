function createRocketBackground({ terrainWidth = 900, starCount = 250 } = {}) {
  const TURN = Math.PI * 2;
  // Every motion repeats exactly once per loop, so the scene can play forever without a jump.
  const LOOP_SECONDS = 60;
  const cycles = count => count * TURN / LOOP_SECONDS;
  const terrain = document.createElement('canvas');
  const terrainContext = terrain.getContext('2d');
  const wrap = (value, period) => ((value % period) + period) % period;
  const hash = seed => { const value = Math.sin(seed * 127.1 + 311.7) * 43758.5453; return value - Math.floor(value); };
  // Curve fitted to the illuminated rim in the reference photo.
  const horizonAt = x => 1.370072 + x * (-2.285790 + x * (2.554718 + x * (-1.708970 + x * .536889)));
  const horizonSlope = x => (horizonAt(x + .001) - horizonAt(x - .001)) / .002;
  // The same rim as a circle, in fractions of the photo width (centre y and depth in fractions of its
  // height). orbit-planet.jpg is the photo's own terrain unwrapped around this circle: one seamless
  // turn covers 20.5° of the rim starting at -117°, and 340px of depth below it.
  const PLANET = { x: 1.138670, y: 2.581614, radius: 1.415331, depth: 340 / 1024,
    angleStart: -117 * Math.PI / 180, angleSpan: 20.5 * Math.PI / 180 };
  let layout, planet;

  const STAR_TINTS = ['214,234,255', '214,234,255', '214,234,255', '255,238,214', '176,255,238'];
  const stars = Array.from({ length: starCount }, (_, index) => {
    const layer = index % 3;
    const glint = index % 23 === 0;
    return {
      x: hash(index * 3.17 + 1),
      y: Math.pow(hash(index * 7.71 + 2), 1.25) * .9,
      layer,
      glint,
      size: glint ? 1.5 + hash(index * 2.3) * .7 : [.45, .7, 1][layer] + hash(index * 5.9) * .45,
      base: glint ? .95 : .35 + hash(index * 4.1) * .55,
      speed: cycles(5 + Math.floor(hash(index * 9.3) * 24)),
      phase: hash(index * 6.1) * TURN,
      tint: STAR_TINTS[Math.floor(hash(index * 8.7) * STAR_TINTS.length)],
    };
  });
  const motes = Array.from({ length: 34 }, (_, index) => ({
    x: hash(index * 11.3 + 4), y: hash(index * 13.7 + 5),
    size: .6 + hash(index * 3.3) * 1.2, laps: 1 + (index % 2),
    phase: hash(index * 1.9) * TURN, bob: cycles(2 + Math.floor(hash(index * 4.7) * 4)),
  }));

  function createPlanet() {
    const canvas = document.createElement('canvas');
    let gl;
    try { gl = canvas.getContext('webgl2', { premultipliedAlpha: true, preserveDrawingBuffer: true, antialias: false }); } catch {}
    if (!gl) return null;
    const compile = (type, source) => {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      return gl.getShaderParameter(shader, gl.COMPILE_STATUS) ? shader : null;
    };
    const vertex = compile(gl.VERTEX_SHADER, `#version 300 es
      in vec2 point;
      void main() { gl_Position = vec4(point, 0.0, 1.0); }`);
    // Each pixel of the planet looks up the seamless surface strip by its angle around the
    // planet centre and its depth below the rim, so the terrain turns along the real curve.
    const fragment = compile(gl.FRAGMENT_SHADER, `#version 300 es
      precision highp float;
      uniform sampler2D surface;
      uniform vec2 resolution;
      uniform vec2 centre;
      uniform float radius;
      uniform float depth;
      uniform float angleStart;
      uniform float angleSpan;
      uniform float offset;
      out vec4 colour;
      void main() {
        vec2 point = vec2(gl_FragCoord.x, resolution.y - gl_FragCoord.y) - centre;
        float distance = length(point);
        float below = radius - distance;
        if (below < -1.0) { colour = vec4(0.0); return; }
        vec2 uv = vec2((atan(point.y, point.x) - angleStart) / angleSpan + offset, below / depth);
        vec3 rgb = texture(surface, uv).rgb;
        float alpha = clamp(below + 0.5, 0.0, 1.0);
        colour = vec4(rgb * alpha, alpha);
      }`);
    if (!vertex || !fragment) return null;
    const program = gl.createProgram();
    gl.attachShader(program, vertex);
    gl.attachShader(program, fragment);
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return null;
    gl.useProgram(program);
    gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
    const point = gl.getAttribLocation(program, 'point');
    gl.enableVertexAttribArray(point);
    gl.vertexAttribPointer(point, 2, gl.FLOAT, false, 0, 0);
    const uniforms = Object.fromEntries(['surface', 'resolution', 'centre', 'radius', 'depth', 'angleStart', 'angleSpan', 'offset']
      .map(name => [name, gl.getUniformLocation(program, name)]));
    const texture = gl.createTexture();
    let uploaded = null;

    return (surface, scale) => {
      if (gl.isContextLost()) return null;
      const { width, height, photoX, photoY, photoWidth, photoHeight } = layout;
      const pixelWidth = Math.max(1, Math.round(width * scale));
      const pixelHeight = Math.max(1, Math.round(height * scale));
      if (canvas.width !== pixelWidth || canvas.height !== pixelHeight) {
        canvas.width = pixelWidth;
        canvas.height = pixelHeight;
      }
      if (uploaded !== surface) {
        gl.bindTexture(gl.TEXTURE_2D, texture);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, surface);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.REPEAT);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.MIRRORED_REPEAT);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR);
        gl.generateMipmap(gl.TEXTURE_2D);
        uploaded = surface;
      }
      gl.viewport(0, 0, pixelWidth, pixelHeight);
      gl.uniform1i(uniforms.surface, 0);
      gl.uniform2f(uniforms.resolution, pixelWidth, pixelHeight);
      gl.uniform2f(uniforms.centre, (photoX + PLANET.x * photoWidth) * scale, (photoY + PLANET.y * photoHeight) * scale);
      gl.uniform1f(uniforms.radius, PLANET.radius * photoWidth * scale);
      gl.uniform1f(uniforms.depth, PLANET.depth * photoHeight * scale);
      gl.uniform1f(uniforms.angleStart, PLANET.angleStart);
      gl.uniform1f(uniforms.angleSpan, PLANET.angleSpan);
      return { canvas, gl, uniforms };
    };
  }

  function prepareLayout(reference, surface, width, height, light) {
    const zoom = Math.max(width / reference.naturalWidth, height / reference.naturalHeight) * 1.10;
    const photoWidth = reference.naturalWidth * zoom;
    const photoHeight = reference.naturalHeight * zoom;
    const photoX = (width - photoWidth) * .76;
    const photoY = -height * .025;
    const rimY = x => photoY + horizonAt((x - photoX) / photoWidth) * photoHeight;
    const sky = new Path2D();
    sky.moveTo(-width * .1, -height * .1);
    sky.lineTo(width * 1.1, -height * .1);
    for (let x = width * 1.1; x >= -width * .1; x -= 8) sky.lineTo(x, Math.min(height * 1.2, rimY(x)));
    sky.closePath();
    const strips = [];
    const result = { reference, surface, width, height, light, photoX, photoY, photoWidth, photoHeight,
      sky, strips, lastOffset: -1 };
    if (!surface || !terrainContext) return result;

    const scale = Math.min(1, (light ? 520 : terrainWidth) / width);
    terrain.width = Math.ceil(width * scale);
    terrain.height = Math.ceil(height * scale);
    const photoUAt = x => (x * width / terrain.width - photoX) / photoWidth;
    const atlasXAt = u => (((u - .22) / (.99 - .22) * 1224 - 100) / 4096) * surface.naturalWidth;
    const stripWidth = light ? 4 : 3;
    for (let x = 0; x < terrain.width; x += stripWidth) {
      const right = Math.min(x + stripWidth, terrain.width);
      const limb = horizonAt(photoUAt((x + right) / 2));
      const y = (photoY + limb * photoHeight) * terrain.height / height;
      const depth = (1 - limb) * photoHeight * terrain.height / height;
      if (depth <= 0 || y >= terrain.height) continue;
      const sourceX = atlasXAt(photoUAt(x));
      strips.push({ x, y, width: right - x, depth, sourceX, sourceWidth: atlasXAt(photoUAt(right)) - sourceX });
    }
    return result;
  }

  // Older path for browsers without WebGL 2: vertical strips of the same surface.
  function drawTerrainStrips(context, progress) {
    const { width, height, surface, strips } = layout;
    const atlasWidth = surface.naturalWidth;
    const atlasHeight = surface.naturalHeight;
    const offset = Math.floor(progress * atlasWidth * 4) / 4;
    if (offset !== layout.lastOffset) {
      terrainContext.clearRect(0, 0, terrain.width, terrain.height);
      for (const { x, y, width, depth, sourceX, sourceWidth } of strips) {
        const start = wrap(sourceX + offset, atlasWidth);
        const firstWidth = Math.min(sourceWidth, atlasWidth - start);
        const visibleWidth = width * firstWidth / sourceWidth;
        terrainContext.drawImage(surface, start, 0, firstWidth, atlasHeight, x, y, visibleWidth, depth);
        if (visibleWidth < width) {
          terrainContext.drawImage(surface, 0, 0, sourceWidth - firstWidth, atlasHeight,
            x + visibleWidth, y, width - visibleWidth, depth);
        }
      }
      layout.lastOffset = offset;
    }
    context.drawImage(terrain, 0, 0, width, height);
  }

  function drawTerrain(context, progress, light, texture, ratio) {
    const { width, height } = layout;
    if (planet === undefined) planet = createPlanet();
    if (planet && texture?.naturalWidth) {
      // A fixed resolution (with room for the camera zoom) avoids resampling shimmer frame to frame.
      const scale = light ? Math.min(1, 520 / width) : Math.min(2.2, Math.max(1, ratio) * 1.06);
      const state = planet(texture, scale);
      if (state) {
        const { canvas, gl, uniforms } = state;
        gl.uniform1f(uniforms.offset, progress);
        gl.clearColor(0, 0, 0, 0);
        gl.clear(gl.COLOR_BUFFER_BIT);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        context.drawImage(canvas, 0, 0, width, height);
        return;
      }
      planet = null;
    }
    if (layout.strips.length) drawTerrainStrips(context, progress);
  }

  function glow(context, x, y, radius, color, alpha) {
    if (alpha <= .002 || radius <= 0) return;
    const gradient = context.createRadialGradient(x, y, 0, x, y, radius);
    gradient.addColorStop(0, `rgba(${color},${alpha})`);
    gradient.addColorStop(.35, `rgba(${color},${alpha * .38})`);
    gradient.addColorStop(1, `rgba(${color},0)`);
    context.fillStyle = gradient;
    context.fillRect(x - radius, y - radius, radius * 2, radius * 2);
  }

  function drawNebula(context, time, width, height) {
    context.globalCompositeOperation = 'screen';
    const clouds = [
      [.24 + .07 * Math.sin(time * cycles(1)), .24 + .05 * Math.cos(time * cycles(2)), .5, '40,205,190', .085],
      [.72 + .06 * Math.cos(time * cycles(1) + 1), .14 + .04 * Math.sin(time * cycles(2) + 2), .42, '86,92,230', .075],
      [.5 + .09 * Math.sin(time * cycles(1) + 3), .36 + .04 * Math.sin(time * cycles(1) + 4), .36, '170,70,185', .045],
    ];
    for (const [x, y, radius, color, alpha] of clouds) {
      glow(context, x * width, y * height, radius * width, color, alpha * (.8 + .2 * Math.sin(time * cycles(2) + x * 9)));
    }
    context.globalCompositeOperation = 'source-over';
  }

  function drawStars(context, time, width, height, light, still) {
    const span = width + 40;
    const sway = [6, 13, 22];
    const swayX = Math.sin(time * cycles(1));
    const swayY = Math.sin(time * cycles(2));
    for (let index = 0; index < stars.length; index += light ? 3 : 1) {
      const star = stars[index];
      const x = wrap(star.x * span + swayX * sway[star.layer], span) - 20;
      const y = star.y * height + (swayY * .25 + Math.sin(time * cycles(1) + star.phase) * .15) * sway[star.layer];
      const twinkle = still ? .7 : .5 + .5 * Math.sin(time * star.speed + star.phase);
      const alpha = star.base * (.3 + .7 * twinkle * twinkle);
      const size = star.size * (.85 + .3 * twinkle);
      context.fillStyle = `rgba(${star.tint},${alpha})`;
      if (size < 1) {
        context.fillRect(x - size / 2, y - size / 2, size, size);
        continue;
      }
      context.beginPath();
      context.arc(x, y, size / 2, 0, TURN);
      context.fill();
      if (!star.glint || light) continue;
      glow(context, x, y, size * 5, star.tint, alpha * .32);
      const ray = size * (2.5 + 4.5 * twinkle * twinkle);
      context.strokeStyle = `rgba(${star.tint},${alpha * .45})`;
      context.lineWidth = .7;
      context.beginPath();
      context.moveTo(x - ray, y); context.lineTo(x + ray, y);
      context.moveTo(x, y - ray); context.lineTo(x, y + ray);
      context.stroke();
    }
  }

  function streak(context, headX, headY, angle, length, thickness, color, alpha) {
    const tailX = headX - Math.cos(angle) * length;
    const tailY = headY - Math.sin(angle) * length;
    const normalX = -Math.sin(angle) * thickness;
    const normalY = Math.cos(angle) * thickness;
    const gradient = context.createLinearGradient(tailX, tailY, headX, headY);
    gradient.addColorStop(0, `rgba(${color},0)`);
    gradient.addColorStop(.7, `rgba(${color},${alpha * .45})`);
    gradient.addColorStop(1, `rgba(${color},${alpha})`);
    context.fillStyle = gradient;
    context.beginPath();
    context.moveTo(tailX, tailY);
    context.lineTo(headX + normalX, headY + normalY);
    context.arc(headX, headY, thickness, angle + Math.PI / 2, angle - Math.PI / 2, true);
    context.closePath();
    context.fill();
  }

  function drawMeteors(context, time, width, height, light) {
    const slots = light ? 25 : 57;
    const slotLength = LOOP_SECONDS / slots;
    const scale = Math.max(.6, Math.min(1.5, width / 900));
    const current = Math.floor(time / slotLength);
    context.globalCompositeOperation = 'lighter';
    for (let slot = current - 3; slot <= current; slot++) {
      const seed = wrap(slot, slots) + 1;
      if (hash(seed * 1.7) > .7) continue;
      const start = slot * slotLength + hash(seed * 2.3) * slotLength;
      const duration = .65 + hash(seed * 3.9) * .95;
      const progress = (time - start) / duration;
      if (progress < 0 || progress > 1) continue;
      const toRight = hash(seed * 5.1) < .78;
      const fall = .3 + hash(seed * 6.7) * .5;
      const angle = toRight ? fall : Math.PI - fall;
      const startX = width * (toRight ? -.05 + hash(seed * 7.3) * .7 : .35 + hash(seed * 7.3) * .7);
      const startY = height * (-.03 + hash(seed * 8.9) * .34);
      const travel = Math.hypot(width, height) * (.28 + hash(seed * 9.7) * .32);
      const eased = progress * (.7 + .3 * progress);
      const headX = startX + Math.cos(angle) * travel * eased;
      const headY = startY + Math.sin(angle) * travel * eased;
      const big = hash(seed * 4.4) > .82;
      const alpha = Math.pow(Math.sin(Math.PI * progress), .8) * (.55 + .45 * hash(seed * 3.1));
      const length = (big ? 260 : 90 + hash(seed * 2.7) * 120) * scale * Math.min(1, progress * 3.2);
      const color = hash(seed * 6.2) > .75 ? '255,214,160' : '200,240,255';
      streak(context, headX, headY, angle, length, (big ? 1.8 : 1.1) * scale, color, alpha);
      glow(context, headX, headY, (big ? 14 : 7) * scale, color, alpha * .9);
    }
    context.globalCompositeOperation = 'source-over';
  }

  function drawComet(context, time, width, height) {
    const PERIOD = LOOP_SECONDS / 2, DURATION = 11;
    const cycle = wrap(Math.floor((time + 5) / PERIOD), 2) + 1;
    const progress = (wrap(time + 5, PERIOD)) / DURATION;
    if (progress >= 1) return;
    const scale = Math.max(.65, Math.min(1.5, width / 900));
    const fromRight = cycle === 1;
    const startX = width * (fromRight ? 1.08 : -.08);
    const endX = width * (fromRight ? .12 + hash(cycle) * .2 : .66 + hash(cycle) * .2);
    const startY = height * (.04 + hash(cycle * 1.9) * .12);
    const endY = height * (.22 + hash(cycle * 2.9) * .16);
    const x = startX + (endX - startX) * progress;
    const y = startY + (endY - startY) * progress + Math.sin(progress * Math.PI) * height * .03;
    const angle = Math.atan2(endY - startY, endX - startX);
    const alpha = Math.pow(Math.sin(Math.PI * progress), .6);
    context.globalCompositeOperation = 'lighter';
    streak(context, x, y, angle - .05, width * .34 * scale, 5 * scale, '120,220,255', alpha * .22);
    streak(context, x, y, angle + .06, width * .22 * scale, 4 * scale, '255,236,200', alpha * .18);
    streak(context, x, y, angle, width * .26 * scale, 1.6 * scale, '225,248,255', alpha * .75);
    glow(context, x, y, 26 * scale, '150,230,255', alpha * .55);
    glow(context, x, y, 6 * scale, '255,255,255', alpha);
    context.globalCompositeOperation = 'source-over';
  }

  function drawRimLights(context, time, atmosphere) {
    const { photoX, photoY, photoWidth, photoHeight, width } = layout;
    context.globalCompositeOperation = 'lighter';
    if (atmosphere?.naturalWidth) {
      context.globalAlpha = .1 + .16 * (.5 + .5 * Math.sin(time * cycles(8)));
      context.drawImage(atmosphere, photoX, photoY, photoWidth, photoHeight);
      context.globalAlpha = 1;
    }
    const sweeps = [
      [.3 + .64 * (.5 + .5 * Math.sin(time * cycles(2))), .24, '150,255,236', .5],
      [.3 + .64 * (.5 + .5 * Math.sin(time * cycles(1) + 2.4)), .15, '235,255,250', .35],
    ];
    for (const [u, size, color, alpha] of sweeps) {
      const x = photoX + u * photoWidth;
      const y = photoY + horizonAt(u) * photoHeight;
      const angle = Math.atan(horizonSlope(u) * photoHeight / photoWidth);
      context.save();
      context.translate(x, y);
      context.rotate(angle);
      context.scale(1, .1);
      glow(context, 0, 0, width * size, color, alpha);
      context.restore();
    }
    context.globalCompositeOperation = 'source-over';
  }

  function drawSunrise(context, time, width, height) {
    context.globalCompositeOperation = 'lighter';
    const pulse = .5 + .5 * Math.sin(time * cycles(4));
    glow(context, width * .2, height * 1.04, width * (.36 + .04 * pulse), '255,140,55', .13 + .08 * pulse);
    context.globalCompositeOperation = 'source-over';
  }

  function drawMotes(context, time, width, height) {
    context.globalCompositeOperation = 'lighter';
    const loop = time / LOOP_SECONDS;
    for (const mote of motes) {
      const x = wrap(mote.x * (width + 20) - loop * mote.laps * (width + 20), width + 20) - 10;
      const y = wrap(mote.y * (height + 20) + Math.sin(time * mote.bob + mote.phase) * 14, height + 20) - 10;
      const alpha = .05 + .14 * (.5 + .5 * Math.sin(time * mote.bob * 3 + mote.phase));
      context.fillStyle = `rgba(190,255,240,${alpha})`;
      context.beginPath();
      context.arc(x, y, mote.size, 0, TURN);
      context.fill();
    }
    context.globalCompositeOperation = 'source-over';
  }

  return (context, art, time, width, height, { light = false, still = false } = {}) => {
    const { reference, surface, atmosphere, planet: planetTexture } = art ?? {};
    if (!reference?.naturalWidth) return;
    const ready = !still && surface?.naturalWidth && atmosphere?.naturalWidth ? surface : null;
    if (!layout || layout.reference !== reference || layout.surface !== ready || layout.width !== width
        || layout.height !== height || layout.light !== light) {
      layout = prepareLayout(reference, ready, width, height, light);
    }
    const { photoX, photoY, photoWidth, photoHeight, sky } = layout;
    if (still) {
      context.drawImage(reference, photoX, photoY, photoWidth, photoHeight);
      return;
    }
    const ratio = Math.abs(context.getTransform?.().a || 1);
    // A slow camera sway keeps the whole scene alive without exposing the photo edges.
    const camera = still ? { x: 0, y: 0, zoom: 1.03 } : {
      x: Math.sin(time * cycles(1)) * width * .008 + Math.sin(time * cycles(3)) * width * .003,
      y: Math.cos(time * cycles(1)) * height * .007,
      zoom: 1.036 + .012 * Math.sin(time * cycles(1) + 1),
    };
    context.save();
    context.translate(width / 2 + camera.x, height / 2 + camera.y);
    context.scale(camera.zoom, camera.zoom);
    context.translate(-width / 2, -height / 2);

    context.drawImage(reference, photoX, photoY, photoWidth, photoHeight);
    if (atmosphere?.naturalWidth && (ready || planetTexture?.naturalWidth)) {
      drawTerrain(context, wrap(time, LOOP_SECONDS) / LOOP_SECONDS, light, planetTexture, ratio);
      context.drawImage(atmosphere, photoX, photoY, photoWidth, photoHeight);
    }

    context.save();
    context.clip(sky);
    if (!light) drawNebula(context, time, width, height);
    drawStars(context, time, width, height, light, still);
    if (!still) {
      drawComet(context, time, width, height);
      drawMeteors(context, time, width, height, light);
    }
    context.restore();

    if (!still) {
      drawRimLights(context, time, atmosphere);
      drawSunrise(context, time, width, height);
      if (!light) drawMotes(context, time, width, height);
    }
    context.restore();
  };
}
