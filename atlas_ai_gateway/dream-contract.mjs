import { readFileSync } from 'node:fs';
import { createHash } from 'node:crypto';
import { exact } from './contract.mjs';
const bytes=readFileSync(new URL('../atlas_contribution_app/assets/dream-prompt-v1.json',import.meta.url));
export const dreamPrompt=JSON.parse(bytes);
export const dreamPromptHash=createHash('sha256').update(bytes).digest('hex');
export const dreamContextVersion='atlas-dream-context-v1';
export function validateDreamContext(context) {
  exact(context,['version','language','text']);
  if(context.version!==dreamContextVersion || context.language!=='tr' || typeof context.text!=='string' ||
    !context.text.trim() || context.text.length>12000) throw new Error('invalid_dream');
}
export function dreamMessages(context,noThink) {
  return [{role:'system',content:dreamPrompt.system},{role:'user',content:JSON.stringify(context)+(noThink?'\n/no_think':'')}];
}
export function dreamQualityError(text,finish) {
  if(finish!=='stop'||typeof text!=='string'||text.trim().length<80||text.length>12000)return 'incomplete';
  return /<\/?think|```|\b(system|assistant|analysis|reasoning)\s*:/iu.test(text)?'reasoning':null;
}
