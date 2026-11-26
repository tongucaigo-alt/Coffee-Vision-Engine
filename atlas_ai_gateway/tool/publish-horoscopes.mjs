import { readFile } from 'node:fs/promises';
import { setTimeout as delay } from 'node:timers/promises';
import { pathToFileURL } from 'node:url';
import { publicationDay, publishHoroscopes, signs, signLabels } from '../horoscopes.mjs';

const systemPrompt='Atlas için sade Türkçe günlük burç yorumu yaz. 100–160 kelime, kısa paragraflar. Eğlence ve öz değerlendirme amaçlı, genel ve nazik bir düşünme daveti sun. Kesin gelecek, kişiye özel olay, sağlık, yatırım veya hukuki yönlendirme verme. Yalnız istenen tarih ve burç için metin yaz; teknik açıklama, düşünce zinciri ve kod gösterme.';

export function createHoroscopeGenerator(config,fetchImpl=fetch,{paceKimi=false}={}) {
  const settings=config?.horoscopes;
  const model=settings?.model??config?.models?.[settings?.modelAlias];
  if(!model||typeof model.model!=='string'||!model.model.trim()||
     typeof settings?.directory!=='string'||!settings.directory.trim()) {
    throw new Error('publisher_not_configured');
  }
  let base;
  try { base=new URL(model.baseUrl); }
  catch { throw new Error('invalid_upstream'); }
  if(base.username||base.password||base.search||base.hash||
     (base.protocol!=='https:'&&!(base.protocol==='http:'&&['localhost','127.0.0.1','[::1]'].includes(base.hostname)))) {
    throw new Error('invalid_upstream');
  }
  const kimiInstant=base.origin==='https://api.moonshot.ai'&&base.pathname.replace(/\/$/,'')==='/v1'&&model.model==='kimi-k2.6';
  const endpoint=base.href.replace(/\/$/,'')+'/chat/completions';
  // Leave room for the shared Kimi test connection's request rate.
  const interval=paceKimi&&kimiInstant ? 22000 : 0;
  let lastStarted=-Infinity;
  return async(sign,day)=>{
    const wait=interval-(performance.now()-lastStarted);
    if(wait>0)await delay(wait);
    if(interval&&publicationDay()!==day)throw new Error('publication_day_changed');
    lastStarted=performance.now();
    const response=await fetchImpl(endpoint,{
      method:'POST',redirect:'error',signal:AbortSignal.timeout(120000),
      headers:{'Content-Type':'application/json',...(model.apiKey?{Authorization:`Bearer ${model.apiKey}`}:{})},
      body:JSON.stringify({model:model.model,stream:false,temperature:kimiInstant?0.6:0.7,max_tokens:700,
        ...(kimiInstant?{thinking:{type:'disabled'}}:{}),
        messages:[{role:'system',content:systemPrompt},
          {role:'user',content:`${day} · ${signLabels[signs.indexOf(sign)]}${model.noThink&&!kimiInstant?'\n/no_think':''}`}]})});
    if(!response.ok)throw new Error(`upstream_http_${response.status}`);
    let data;
    try { data=await response.json(); }
    catch { throw new Error('invalid_upstream_response'); }
    const choice=data?.choices?.[0];
    if(choice?.finish_reason!=='stop')throw new Error('incomplete_horoscope');
    return choice.message?.content;
  };
}

function safeFailureReason(error) {
  if(error.code==='EEXIST')return 'publisher_lock_exists';
  if(error.name==='TimeoutError'||error.name==='AbortError')return 'upstream_timeout';
  if(error instanceof TypeError&&error.message==='fetch failed')return 'upstream_connection';
  const known=['explicit_generate_required','publisher_not_configured','invalid_upstream','invalid_configuration',
    'invalid_upstream_response','incomplete_horoscope','invalid_horoscope','invalid_checkpoint','horoscopes_unavailable',
    'uncertain_attempt_requires_operator_review','publication_day_changed'];
  return known.includes(error.message)||/^upstream_http_[1-5]\d{2}$/u.test(error.message)
    ? error.message
    : 'publisher_failed';
}

async function main() {
  let day=publicationDay();
  let completed=0;
  try {
    if(!process.argv.includes('--generate'))throw new Error('explicit_generate_required');
    let config;
    try { config=JSON.parse(await readFile(process.env.ATLAS_AI_CONFIG,'utf8')); }
    catch { throw new Error('invalid_configuration'); }
    await publishHoroscopes({directory:config?.horoscopes?.directory,generate:createHoroscopeGenerator(config,fetch,{paceKimi:true}),
      onProgress:progress=>{
        ({day,completed}=progress);
        console.log(JSON.stringify(progress));
      }});
  } catch(error) {
    console.error(JSON.stringify({day,status:'failed',completed,reason:safeFailureReason(error)}));
    process.exitCode=1;
  }
}

if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href)await main();
