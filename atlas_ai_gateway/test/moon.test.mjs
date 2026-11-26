import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, rm, readFile, readdir, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createHash } from 'node:crypto';
import { createGateway } from '../server.mjs';
import { publishHoroscopes, readHoroscope, publicationDay, signs } from '../horoscopes.mjs';
import { dreamPrompt, dreamPromptHash, validateDreamContext } from '../dream-contract.mjs';
import { createHoroscopeGenerator } from '../tool/publish-horoscopes.mjs';
const text='Bu sentetik yorum, kendine sakin bir alan açmayı ve gününe dair düşüncelerini fark etmeyi çağrıştırabilir. '.repeat(3);
async function directory(t){const dir=await mkdtemp(join(tmpdir(),'atlas-moon-'));t.after(()=>rm(dir,{recursive:true,force:true}));return dir;}
async function gateway(t,options={}){
  const token='m'.repeat(40),alternate='n'.repeat(40);let calls=0;
  const server=createGateway({config:()=>({models:{atlas:{baseUrl:'http://127.0.0.1:1/v1',model:'synthetic'}}}),
    tokens:()=>[token,alternate].map((value,i)=>({id:`owner-${i}`,hash:createHash('sha256').update(value).digest('hex')})),
    fetchImpl:async(_,opts)=>{calls++;assert.equal(JSON.parse(opts.body).messages[0].content,dreamPrompt.system);return new Response(JSON.stringify({choices:[{finish_reason:'stop',message:{content:text}}]}));},...options});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  t.after(()=>new Promise(resolve=>{server.closeAllConnections();server.close(resolve);}));
  return {calls:()=>calls,request:(route,method='GET',body,useAlternate=false)=>fetch(`http://127.0.0.1:${server.address().port}/api/ai/v1${route}`,{
    method,headers:{Authorization:`Bearer ${useAlternate?alternate:token}`,'Idempotency-Key':'dream-synthetic-123456789'},...(body?{body:JSON.stringify(body)}:{})})};
}
test('dream context only accepts required text and its own prompt, duplicate action produces once',async t=>{
  const context={version:'atlas-dream-context-v1',language:'tr',text:'Sentetik rüya'};
  validateDreamContext(context);assert.throws(()=>validateDreamContext({...context,personalNote:'private'}));
  const g=await gateway(t);const caps=await(await g.request('/capabilities')).json();assert.equal(caps.dream.promptHash,dreamPromptHash);
  const body={context,promptVersion:dreamPrompt.version,modelAlias:'atlas',generationLimits:{maxAttempts:1,maxDurationMs:180000}};
  const job=await(await g.request('/jobs','POST',body)).json();
  assert.equal((await(await g.request('/jobs','POST',body)).json()).jobId,job.jobId);
  let result;
  for(let i=0;i<100;i++){result=await(await g.request(`/jobs/${job.jobId}`)).json();if(result.state==='completed')break;await new Promise(r=>setTimeout(r,10));}
  assert.equal(result.state,'completed');assert.equal(result.result.promptHash,dreamPromptHash);assert.equal(g.calls(),1);
  assert.equal((await g.request('/jobs','POST',{...body,generationLimits:{maxAttempts:2,maxDurationMs:180000}})).status,400);
});
test('dream cancellation drains a late model answer and never retries a quality failure',async t=>{
  let release;let calls=0;const held=new Promise(r=>release=r);
  const g=await gateway(t,{fetchImpl:async()=>{calls++;await held;return new Response(JSON.stringify({choices:[{finish_reason:'stop',message:{content:text}}]}));}});
  const body={context:{version:'atlas-dream-context-v1',language:'tr',text:'Sentetik'},promptVersion:dreamPrompt.version,modelAlias:'atlas',generationLimits:{maxAttempts:1,maxDurationMs:180000}};
  const job=await(await g.request('/jobs','POST',body)).json();await g.request(`/jobs/${job.jobId}`,'DELETE');release();
  const result=await(await g.request(`/jobs/${job.jobId}`)).json();assert.equal(result.state,'cancelled');assert.equal(result.result,null);assert.equal(calls,1);
  const bad=await gateway(t,{fetchImpl:async()=>new Response(JSON.stringify({choices:[{finish_reason:'stop',message:{content:'<think>private'}}]}))});
  const b=await(await bad.request('/jobs','POST',body)).json();
  let status;
  for(let i=0;i<100;i++){status=await(await bad.request(`/jobs/${b.jobId}`)).json();if(status.state==='failed')break;await new Promise(r=>setTimeout(r,10));}
  assert.equal(status.state,'failed');assert.equal(status.diagnostics.attempts,1);
});
test('12 immutable signs are shared by users, workers and process restart, GET produces zero',async t=>{
  const dir=await directory(t);const now=()=>new Date('2026-11-13T08:00:00Z');let calls=0;
  const generate=async sign=>{calls++;return `${sign} ${text}`;};
  await publishHoroscopes({directory:dir,generate,now});assert.equal(calls,12);
  await publishHoroscopes({directory:dir,generate,now});assert.equal(calls,12);
  assert.equal((await readHoroscope(dir,'aries',{now})).text,`aries ${text}`.trim());
  const g=await gateway(t,{horoscopeDirectory:dir,horoscopeNow:now});
  const first=await(await g.request('/horoscopes/aries')).json();
  const results=await Promise.all(Array.from({length:60},async(_,i)=>
    (await g.request('/horoscopes/aries','GET',undefined,i%2===0)).json()));
  for(const result of results)assert.deepEqual(result,first);
  assert.equal(g.calls(),0);
  const reopened=JSON.parse(await readFile(join(dir,'2026-11-13.json'),'utf8'));assert.equal(Object.keys(reopened.signs).length,12);
});
test('concurrent publishers cannot double-generate, partial day is never published',async t=>{
  const dir=await directory(t);const now=()=>new Date('2026-11-13T08:00:00Z');let release;let started;
  const ready=new Promise(r=>started=r),wait=new Promise(r=>release=r);let calls=0;
  const active=publishHoroscopes({directory:dir,now,generate:async()=>{calls++;started();await wait;return text;}});
  await ready;
  await assert.rejects(publishHoroscopes({directory:dir,now,generate:async()=>{throw new Error('must not generate');}}),{code:'EEXIST'});
  await assert.rejects(readHoroscope(dir,'aries',{now}));release();await active;assert.equal(calls,12);
});
test('uncertain paid attempt is durable, no silent resubmission or stale yesterday',async t=>{
  const dir=await directory(t);let clock=new Date('2026-11-13T20:59:59Z');const now=()=>clock;let calls=0;
  const generate=async()=>{calls++;throw new Error('synthetic disconnect');};
  await assert.rejects(publishHoroscopes({directory:dir,generate,now}));
  await assert.rejects(publishHoroscopes({directory:dir,generate,now}),/uncertain_attempt/);assert.equal(calls,1);
  await assert.rejects(readHoroscope(dir,'aries',{now}));
  await writeFile(join(dir,'2026-11-13.json'),JSON.stringify({version:1,day:'2026-11-13',timeZone:'Europe/Istanbul',signs:Object.fromEntries(signs.map(s=>[s,text]))}));
  assert.equal(publicationDay(clock),'2026-11-13');clock=new Date('2026-11-13T21:00:00Z');assert.equal(publicationDay(clock),'2026-11-14');
  await assert.rejects(readHoroscope(dir,'aries',{now}));
});
test('publication crossing midnight is not labelled as the new day',async t=>{
  const dir=await directory(t);let clock=new Date('2026-11-13T20:59:59Z');let calls=0;
  await assert.rejects(publishHoroscopes({directory:dir,now:()=>clock,generate:async()=>{calls++;clock=new Date('2026-11-13T21:00:00Z');return text;}}),/publication_day_changed/);
  assert.equal(calls,1);await assert.rejects(readHoroscope(dir,'aries',{now:()=>clock}));
});

