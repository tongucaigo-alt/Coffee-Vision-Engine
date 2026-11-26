import { execFile } from 'node:child_process';
import { promisify } from 'node:util';

const runAdb = promisify(execFile);
const endpoint = 'tcp:8787';

export function startUsbReverse({ serial, adbPath = 'adb', intervalMs = 5000, run = runAdb } = {}) {
  if (typeof serial !== 'string' || !serial.trim()) return () => {};

  const args = ['-s', serial.trim(), 'reverse'];
  const options = { windowsHide: true, timeout: 4000, maxBuffer: 64 * 1024 };
  let stopped = false;
  let timer;

  async function check() {
    try {
      const { stdout } = await run(adbPath, [...args, '--list'], options);
      // Each row ends in the device endpoint followed by the host endpoint.
      const occupied = stdout.split(/\r?\n/).some(line => line.trim().split(/\s+/).at(-2) === endpoint);
      if (!stopped && !occupied) {
        await run(adbPath, [...args, '--no-rebind', endpoint, endpoint], options);
      }
    } catch {
      // Device absent, adb unavailable, or a mapping appeared between calls.
    }
    if (!stopped) {
      timer = setTimeout(check, intervalMs);
      timer.unref();
    }
  }

  void check();
  return () => {
    stopped = true;
    clearTimeout(timer);
  };
}
