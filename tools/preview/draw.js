// Draws the frames film.py wrote (frames.json, setup.json in the folder) with draw.html and saves
// one JPEG each. usage: node draw.js <draw.html> <folder>. Runs four pages at once.
const fs = require("fs"), path = require("path");
const { chromium } = require("playwright");
(async () => {
  const [html, dir] = process.argv.slice(2);
  const frames = JSON.parse(fs.readFileSync(path.join(dir, "frames.json"), "utf8"));
  const setup = JSON.parse(fs.readFileSync(path.join(dir, "setup.json"), "utf8"));
  const browser = await chromium.launch();
  const n = Math.min(4, frames.length);
  let next = 0;
  await Promise.all(Array.from({ length: n }, async () => {
    const page = await browser.newPage();
    page.on("pageerror", e => { console.error(String(e)); process.exit(1); });
    await page.goto("file://" + path.resolve(html));
    await page.evaluate(s => window.prepare(s), setup);
    while (next < frames.length) {
      const i = next++;
      const url = await page.evaluate(f => window.draw(f), frames[i]);
      fs.writeFileSync(path.join(dir, "shot" + String(i).padStart(5, "0") + ".jpg"), Buffer.from(url.split(",")[1], "base64"));
    }
  }));
  await browser.close();
})();
