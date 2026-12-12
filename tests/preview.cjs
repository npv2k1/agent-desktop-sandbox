const { chromium } = require('playwright-core');
const { execFileSync } = require('node:child_process');

function desktop(...args) {
  execFileSync('docker', ['compose', 'exec', '-T',
    '-e', 'XAUTHORITY=/run/user/1000/Xauthority', '-e', 'XDG_RUNTIME_DIR=/run/user/1000',
    'desktop', ...args], { stdio: 'inherit' });
}

async function preview() {
  const browser = await chromium.launch({ channel: 'chrome' });
  try {
    const page = await browser.newPage({
      viewport: { width: 1600, height: 960 },
      httpCredentials: { username: 'agent', password: process.env.DESKTOP_PASSWORD },
    });
    await page.goto('http://127.0.0.1:8080/desktop');
    await page.getByText('View only', { exact: true }).waitFor();
    await page.waitForFunction(() => {
      const canvas = document.querySelector('main canvas');
      if (!canvas || canvas.width < 1000) return false;
      const tmp = document.createElement("canvas"); tmp.width = canvas.width;
      const ctx = tmp.getContext("2d"); ctx.drawImage(canvas, 0, 0);
      const pixels = ctx.getImageData(0, 0, canvas.width, 32).data;
      return pixels.some((v, i) => i % 4 !== 3 && v > 80);
    });
    await page.screenshot({ path: 'preview/01-desktop.png' });

    const commands = [
      'echo "Development environment"; echo',
      'echo Node.js $(node -v); python3 -V; rustc -V; go version',
      'git --version; git lfs version; gh --version | head -1',
      'docker --version; docker compose version; kubectl version --client',
      'helm version --short; minikube version; fish --version; nvim --version | head -1',
      'touch /tmp/preview-ready',
    ].join('; ');
    desktop('bash', '-c', `
      dbus-run-session -- xfce4-terminal --disable-server --hold --geometry=105x24+290+160 \
        -x bash -c "$1" >/tmp/terminal.log 2>&1 </dev/null &
      for i in {1..60}; do
        if test -e /tmp/preview-ready; then sleep 1; exit 0; fi
        sleep .5
      done
      cat /tmp/terminal.log
      exit 1
    `, 'preview', commands);
    await page.screenshot({ path: 'preview/02-toolchains.png' });
  } finally {
    await browser.close();
  }
}

preview().catch(error => { console.error(error); process.exitCode = 1; });
