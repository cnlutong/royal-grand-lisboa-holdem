// Two depths of rain and defocused traffic on the edges of the harbour.
export function animateRain(
  canvas: HTMLCanvasElement,
  skyline: HTMLElement,
  reduced: MediaQueryList,
) {
  const ctx = canvas.getContext("2d");
  if (!ctx) return;

  let width = 0,
    height = 0,
    frame = 0,
    previous = 0;
  let visible = false;
  const random = Math.random;
  const drops = Array.from({ length: 900 }, () => ({
    x: random(),
    y: random(),
    depth: random(),
    bright: random(),
  }));
  const lights = Array.from({ length: 18 }, (_, i) => ({
    x: random(),
    y: 0.62 + random() * 0.18,
    size: 7 + random() ** 2 * 36,
    speed: (i % 2 ? 1 : -1) * (0.02 + random() * 0.046),
    color: i % 2 ? "#ff5735" : "#ffd18b",
  }));

  // Rain density is relative to the original steady rain. Vary the quiet
  // periods independently of lightning, with a slow tail after each shower.
  let rain = 0.85;
  let from = rain;
  let target = 0.55 + random() * 0.55;
  let elapsed = 0;
  let duration = 6 + random() * 4;
  let quietChanges = 0;
  let weatherTime = 0;

  function advanceRain(dt: number) {
    weatherTime += dt;
    elapsed += dt;
    if (elapsed >= duration) {
      elapsed -= duration;
      from = target;
      if (from > 1.2) {
        target = 0.5 + random() * 0.25;
        duration = 8 + random() * 5;
        quietChanges = 2 + Math.floor(random() * 3);
      } else if (quietChanges > 0) {
        target = 0.55 + random() * 0.58;
        duration = 5 + random() * 4;
        quietChanges--;
      } else {
        target = 1.8 + random() * 0.5;
        duration = 3 + random() * 2;
      }
    }
    const t = elapsed / duration;
    rain = from + (target - from) * t * t * (3 - 2 * t);
  }

  // Count only time spent watching the scene. Each strike has a single soft pulse.
  const strikeInterval = () => 5 + random() * 10;
  let untilStrike = strikeInterval();
  let age = 1;
  let intensity = 1;
  let strikeX = 0;
  let strikeY = 0;
  let bolt = new Path2D();
  let forks = new Path2D();
  let reach = 0;
  const clearFlash = () => skyline.style.removeProperty("--flash");

  const resize = new ResizeObserver(() => {
    width = canvas.clientWidth;
    height = canvas.clientHeight;
    const scale = Math.min(1.5, devicePixelRatio, 1800 / width);
    canvas.width = width * scale;
    canvas.height = height * scale;
    ctx.setTransform(scale, 0, 0, scale, 0, 0);
  });
  resize.observe(canvas);

  const draw = (time: number) => {
    frame = requestAnimationFrame(draw);
    if (!width || !height || time - previous < 32) return;
    const dt = Math.min(0.06, (time - previous) / 1000);
    previous = time;
    ctx.clearRect(0, 0, width, height);
    untilStrike -= dt;
    age += dt;
    if (untilStrike <= 0) {
      untilStrike = strikeInterval();
      age = 0;
      intensity = 0.45 + random() * 0.55;
      // Vary the origin within the open sky. Keep narrow screens below the title.
      const narrow = width <= 760;
      const edge = 0.055 + random() * (narrow ? 0.125 : 0.155);
      const side = random() < 0.5 ? 1 : -1;
      strikeX = width * (side === 1 ? edge : 1 - edge);
      strikeY =
        height * (narrow ? 0.27 + random() * 0.09 : 0.04 + random() * 0.14);
      bolt = new Path2D();
      forks = new Path2D();
      reach = Math.min(height * 0.43, width * 0.42);
      const trace = (x: number, y: number, steps: number, drift: number) => {
        const path = steps === 32 ? bolt : forks;
        path.moveTo(x, y);
        for (let i = 0; i < steps; i++) {
          x += (random() - 0.5 + drift) * reach * 0.07;
          y += ((0.25 + 1.5 * random()) * reach) / 32;
          path.lineTo(x, y);
          if (steps === 32 && (i === 7 || i === 14 || i === 21)) {
            trace(x, y, 10, i === 14 ? -0.42 : 0.42);
          }
        }
      };
      // Aim back towards open sky when starting near an edge.
      const landing = 0.07 + random() * (narrow ? 0.09 : 0.12);
      const drift = (side * (landing - edge) * width) / (32 * reach * 0.07);
      trace(strikeX, strikeY, 32, drift);
    }
    if (age < 1) {
      // The sky builds quickly, then holds an afterglow longer than the bolt.
      const envelope = age < 0.1 ? age * 10 : ((1 - age) / 0.9) ** 3;
      const pulse = intensity * envelope;
      skyline.style.setProperty("--flash", pulse.toFixed(3));
      ctx.save();
      ctx.translate(strikeX, strikeY + height * 0.09);
      ctx.scale(Math.min(width * 0.29, height * 0.65), height * 0.42);
      const cloud = ctx.createRadialGradient(0, 0, 0, 0, 0, 1);
      cloud.addColorStop(0, "#c8e5ff9c");
      cloud.addColorStop(0.5, "#a9c5ff49");
      cloud.addColorStop(1, "#8caaff00");
      ctx.globalAlpha = pulse;
      ctx.fillStyle = cloud;
      ctx.fillRect(-1, -1, 2, 2);
      ctx.restore();

      ctx.save();
      const flash = ctx.createLinearGradient(0, strikeY, 0, strikeY + reach);
      flash.addColorStop(0, "transparent");
      flash.addColorStop(0.15, "#f5fbff");
      flash.addColorStop(0.74, "#e3f6ff");
      flash.addColorStop(1, "transparent");
      ctx.strokeStyle = flash;
      ctx.shadowColor = "#99ceff";
      ctx.shadowBlur = 12;
      ctx.lineJoin = "round";
      ctx.lineWidth = width < 760 ? 1 : 1.4;
      ctx.globalAlpha = intensity * Math.min(1, envelope * 1.3);
      ctx.stroke(forks);
      ctx.lineWidth = width < 760 ? 2 : 2.8;
      ctx.stroke(bolt);
      ctx.shadowBlur = 4;
      ctx.lineWidth = 1;
      ctx.stroke(bolt);
      ctx.restore();
    } else if (age - dt < 1) {
      clearFlash();
    }
    advanceRain(dt);
    const wind = 0.12 + 0.08 * rain + 0.055 * Math.sin(weatherTime / 2.7);
    const density = Math.min(390, (width * height) / 3250);
    const count = density * rain;
    const velocity = 0.8 + 0.2 * rain;
    // Fade drops near the density threshold instead of popping them in.
    const fade = Math.max(4, density * 0.1);
    for (let i = 0; i < count; i++) {
      const d = drops[i];
      const speed = (210 + d.depth * 390) * velocity;
      d.x = (d.x + 1 - (dt * speed * wind) / width) % 1;
      d.y = (d.y + (dt * speed) / height) % 1;
      const x = d.x * width,
        y = d.y * height;
      const length = speed * 0.039;
      ctx.strokeStyle = d.y > 0.48 ? "#ffdb9c" : "#b6d6d3";
      ctx.globalAlpha =
        (0.07 + 0.25 * d.bright) * Math.min(1, (count - i) / fade);
      ctx.lineWidth = 0.45 + d.depth * 0.65;
      ctx.beginPath();
      ctx.moveTo(x, y);
      ctx.lineTo(x - wind * length, y + length);
      ctx.stroke();
    }
    for (const light of lights) {
      light.x = (light.x + dt * light.speed + 1) % 1;
      const x = light.x * width,
        y = light.y * height;
      const r = light.size * Math.min(1, width / 850);
      const glow = ctx.createRadialGradient(x, y, 0, x, y, r);
      glow.addColorStop(0, light.color + "a8");
      glow.addColorStop(0.58, light.color + "80");
      glow.addColorStop(1, light.color + "00");
      ctx.globalAlpha = Math.min(1, Math.min(light.x, 1 - light.x) * 28) * 0.8;
      ctx.fillStyle = glow;
      ctx.fillRect(x - r, y - r, 2 * r, 2 * r);
    }
  };

  function update() {
    cancelAnimationFrame(frame);
    if (reduced.matches || !visible || document.hidden) {
      age = 1;
      clearFlash();
      ctx?.clearRect(0, 0, width, height);
    } else {
      frame = requestAnimationFrame(draw);
    }
  }
  reduced.addEventListener("change", update);
  document.addEventListener("visibilitychange", update);
  new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    update();
  }).observe(canvas);
}
