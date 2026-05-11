#!/usr/bin/env bash
set -euo pipefail

source "$(dirname "$0")/common.sh"

credentials_file="$SNOWDAG_WORK_DIR/airflow_credentials.env"
output_dir="${SNOWDAG_SCREENSHOT_DIR:-$SNOWDAG_WORK_DIR/screenshots}"

if [[ ! -f "$credentials_file" ]]; then
  echo "Airflow credentials not found. Run make deploy first." >&2
  exit 1
fi

if ! command -v node >/dev/null 2>&1; then
  echo "Node.js is required for automated screenshots." >&2
  exit 1
fi

if ! node -e "require('playwright')" >/dev/null 2>&1; then
  echo "The Playwright Node package is required for automated screenshots." >&2
  echo "Run: npm install --no-save playwright && npx playwright install chromium" >&2
  echo "Install it in your local tooling environment, then run make screenshots again." >&2
  exit 1
fi

airflow_url="$(./scripts/service-info.sh --airflow-url)"

# shellcheck disable=SC1090
source "$credentials_file"

mkdir -p "$output_dir"

AIRFLOW_URL="$airflow_url" \
AIRFLOW_ADMIN_USERNAME="$AIRFLOW_ADMIN_USERNAME" \
AIRFLOW_ADMIN_PASSWORD="$AIRFLOW_ADMIN_PASSWORD" \
SNOWDAG_SCREENSHOT_DIR="$output_dir" \
SNOWDAG_SCREENSHOT_HEADED="${SNOWDAG_SCREENSHOT_HEADED:-}" \
SNOWDAG_SCREENSHOT_WIDTH="${SNOWDAG_SCREENSHOT_WIDTH:-1440}" \
SNOWDAG_SCREENSHOT_HEIGHT="${SNOWDAG_SCREENSHOT_HEIGHT:-1000}" \
node <<'NODE'
const path = require("path");
const { chromium } = require("playwright");

const airflowUrl = process.env.AIRFLOW_URL;
const username = process.env.AIRFLOW_ADMIN_USERNAME;
const password = process.env.AIRFLOW_ADMIN_PASSWORD;
const outputDir = process.env.SNOWDAG_SCREENSHOT_DIR;
const headed = process.env.SNOWDAG_SCREENSHOT_HEADED === "1";
const width = Number(process.env.SNOWDAG_SCREENSHOT_WIDTH || "1440");
const height = Number(process.env.SNOWDAG_SCREENSHOT_HEIGHT || "1000");

async function save(page, fileName) {
  await page.screenshot({
    path: path.join(outputDir, fileName),
    fullPage: true,
  });
}

async function expectVisible(page, label, locators) {
  for (const locator of locators) {
    const match = page.locator(locator).first();
    if (await match.isVisible({ timeout: 5000 }).catch(() => false)) {
      return;
    }
  }

  throw new Error(`Expected ${label} before taking screenshot. Current page: ${pageLocation(page)}`);
}

function pageLocation(page) {
  try {
    const url = new URL(page.url());
    return `${url.origin}${url.pathname}`;
  } catch {
    return page.url();
  }
}

function requireAirflowPage(page) {
  if (page.url().includes("/oauth/authorize")) {
    throw new Error(
      "Snowflake endpoint browser sign-in is required before Airflow can load. " +
      "Run SNOWDAG_SCREENSHOT_HEADED=1 make screenshots and complete the Snowflake sign-in."
    );
  }
}

async function goto(page, route) {
  const url = new URL(route, airflowUrl).toString();
  await page.goto(url, { waitUntil: "domcontentloaded" });
  await page.waitForLoadState("networkidle", { timeout: 30000 }).catch(() => {});
}

(async () => {
  const browser = await chromium.launch({ headless: !headed });
  const page = await browser.newPage({ viewport: { width, height } });

  await page.goto(airflowUrl, { waitUntil: "domcontentloaded" });

  const usernameInput = page.locator('input[name="username"]');
  if (!(await usernameInput.count()) && headed) {
    console.log("Complete any Snowflake browser sign-in. Waiting for the Airflow login form...");
    await usernameInput.waitFor({ state: "visible", timeout: 180000 }).catch(() => {});
  }

  if (await usernameInput.count()) {
    await usernameInput.fill(username);
    await page.locator('input[name="password"]').fill(password);
    await Promise.all([
      page.waitForLoadState("networkidle", { timeout: 30000 }).catch(() => {}),
      page.locator('button[type="submit"], input[type="submit"]').first().click(),
    ]);
  }

  requireAirflowPage(page);
  await expectVisible(page, "the Airflow DAGs page", [
    'a[href*="snowdag_dbt_snowpark"]',
    'text=snowdag_dbt_snowpark',
  ]);
  await save(page, "airflow-dags.png");

  await goto(page, "/dags/snowdag_dbt_snowpark/grid");
  await expectVisible(page, "the snowdag DAG Grid view", [
    'text=snowdag_dbt_snowpark',
    '[data-testid="grid-view"]',
    'text=Grid',
  ]);
  await save(page, "airflow-snowdag-grid.png");

  await goto(page, "/dags/snowdag_dbt_snowpark/graph");
  await expectVisible(page, "the snowdag DAG Graph view", [
    'text=snowdag_dbt_snowpark',
    'text=snowdbt_build',
    'text=snowpark_summary',
  ]);
  await save(page, "airflow-snowdag-graph.png");

  await browser.close();
})();
NODE

echo "Screenshots written to $output_dir"
