import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";
import readline from "node:readline";
import { fileURLToPath } from "node:url";
import { chromium } from "playwright";

const VIEWPORTS = {
  desktop: { viewport: { width: 1440, height: 900 }, isMobile: false, hasTouch: false },
  mobile: { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true },
  // An iPad in landscape: its Safari sends a Macintosh user agent, so the keys are on (keyboard.md §4).
  tablet: { viewport: { width: 1024, height: 768 }, isMobile: false, hasTouch: false },
};

const VALID_THEMES = new Set(["light", "dark"]);
const SAFE_NAME_RE = /^[A-Za-z0-9._-]+$/;
const KNOWN_STEP_KEYS = new Set([
  "choose",
  "files",
  "goto",
  "sign_in",
  "click",
  "press",
  "hold",
  "fill",
  "select",
  "value",
  "expect_text",
  "expect_url",
  "screenshot",
  "wait_for",
  "timeout",
  "state",
  "status",
  "phone",
]);
// What happens at the computer while the scenario is his phone's (phone.rb). `code` also opens the address its QR says.
const PHONE_WORDS = new Set(["code", "let_in", "refuse", "take_away", "off", "on"]);

function parseArgs(argv) {
  const opts = {
    scenarioPath: null,
    baseUrl: null,
    headUrl: null,
    outDir: null,
    linkFile: null,
    headed: false,
    slowMo: 0,
  };

  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--base") {
      opts.baseUrl = argv[++i];
    } else if (arg === "--head") {
      opts.headUrl = argv[++i];
    } else if (arg === "--out") {
      opts.outDir = argv[++i];
    } else if (arg === "--link") {
      opts.linkFile = argv[++i];
    } else if (arg === "--headed") {
      opts.headed = true;
    } else if (arg === "--slow-mo") {
      opts.slowMo = Number.parseInt(argv[++i], 10);
      if (!Number.isFinite(opts.slowMo) || opts.slowMo < 0) {
        throw new Error("--slow-mo requires a non-negative integer");
      }
    } else if (arg === "-h" || arg === "--help") {
      console.log("Usage: script/evidence/capture <scenario.json> [--base URL] [--head URL] [--out DIR] [--link FILE] [--headed] [--slow-mo MS]");
      process.exit(0);
    } else if (arg.startsWith("-")) {
      throw new Error(`Unknown option: ${arg}`);
    } else if (!opts.scenarioPath) {
      opts.scenarioPath = arg;
    } else {
      throw new Error(`Unexpected argument: ${arg}`);
    }
  }

  if (!opts.scenarioPath) {
    throw new Error("Missing scenario JSON path.");
  }
  if (!opts.baseUrl && !opts.headUrl) {
    throw new Error("Provide at least one of --base URL or --head URL.");
  }
  if (opts.linkFile === undefined) {
    throw new Error("--link requires the file that holds the launcher's link.");
  }
  return opts;
}

// The launcher's one-time link (spec/01 §8) makes whoever opens it the owner, and a report, a log or a video may travel.
// So it comes in a file, never on the command line; the file goes as it is read; and `withoutCode` keeps the code out of
// every message, Playwright's own included, which quote the address they were opening.
function takeLink(file) {
  const link = fs.readFileSync(file, "utf8").trim();
  fs.rmSync(file);
  if (!/^(http:\/\/127\.0\.0\.1:\d+\/session\/new\?|file:\/\/\/)/.test(link)) {
    throw new Error("--link: the file does not hold a launcher's link.");
  }
  return link;
}

