// Renders a scene from compose.py to a PNG contact sheet with three.js in headless Chromium.
//   node tools/preview/render.mjs scene.json out.png
// Needs Playwright (preinstalled on cloud agents) and three (cd tools/preview && npm install three@0.160.0).
import { readFileSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";

const require = createRequire(import.meta.url);
const here = path.dirname(fileURLToPath(import.meta.url));
const { chromium } = require("playwright");
const threePath = path.join(path.dirname(require.resolve("three", { paths: [here, process.cwd()] })), "three.min.js");

const [sceneFile, outFile] = process.argv.slice(2);
const scene = JSON.parse(readFileSync(sceneFile, "utf8"));
const columns = scene.columns;
const [cw, ch] = scene.cell;
const rows = Math.ceil(scene.cells.length / columns);

const page = `<!doctype html><html><body style="margin:0;background:#1d2330">
<div id="wrap" style="position:relative;width:${columns * cw}px;height:${rows * ch}px">
<canvas id="c" width="${columns * cw}" height="${rows * ch}"></canvas></div>
<script>${readFileSync(threePath, "utf8")}</script>
<script>
const scene = ${JSON.stringify(scene)};
const canvas = document.getElementById("c");
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, preserveDrawingBuffer: true });
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
renderer.outputColorSpace = THREE.SRGBColorSpace;
renderer.setScissorTest(true);
const look = {
  SmoothPlastic: [0.55, 0], Plastic: [0.6, 0], Fabric: [0.95, 0], Snow: [0.9, 0], Sand: [0.85, 0],
  Wood: [0.8, 0], Slate: [0.85, 0], Metal: [0.35, 0.8], Foil: [0.25, 0.9], Ice: [0.08, 0], Glass: [0.05, 0],
  Neon: [0.4, 0],
};
function material(p) {
  const [rough, metal] = look[p.material] || [0.6, 0];
  const color = new THREE.Color().setRGB(p.color[0], p.color[1], p.color[2], THREE.SRGBColorSpace);
  const m = new THREE.MeshStandardMaterial({ color, roughness: rough, metalness: metal });
  if (p.material === "Neon") { m.emissive = color; m.emissiveIntensity = 1.4; }
  let alpha = 1 - p.transparency;
  if (p.material === "Ice" || p.material === "Glass") alpha = Math.min(alpha, 0.75);
  if (alpha < 1) { m.transparent = true; m.opacity = alpha; }
  return m;
}
function geometry(p) {
  const [x, y, z] = p.size;
  if (p.mesh === "Head") {
    const r = Math.min(x, z) * 0.62, h = y * 1.25;
    return new THREE.CapsuleGeometry(r, Math.max(h - r, 0.01), 6, 20);
  }
  if (p.shape === "Ball") return new THREE.SphereGeometry(Math.min(x, y, z) / 2, 24, 16);
  if (p.shape === "Cylinder") {
    const g = new THREE.CylinderGeometry(Math.min(y, z) / 2, Math.min(y, z) / 2, x, 24);
    g.rotateZ(-Math.PI / 2);
    return g;
  }
  return new THREE.BoxGeometry(x, y, z);
}
function buildScene(cell) {
  const s = new THREE.Scene();
  s.background = new THREE.Color(0x2a3346);
  s.add(new THREE.HemisphereLight(0xdfe8ff, 0x404a5c, 1.4));
  const sun = new THREE.DirectionalLight(0xfff1dc, 2.2);
  const t = new THREE.Vector3(...cell.camera.target);
  sun.position.set(t.x - 20, t.y + 40, t.z - 30);
  sun.target.position.copy(t);
  sun.castShadow = true;
  sun.shadow.mapSize.set(2048, 2048);
  const span = 30;
  Object.assign(sun.shadow.camera, { left: -span, right: span, top: span, bottom: -span, near: 1, far: 200 });
  s.add(sun, sun.target);
  const ground = new THREE.Mesh(new THREE.CircleGeometry(60, 48), new THREE.MeshStandardMaterial({ color: 0xdde6f0, roughness: 0.95 }));
  ground.rotation.x = -Math.PI / 2;
  ground.receiveShadow = true;
  s.add(ground);
  for (const p of cell.prims) {
    const mesh = new THREE.Mesh(geometry(p), material(p));
    mesh.matrixAutoUpdate = false;
    mesh.matrix.fromArray(p.matrix);
    mesh.castShadow = p.transparency < 0.5;
    mesh.receiveShadow = true;
    s.add(mesh);
  }
  return s;
}
const H = ${rows * ch};
scene.cells.forEach((cell, i) => {
  const col = i % ${columns}, row = Math.floor(i / ${columns});
  const x = col * ${cw}, y = H - (row + 1) * ${ch};
  renderer.setViewport(x, y, ${cw}, ${ch});
  renderer.setScissor(x, y, ${cw}, ${ch});
  const cam = new THREE.PerspectiveCamera(cell.camera.fov, ${cw} / ${ch}, 0.1, 1000);
  cam.position.set(...cell.camera.position);
  cam.lookAt(...cell.camera.target);
  renderer.render(buildScene(cell), cam);
  const label = document.createElement("div");
  label.textContent = cell.title;
  label.style.cssText = "position:absolute;left:" + (x + 10) + "px;top:" + (row * ${ch} + 8) + "px;color:#fff;font:600 15px sans-serif;text-shadow:0 1px 2px #000";
  document.getElementById("wrap").appendChild(label);
});
window.done = true;
</script></body></html>`;

const browser = await chromium.launch({ args: ["--use-gl=angle", "--use-angle=swiftshader", "--enable-unsafe-swiftshader"] });
const tab = await browser.newPage({ viewport: { width: columns * cw, height: rows * ch } });
tab.on("pageerror", (e) => console.error("page error:", e.message));
await tab.setContent(page);
await tab.waitForFunction("window.done === true", null, { timeout: 120000 });
await tab.locator("#wrap").screenshot({ path: outFile });
await browser.close();
console.log(`rendered ${scene.cells.length} cells -> ${outFile}`);
