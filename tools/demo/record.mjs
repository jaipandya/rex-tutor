// Records the README GIFs: each state of tools/demo/scenes.js, drawn by stage.html in headless
// Chrome, stitched by ffmpeg. Needs Chrome (set CHROME=/path/to/chrome) and ffmpeg.
// Usage: rex do tools/demo/frames.lua height=26 && node tools/demo/record.mjs [scene...]
import { execFileSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import vm from "node:vm";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "../..");
const build = path.join(here, "build");
const out = path.join(root, "docs", "media");
const chrome = process.env.CHROME || "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome";
const scale = 2, W = 1280, H = 760, GIF_W = Number(process.env.GIF_W || 1200);

// The tutor's screens, as a script stage.html can load from file://.
const frames = {};
for (const f of fs.readdirSync(build).filter(f => f.endsWith(".json"))) {
  const j = JSON.parse(fs.readFileSync(path.join(build, f), "utf8")); frames[j.chapter] = j;
}
fs.writeFileSync(path.join(build, "frames.js"), "window.FRAMES = " + JSON.stringify(frames) + ";\n");

const ctx = {}; vm.createContext(ctx); vm.runInContext(fs.readFileSync(path.join(here, "scenes.js"), "utf8"), ctx);
const scenes = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(ctx.SCENES);
fs.mkdirSync(out, { recursive: true });

for (const name of scenes) {
  const states = ctx.SCENES[name].states;
  const dir = path.join(build, name); fs.rmSync(dir, { recursive: true, force: true }); fs.mkdirSync(dir);
  const list = [];
  states.forEach((s, i) => {
    const png = path.join(dir, String(i).padStart(3, "0") + ".png");
    execFileSync(chrome, ["--headless", "--use-mock-keychain", "--password-store=basic", "--disable-gpu", "--hide-scrollbars",
      "--no-first-run", "--allow-file-access-from-files", `--window-size=${W},${H}`, `--force-device-scale-factor=${scale}`,
      `--screenshot=${png}`, `file://${path.join(here, "stage.html")}#scene=${name}&i=${i}`], { stdio: "ignore" });
    list.push(`file '${png}'`, `duration ${(s.ms / 1000).toFixed(3)}`);
  });
  list.push(list[list.length - 2]); // the concat demuxer needs the last file repeated
  fs.writeFileSync(path.join(dir, "list.txt"), list.join("\n") + "\n");
  const gif = path.join(out, `${name}.gif`);
  execFileSync("ffmpeg", ["-loglevel", "error", "-y", "-f", "concat", "-safe", "0", "-i", path.join(dir, "list.txt"),
    "-vf", `fps=25,scale=${GIF_W}:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=192:stats_mode=full[p];[b][p]paletteuse=dither=none`,
    gif]);
  console.log(`${gif}  ${states.length} states, ${(fs.statSync(gif).size / 1048576).toFixed(1)} MB`);
}
