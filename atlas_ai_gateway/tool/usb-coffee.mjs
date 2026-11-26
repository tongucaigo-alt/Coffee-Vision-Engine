import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { createHash } from 'node:crypto';
import { createGateway } from '../server.mjs';
import { coffeeArchive } from '../coffee-archive.mjs';
import { startUsbReverse } from './usb-reverse.mjs';

// The fixture phone receives only its Atlas tester token through authorized USB.
const directory = join(process.env.LOCALAPPDATA, 'AtlasAiBeta');
const read = name => JSON.parse(readFileSync(join(directory, name), 'utf8').replace(/^\uFEFF/, ''));
const testers = read('gateway.json').testers;
const credential = read('tester-credentials.json').find(entry =>
  testers.some(t => !t.revoked && t.id === entry.id &&
    t.hash === createHash('sha256').update(entry.token).digest('hex')));
if (!credential) throw new Error('No matching active test access');
const model = {
  baseUrl: 'https://api.moonshot.ai/v1', model: 'kimi-k3.1-pro', noThink: true,
  apiKey: read('kimi-test-defines.json').ATLAS_KIMI_TEST_KEY,
};
if (!model.apiKey) throw new Error('Missing server-side provider access');
const server = createGateway({
  testCallLimit: process.env.ATLAS_COFFEE_VERIFY_ONLY === '1' ? 0 : 1,
  archive: process.env.ATLAS_COFFEE_WRITER ?
    coffeeArchive(process.env.ATLAS_PUBLIC_KEY, process.env.ATLAS_COFFEE_WRITER) : null,
  config: () => ({ models: { atlas: model } }),
  tokens: () => read('gateway.json').testers.filter(t => t.id === credential.id),
  fetchImpl: async (url, options) => {
    console.log('Submitting the authorized coffee reading');
    const response = await fetch(url, options);
    console.log('Provider HTTP status', response.status);
    return response;
  },
});
server.listen(8787, '127.0.0.1', () => {
  const stopReverse = startUsbReverse({ serial: process.env.ATLAS_USB_SERIAL });
  server.once('close', stopReverse);
  console.log('USB Atlas gateway ready');
});