function withoutCode(text) {
  return String(text).replace(/([?&]code=)[^&\s"']+/g, "$1[one-time code]");
}

// `sign_in: "/page"` makes the browser the owner's and ends on that page. With the launcher's link, the link alone must
// lead there, as it does for a newcomer: under WSL2 it is a page on disk that sends the browser on. Without one (a
// checkout), /dev/session signs in, a route an installed Brain does not have, and the page is opened next.
async function signIn(page, landing, { link, url }) {
  if (link) {
    await page.goto(link, { waitUntil: "commit", timeout: 15000 });
    await page.waitForURL((at) => at.origin === new URL(url).origin && at.pathname === landing, { timeout: 15000 }).catch(() => {
      const at = new URL(page.url());
      throw new Error(`The launcher's link ended on ${at.protocol === "file:" ? "its own page" : at.pathname}, not on ${landing}`);
    });
  } else {
    await page.goto(new URL("/dev/session", url).toString(), { waitUntil: "load", timeout: 15000 });
    await page.goto(new URL(landing, url).toString(), { waitUntil: "load", timeout: 15000 });
  }
}

function loadScenario(scenarioPath) {
  if (!fs.existsSync(scenarioPath)) {
    throw new Error(`Scenario file not found: ${scenarioPath}`);
  }
  const raw = fs.readFileSync(scenarioPath, "utf8");
  const scenario = JSON.parse(raw);

  if (!scenario.name || typeof scenario.name !== "string" || !SAFE_NAME_RE.test(scenario.name) || scenario.name === "." || scenario.name === "..") {
    throw new Error(`Invalid scenario name: ${scenario.name}`);
  }

  const viewports = scenario.viewports ?? ["desktop", "mobile"];
  if (!Array.isArray(viewports) || viewports.length === 0 || !viewports.every((v) => Object.hasOwn(VIEWPORTS, v))) {
    throw new Error(`Invalid viewports: ${JSON.stringify(viewports)}`);
  }

  const themes = scenario.themes ?? ["light", "dark"];
  if (!Array.isArray(themes) || themes.length === 0 || !themes.every((t) => VALID_THEMES.has(t))) {
    throw new Error(`Invalid themes: ${JSON.stringify(themes)}`);
  }

  // `video: true` records the first viewport's flow; a list of viewports records each of them.
  const video = scenario.video === true ? [viewports[0]] : (scenario.video || []);
  if (!Array.isArray(video) || !video.every((v) => viewports.includes(v))) {
    throw new Error(`Invalid video viewports: ${JSON.stringify(scenario.video)}`);
  }

  if (!Array.isArray(scenario.steps) || scenario.steps.length === 0) {
    throw new Error("Scenario must define a non-empty steps array.");
  }

  for (const [idx, step] of scenario.steps.entries()) {
    if (!step || typeof step !== "object" || Array.isArray(step)) {
      throw new Error(`Step ${idx} must be a JSON object.`);
    }
    const keys = Object.keys(step);
    if (step.phone && !(scenario.phone === true && PHONE_WORDS.has(step.phone))) {
      throw new Error(`Step ${idx} has no such phone word: ${step.phone}`);
    }
    const unknown = keys.filter((k) => !KNOWN_STEP_KEYS.has(k));
    if (unknown.length > 0) {
      throw new Error(`Step ${idx} has unknown keys: ${unknown.join(", ")}`);
    }
    if (step.screenshot && (!SAFE_NAME_RE.test(step.screenshot) || step.screenshot === "." || step.screenshot === "..")) {
      throw new Error(`Step ${idx} has invalid screenshot name: ${step.screenshot}`);
    }
  }

  return {
    name: scenario.name,
    viewports,
    themes,
    allThemesOnMobile: Boolean(scenario.all_themes_on_mobile),
    video,
    phone: scenario.phone === true,
    steps: scenario.steps,
  };
}

// `"phone": true` in a scenario: the browser is his phone, at the `https` address of the checkout that phone.rb serves by itself. It takes
// the place of the URL that --head names.
async function startPhone(repoRoot) {
  const child = spawn(path.join(repoRoot, "bin/rails"), ["runner", path.join(repoRoot, "script/evidence/phone.rb")], { cwd: repoRoot, stdio: ["pipe", "pipe", "inherit"] });
  const lines = readline.createInterface({ input: child.stdout })[Symbol.asyncIterator]();
  const answer = async () => {
    const { value, done } = await lines.next();
    if (done) throw new Error("script/evidence/phone.rb ended");
    return JSON.parse(value);
  };
  const ended = new Promise((resolve) => child.once("exit", resolve));

  return {
    ...(await answer()),
    tell: (word) => { child.stdin.write(`${word}\n`); return answer(); },
    stop: () => { child.stdin.end(); return ended; },
  };
}

async function waitForTurboSettle(page) {
  await page.waitForLoadState("domcontentloaded");
  await page.waitForFunction(() => !document.documentElement.hasAttribute("aria-busy"), { timeout: 5000 }).catch(() => {});
  await page.waitForLoadState("networkidle", { timeout: 3000 }).catch(() => {});
}

async function applyTheme(page, theme) {
  const daisyTheme = theme === "dark" ? "brain-dark" : "brain-light";
  await page.evaluate((t) => {
    document.documentElement.dataset.theme = t;
  }, daisyTheme);
}

async function runPass({ browser, side, url, viewportName, theme, recordVideo, outDir, steps, link, phone }) {
  const vpConfig = VIEWPORTS[viewportName];
  const videoTmpDir = recordVideo ? path.join(outDir, ".video-tmp") : null;
  if (videoTmpDir) fs.mkdirSync(videoTmpDir, { recursive: true });

  const context = await browser.newContext({
    ...vpConfig,
    colorScheme: theme,
    ...(recordVideo ? { recordVideo: { dir: videoTmpDir, size: vpConfig.viewport } } : {}),
  });

  const daisyTheme = theme === "dark" ? "brain-dark" : "brain-light";
  await context.addInitScript((t) => {
    document.addEventListener("DOMContentLoaded", () => {
      document.documentElement.dataset.theme = t;
    });
  }, daisyTheme);

  const page = await context.newPage();
  const runRecord = {
    side,
    url,
    viewport: viewportName,
    theme,
    ok: true,
    assertions: [],
    files: [],
    error: null,
  };

  try {
    for (const [index, step] of steps.entries()) {
      const timeout = Number.isFinite(step.timeout) ? step.timeout : 5000;

      if (step.goto) {
        const target = new URL(step.goto, url).toString();
        const response = await page.goto(target, { waitUntil: "load", timeout: Math.max(timeout, 15000) });
        if (!response || (step.status ? response.status() !== step.status : response.status() >= 400)) {
          const status = response ? response.status() : "no response";
          throw new Error(`Step ${index} goto ${step.goto} returned HTTP ${status}`);
        }
        await waitForTurboSettle(page);
        await applyTheme(page, theme);
      } else if (step.phone) {
        const said = await phone.tell(step.phone);
        if (said.code) await page.goto(new URL(`/celular#${said.code}`, url).toString(), { waitUntil: "load", timeout: 15000 });
      } else if (step.sign_in) {
        await signIn(page, step.sign_in, { link, url });
        await waitForTurboSettle(page);
        await applyTheme(page, theme);
      } else if (step.click) {
        await page.locator(step.click).first().click({ timeout });
        await waitForTurboSettle(page);
      } else if (step.select) {
        await page.locator(step.select).first().selectOption(String(step.value ?? ""), { timeout });
      } else if (step.fill) {
        if (typeof step.fill === "string") {
          await page.locator(step.fill).first().fill(String(step.value ?? ""), { timeout });
        } else if (step.fill && typeof step.fill === "object") {
          await page.locator(step.fill.selector).first().fill(String(step.fill.value ?? ""), { timeout });
        } else {
          throw new Error(`Step ${index} invalid fill directive`);
        }
      } else if (step.choose) {
        await page.locator(step.choose).first().setInputFiles(step.files, { timeout });
      } else if (step.press) {
        if (viewportName !== "mobile") {
          await page.keyboard.press(step.press);
          await waitForTurboSettle(page);
        }
      } else if (step.hold) {
        if (viewportName !== "mobile") {
          await page.keyboard.down(step.hold);
          try {
            if (step.screenshot) {
              const fileName = `${side}-${viewportName}-${theme}-${step.screenshot}.png`;
              const filePath = path.join(outDir, fileName);
              await page.screenshot({ path: filePath, fullPage: true, animations: "disabled" });
              runRecord.files.push(fileName);
            }
          } finally {
            await page.keyboard.up(step.hold);
          }
        }
      } else if (step.wait_for) {
        const selector = typeof step.wait_for === "string" ? step.wait_for : step.wait_for.selector;
        const state = typeof step.wait_for === "object" && step.wait_for.state ? step.wait_for.state : (step.state ?? "visible");
        await page.locator(selector).first().waitFor({ state, timeout });
      } else if (step.expect_text !== undefined) {
        const assertion = { step: index, type: "expect_text", expected: step.expect_text, ok: false };
        try {
          await page.getByText(step.expect_text).first().waitFor({ state: "visible", timeout });
          assertion.ok = true;
          runRecord.assertions.push(assertion);
        } catch (err) {
          assertion.error = `Expected visible text not found: ${JSON.stringify(step.expect_text)}`;
          runRecord.assertions.push(assertion);
          throw new Error(assertion.error);
        }
      } else if (step.expect_url !== undefined) {
        const assertion = { step: index, type: "expect_url", expected: step.expect_url, ok: false };
        const deadline = Date.now() + timeout;
        let actualPath = new URL(page.url()).pathname;
        while (actualPath !== step.expect_url && Date.now() < deadline) {
          await page.waitForTimeout(100);
          actualPath = new URL(page.url()).pathname;
        }
        assertion.actual = actualPath;
        if (actualPath === step.expect_url) {
          assertion.ok = true;
          runRecord.assertions.push(assertion);
        } else {
          assertion.error = `Expected URL path ${JSON.stringify(step.expect_url)}, got ${JSON.stringify(actualPath)}`;
          runRecord.assertions.push(assertion);
          throw new Error(assertion.error);
        }
      } else if (step.screenshot) {
        const fileName = `${side}-${viewportName}-${theme}-${step.screenshot}.png`;
        const filePath = path.join(outDir, fileName);
        await page.screenshot({ path: filePath, fullPage: true, animations: "disabled" });
        runRecord.files.push(fileName);
      }
    }
  } catch (err) {
    runRecord.ok = false;
    runRecord.error = withoutCode(err instanceof Error ? err.message : err);
  } finally {
    const video = recordVideo ? page.video() : null;
    await context.close();
    if (video) {
      const rawVideoPath = await video.path().catch(() => null);
      if (rawVideoPath && fs.existsSync(rawVideoPath)) {
        const destName = `flow-after-${viewportName}.webm`;
        const destPath = path.join(outDir, destName);
        fs.renameSync(rawVideoPath, destPath);
        runRecord.files.push(destName);
      }
      if (videoTmpDir) fs.rmSync(videoTmpDir, { recursive: true, force: true });
    }
  }

  return runRecord;
}

function themesFor(scenario, viewportName) {
  return viewportName === "mobile" && !scenario.allThemesOnMobile
    ? [scenario.themes.includes("light") ? "light" : scenario.themes[0]]
    : scenario.themes;
}

async function main() {
  const opts = parseArgs(process.argv.slice(2));
  const scenario = loadScenario(opts.scenarioPath);

  const scriptDir = path.dirname(fileURLToPath(import.meta.url));
  const repoRoot = path.resolve(scriptDir, "../..");
  const outDir = opts.outDir ? path.resolve(opts.outDir) : path.join(repoRoot, "tmp/evidence", scenario.name);
  fs.mkdirSync(outDir, { recursive: true });

  const targets = [];
  if (opts.baseUrl) targets.push({ side: "before", url: opts.baseUrl });
  if (opts.headUrl) targets.push({ side: "after", url: opts.headUrl });

  const report = {
    name: scenario.name,
    scenario: path.resolve(opts.scenarioPath),
    started_at: new Date().toISOString(),
    finished_at: null,
    ok: true,
    runs: [],
    files: [],
  };

  const passes = targets.length * scenario.viewports.reduce((sum, name) => sum + themesFor(scenario, name).length, 0);
  if (opts.linkFile && (passes !== 1 || scenario.steps.filter((step) => step.sign_in).length !== 1)) {
    throw new Error(`--link is good for one sign-in: the scenario needs one pass (it has ${passes}) and one sign_in step.`);
  }
  const link = opts.linkFile ? takeLink(opts.linkFile) : null;

  const phone = scenario.phone ? await startPhone(repoRoot) : null;
  if (phone) targets.splice(0, targets.length, { side: "after", url: phone.origin });
  const browser = await chromium.launch({
    headless: !opts.headed,
    slowMo: opts.slowMo,
    args: phone ? [`--host-resolver-rules=MAP ${phone.name} 127.0.0.1:${phone.port}`, "--ignore-certificate-errors"] : [],
  });
  try {
    for (const target of targets) {
      for (const viewportName of scenario.viewports) {
        const themesForViewport = themesFor(scenario, viewportName);

        for (const theme of themesForViewport) {
          const recordVideo = scenario.video.includes(viewportName)
            && target.side === "after"
            && theme === themesForViewport[0];

          const runRecord = await runPass({
            browser,
            side: target.side,
            url: target.url,
            viewportName,
            theme,
            recordVideo,
            outDir,
            steps: scenario.steps,
            link,
            phone,
          });

          report.runs.push(runRecord);
          report.files.push(...runRecord.files);
          if (!runRecord.ok) report.ok = false;
        }
      }
    }
  } finally {
    await browser.close();
    await phone?.stop();
  }

  report.finished_at = new Date().toISOString();
  const reportPath = path.join(outDir, "report.json");
  fs.writeFileSync(reportPath, JSON.stringify(report, null, 2) + "\n", "utf8");

  if (!report.ok) {
    const failures = report.runs.filter((r) => !r.ok).map((r) => `${r.side}/${r.viewport}/${r.theme}: ${r.error}`);
    console.error(`Evidence capture failed (${failures.length} run(s)):\n  - ${failures.join("\n  - ")}`);
    console.error(`Report: ${reportPath}`);
    process.exit(1);
  }

  console.log(`Evidence captured in ${outDir} (${report.files.length} file(s), ${report.runs.length} pass(es)).`);
  console.log(`Report: ${reportPath}`);
}

main().catch((err) => {
  console.error(withoutCode(err instanceof Error ? err.message : err));
  process.exit(1);
});
