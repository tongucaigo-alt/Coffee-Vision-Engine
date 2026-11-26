// Build the Edge adapter from the same contract and exact asset bytes as the USB gateway.
// Before deploying with the CLI, run node atlas_ai_gateway/tool/bundle-mobile.mjs --write.
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const read = path => readFileSync(new URL(path, import.meta.url));
const asset = name => read('../../atlas_contribution_app/assets/'+name);
const original = read('../contract.mjs').toString();
const head = [];
for (const [name,file] of [['prompt','fortune-prompt-v1.json'],['shortFortunePrompt','fortune-prompt-short.json']]) {
  const bytes=asset(file);
  head.push('export const '+name+'='+JSON.stringify(JSON.parse(bytes))+';');
  head.push('export const '+name+'Hash='+JSON.stringify(createHash('sha256').update(bytes).digest('hex'))+';');
}
head.push('const labelRows='+JSON.stringify(JSON.parse(asset('contribution-labels-v1.json')).labels)+';');
const start=original.indexOf('const labels =');
if(start<0) throw Error('Unknown contract asset layout');
const moduleText=head.join('\n')+'\n'+original.slice(start);
if (process.argv.includes('--write')) {
  writeFileSync(new URL('../../supabase/functions/atlas-coffee/coffee-contract.mjs', import.meta.url),moduleText);
} else process.stdout.write(moduleText);
