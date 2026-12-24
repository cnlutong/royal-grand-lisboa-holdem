type Shot = { src: string; title: string; description: string; group: number };

const gallery = document.querySelector<HTMLElement>("#intro")!;
const stage = gallery.querySelector<HTMLElement>(".showcase")!;
const shots: Shot[] = JSON.parse(stage.dataset.shots!);
const chapters =
  gallery.querySelectorAll<HTMLButtonElement>(".chapters button");
const devices = gallery.querySelectorAll<HTMLButtonElement>(".device");
const viewer = gallery.querySelector("dialog")!;
const large = viewer.querySelector("img")!;
const description = gallery.querySelector(".description")!;
let current = 0;

function show(index: number) {
  current = (index + shots.length) % shots.length;
  const shot = shots[current];
  chapters.forEach((button, i) =>
    button.setAttribute("aria-pressed", String(i === shot.group)),
  );
  description.textContent = shot.description;
  gallery.querySelectorAll(".shot-title").forEach((label) => {
    label.textContent =
      shot.title + " · " + (current + 1) + " / " + shots.length;
  });
  devices.forEach((button, i) => {
    const position = (i - (current % 3) + 3) % 3;
    const offset = [0, 1, -1][position];
    const item = shots[(current + offset + shots.length) % shots.length];
    const image = button.querySelector("img")!;
    button.dataset.position = String(position);
    image.src = item.src;
    image.alt = item.title;
    button.setAttribute("aria-label", "放大查看" + item.title);
  });
  if (viewer.open) {
    large.src = shot.src;
    large.alt = shot.title + "。" + shot.description;
  }
}

function openShot(index: number) {
  viewer.showModal();
  show(index);
}
chapters.forEach((button) => {
  button.onclick = () => show(Number(button.dataset.start));
});
devices.forEach((button) => {
  button.onclick = () =>
    openShot(current + [0, 1, -1][Number(button.dataset.position)]);
});
gallery.querySelector<HTMLButtonElement>(".expand")!.onclick = () =>
  openShot(current);
gallery.querySelectorAll<HTMLButtonElement>("[data-step]").forEach((button) => {
  button.onclick = () => show(current + Number(button.dataset.step));
});
viewer.querySelector<HTMLButtonElement>(".close")!.onclick = () =>
  viewer.close();
viewer.onclick = (event) => {
  if (event.target === viewer) viewer.close();
};
gallery.addEventListener("keydown", (event) => {
  if (event.key !== "ArrowLeft" && event.key !== "ArrowRight") return;
  event.preventDefault();
  show(current + (event.key === "ArrowLeft" ? -1 : 1));
});

for (const area of [stage, viewer]) {
  let start: Touch | undefined;
  area.addEventListener(
    "touchstart",
    (event) => {
      start = event.touches.length === 1 ? event.touches[0] : undefined;
    },
    { passive: true },
  );
  area.addEventListener("touchend", (event) => {
    if (!start) return;
    const end = event.changedTouches[0];
    const dx = end.clientX - start.clientX;
    const dy = end.clientY - start.clientY;
    start = undefined;
    if (Math.abs(dx) > 40 && Math.abs(dx) > 1.5 * Math.abs(dy)) {
      if (event.cancelable) event.preventDefault();
      show(current + (dx < 0 ? 1 : -1));
    }
  });
}
