import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createHash, randomUUID } from 'node:crypto';
import { createGateway } from '../server.mjs';
import { coffeeArchive } from '../coffee-archive.mjs';
import { shortFortuneContextVersion, shortFortunePrompt } from '../contract.mjs';

const url = 'https://tvefxpmmasoirdypjckq.supabase.co';
const apikey = process.env.ATLAS_PUBLIC_KEY;
const archive = coffeeArchive(apikey, process.env.ATLAS_COFFEE_WRITER);
async function signup() {
  const r = await fetch(url+'/auth/v1/signup', {
    method:'POST', headers: {apikey, 'Content-Type':'application/json'}, body:'{}',
  });
  assert.equal(r.status,200);
  const guest = await r.json();
  assert.equal(guest.user.is_anonymous,true);
  return guest.access_token;
}
const guests = [await signup(),await signup()];
const token = randomUUID().replaceAll('-','');
const example = JSON.parse(readFileSync(new URL('../test/fixtures/fortune-v4-cases.json',import.meta.url)));
const context = {...example.context,version:shortFortuneContextVersion,readingFocus:'love',
  creativeSymbol:{catalogVersion:'atlas-creative-symbols-v1',origin:'creativeSelectionNotVisualDetection',symbolId:'bird',symbolName:'Kuş'},
  personalization:{age:37,maritalStatus:'married'}};
const body = {context,modelAlias:'atlas',promptVersion:shortFortunePrompt.version};
let calls = 0;
const config = {
  archive, config:()=>({models:{atlas:{baseUrl:'https://api.moonshot.ai/v1',model:'kimi-k3.1-pro',noThink:true}}}),
  tokens:()=>[{id:'fixture',hash:createHash('sha256').update(token).digest('hex')}],
  fetchImpl:async()=> {
    calls++;
    const content = Array(74).fill('gündelik').join(' ')+' Eşinle.';
    return Response.json({choices:[{message:{content},finish_reason:'stop'}]});
  },
};
async function start() {
  const s=createGateway(config);
  await new Promise(done=>s.listen(0,'127.0.0.1',done));
  return s;
}
async function stop(s) {
  s.closeAllConnections();
  await new Promise(done=>s.close(done));
}
let gateway=await start();
async function api(guest,path,id) {
  const r=await fetch('http://127.0.0.1:'+gateway.address().port+'/api/ai/v1/'+path,{
    method:id?'POST':'GET',headers:{Authorization:'Bearer '+token,'X-Atlas-Guest':guest,
      'Content-Type':'application/json',...(id?{'Idempotency-Key':id}:{})},
    ...(id?{body:JSON.stringify(body)}:{})});
  return {status:r.status,data:await r.json()};
}
const ids=guests.map(()=>randomUUID());
const jobs=[];
try {
  for (const [i,guest] of guests.entries()) {
    const first=await api(guest,'jobs',ids[i]);
    assert.equal(first.status,202,JSON.stringify(first.data));
    const job=first.data.jobId;
    jobs.push(job);
    for(let n=0;n<15;n++) {
      const current=await api(guest,'jobs/'+job);
      if(current.data.state==='completed') break;
      assert.ok(['running','queued'].includes(current.data.state),JSON.stringify(current));
      await new Promise(resolve=>setTimeout(resolve,250));
    }
    assert.equal((await archive.status(guest,job)).state,'completed');
  }
  for (const [i,guest] of guests.entries()) {
    const foreign=jobs[1-i];
    assert.equal(await archive.status(guest,foreign),undefined);
    assert.equal((await api(guest,'jobs/'+foreign)).status,404);
  }
  // Exercise the existing client-requested repair with the in-memory fixture provider.
  const repair = await fetch('http://127.0.0.1:'+gateway.address().port+'/api/ai/v1/jobs/'+jobs[0], {
    method:'POST', headers:{Authorization:'Bearer '+token,'X-Atlas-Guest':guests[0],'Content-Type':'application/json'},
    body:JSON.stringify({reason:'repetition'}),
  });
  assert.equal(repair.status,202);
  for(let n=0;n<15;n++) {
    const row=await archive.status(guests[0],jobs[0]);
    if(row.state==='completed' && row.answer.attempts===2) break;
    await new Promise(resolve=>setTimeout(resolve,250));
  }
  assert.equal((await archive.status(guests[0],jobs[0])).answer.attempts,2);
  await stop(gateway); gateway=await start();
  for (const [i,guest] of guests.entries()) {
    const repeat=await api(guest,'jobs',ids[i]);
    assert.equal(repeat.data.jobId,jobs[i]);
    assert.equal((await api(guest,'jobs/'+jobs[i])).data.state,'completed');
    assert.equal((await api(guest,'jobs/'+jobs[1-i])).status,404);
  }
  assert.equal(calls,3);
  console.log('Mutual isolation, repair and durable replay passed. Two initial fixture responses, one explicit fixture repair, zero provider calls.');
} finally { await stop(gateway); }