test('old publication is retained during failure and removed only after all 12 signs are visible',async t=>{
  const dir=await directory(t);let clock=new Date('2026-11-13T08:00:00Z');const now=()=>clock;
  await publishHoroscopes({directory:dir,now,generate:async()=>text});
  await writeFile(join(dir,'local-notes.txt'),'keep');
  clock=new Date('2026-11-14T08:00:00Z');
  const progress=[];
  let calls=0;
  const args={directory:dir,now,onProgress:event=>progress.push(event)};
  await assert.rejects(publishHoroscopes({...args,generate:async()=>{
    if(++calls===2)throw new Error('synthetic disconnect');
    return text;
  }}));
  assert.equal(progress.at(-1).completed,1);
  assert.ok((await readdir(dir)).includes('2026-11-13.json'));
  await assert.rejects(readHoroscope(dir,'aries',{now}));
  await assert.rejects(publishHoroscopes({...args,generate:async()=>{calls++;return text;}}),/uncertain_attempt/);
  assert.equal(calls,2);
  clock=new Date('2026-11-15T08:00:00Z');
  await publishHoroscopes({...args,generate:async()=>text});
  assert.deepEqual((await readdir(dir)).sort(),['2026-11-15.json','local-notes.txt']);
  assert.equal(progress.at(-1).status,'published');
  assert.equal(progress.at(-1).completed,12);
});

test('daily publisher uses dedicated Moonshot configuration and sends only date and sign',async()=>{
  const generation=async(endpoint,request)=>{
    assert.equal(endpoint,'https://api.moonshot.ai/v1/chat/completions');
    assert.equal(request.redirect,'error');
    assert.equal(request.headers.Authorization,'Bearer synthetic');
    const body=JSON.parse(request.body);
    assert.equal(body.model,'kimi-k2.6');
    assert.deepEqual(body.thinking,{type:'disabled'});
    assert.equal(body.temperature,0.6);
    assert.equal(body.max_tokens,700);
    assert.equal(body.messages[1].content,'2026-11-18 · Terazi');
    return Response.json({choices:[{finish_reason:'stop',message:{content:text}}]});
  };
  const config={horoscopes:{directory:'private',model:{
    baseUrl:'https://api.moonshot.ai/v1/',model:'kimi-k2.6',noThink:true,apiKey:'synthetic',
  }}};
  assert.equal(await createHoroscopeGenerator(config,generation)('libra','2026-11-18'),text);
  const legacy={horoscopes:{directory:'private',modelAlias:'atlas'},models:{atlas:{
    baseUrl:'http://127.0.0.1:1234/v1',model:'synthetic',noThink:true,
  }}};
  await assert.rejects(createHoroscopeGenerator(legacy,async(endpoint,request)=>{
    assert.equal(endpoint,'http://127.0.0.1:1234/v1/chat/completions');
    const body=JSON.parse(request.body);
    assert.equal(body.thinking,undefined);
    assert.match(body.messages[1].content,/\/no_think$/);
    return new Response('',{status:429});
  })('libra','2026-11-18'),/upstream_http_429/);
});
