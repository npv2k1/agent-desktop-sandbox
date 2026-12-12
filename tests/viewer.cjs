const { chromium } = require('playwright-core');

async function testViewer() {
  const browser = await chromium.launch({ channel: 'chrome' });
  try {
    const page = await browser.newPage({
      httpCredentials: { username: 'agent', password: process.env.DESKTOP_PASSWORD },
    });
    page.setDefaultTimeout(15000);
    page.on('pageerror', error => console.error(error.message));
    await page.goto('http://127.0.0.1:8080/desktop');
    await page.getByText('View only', { exact: true }).waitFor();
    await page.getByRole('button', { name: 'Take control' }).click();
    await page.getByText('Agent paused', { exact: true }).waitFor();
    await page.getByRole('button', { name: 'Resume agent' }).click();
    await page.getByText('View only', { exact: true }).waitFor();
    console.log('Viewer smoke test passed');
  } finally {
    await browser.close();
  }
}

testViewer().catch(error => { console.error(error); process.exitCode = 1; });
