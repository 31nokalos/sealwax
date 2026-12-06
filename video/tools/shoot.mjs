// usage: node shoot.mjs <jobs.json>
// jobs: [{url, out, full?:bool, width?:1920, height?:1080, scale?:1, actions?:[{type:'fill',sel,value}|{type:'click',sel}|{type:'wait',ms}]}]
// Connects to the shared browser via CDP, opens its OWN context/pages and closes them.
import { createRequire } from 'module';
// playwright-core is resolved from PLAYWRIGHT_DIR (any folder with node_modules/playwright-core).
const require = createRequire((process.env.PLAYWRIGHT_DIR || '/Users/godmode/.godmode/agents/godmode/workspace/codegeist/tools') + '/');
const { chromium } = require('playwright-core');
import fs from 'fs';
const jobs = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const browser = await chromium.connectOverCDP(process.env.GODMODE_BROWSER_CDP_URL);
const ctx = await browser.newContext({ viewport: { width: 1920, height: 1080 }, deviceScaleFactor: 1, colorScheme: 'light' });
try {
  for (const j of jobs) {
    const page = await ctx.newPage();
    await page.setViewportSize({ width: j.width || 1920, height: j.height || 1080 });
    await page.goto(j.url, { waitUntil: 'networkidle' });
    await page.waitForTimeout(400);
    for (const a of j.actions || []) {
      if (a.type === 'fill') await page.fill(a.sel, a.value);
      if (a.type === 'click') await page.click(a.sel);
      if (a.type === 'wait') await page.waitForTimeout(a.ms);
      if (a.type === 'shot') await page.screenshot({ path: a.out, fullPage: !!a.full });
      if (a.type === 'scrollTo') await page.evaluate((s) => document.querySelector(s)?.scrollIntoView({block: 'start'}), a.sel);
    }
    await page.screenshot({ path: j.out, fullPage: !!j.full });
    console.log('shot', j.out);
    await page.close();
  }
} finally {
  await ctx.close();
  await browser.close().catch(() => {}); // disconnect only
}
