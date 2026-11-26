import http from 'node:http';
import { dirname, join } from 'node:path';
import { reportStore } from './reports.mjs';
import { readFileSync } from 'node:fs';
import { createHash, randomUUID } from 'node:crypto';
import { pathToFileURL } from 'node:url';
import { exact, validateContext, messages, qualityError, qualityWarnings, exampleRepetitionError, prompt, promptHash, shortFortuneContextVersion, shortFortunePrompt, shortFortunePromptHash } from './contract.mjs';
import { tarotContextVersion, tarotPrompt, tarotPromptHash, validateTarotContext, tarotMessages, tarotQualityError } from './tarot-contract.mjs';

import { dreamContextVersion, dreamPrompt, dreamPromptHash, validateDreamContext, dreamMessages, dreamQualityError } from './dream-contract.mjs';
import { readHoroscope } from './horoscopes.mjs';

const hash = value => createHash('sha256').update(value).digest('hex');
export function createGateway({config, tokens, fetchImpl = fetch, runtimeMs = 180000, queueMs = 1800000, retentionMs = 1800000, saveReport = null, horoscopeDirectory = null, horoscopeNow = () => new Date(), archive = null, testCallLimit = Infinity}) {
  if (testCallLimit !== Infinity && (!Number.isSafeInteger(testCallLimit) || testCallLimit < 0)) {
    throw new RangeError('Invalid test call limit');
  }
  const jobs = new Map(), dedupe = new Map();
  const pendingReservations = new Map();
  const instance = randomUUID();
  const reportCounts = new Map();
  let active = null, stopping = false, stalled = false;
  let remainingTestCalls = testCallLimit;
  const models = () => config().models;
  function unavailableReason() {
    if (stalled) return 'upstream_state_unknown';
    if (remainingTestCalls > 0) return null;
    return testCallLimit === 0 ? 'verification_only' : 'test_budget_exhausted';
  }
  function reserveCall(job) {
    remainingTestCalls--;
    job.callReserved = true;
  }
  function releaseUnusedCall(job) {
    if (job.callReserved) {
      remainingTestCalls++;
      job.callReserved = false;
    }
  }
  function persist(job) {
    if (!job.archived || job.saving || job.saved) return;
    job.saving = archive.finish(job).then(() => { job.saved = true; })
      .catch(() => {}).finally(() => { job.saving = null; });
  }
  function end(job, state, error) {
    if (['completed','failed','cancelled'].includes(job.state)) return;
    releaseUnusedCall(job);
    job.state = state; job.error = error; job.endedAt = Date.now();
    persist(job);
    job.diagnostics={code:error??state,stage:job.phase??"queued",attempts:job.attempts??0,durationMs:(job.productionMs??0)+(job.startedAt ? Date.now()-job.startedAt : 0),...(job.qualityReason ? {reason:job.qualityReason} : {})};
  }
  async function pump() {
    if (active || stopping || stalled) return;
    const job = [...jobs.values()].find(j => j.state === 'queued');
    if (!job) return;
    if (Date.now()-job.createdAt > queueMs) { end(job,'failed','queue_timeout'); queueMicrotask(pump); return; }
    active = job; job.state = 'running'; job.startedAt = Date.now();
    const remainingMs=Math.min(runtimeMs,job.maxDurationMs??runtimeMs)-(job.productionMs??0);
    if(remainingMs<=0) { end(job,'failed','generation_timeout'); active=null; queueMicrotask(pump); return; }
    // Do not abort fetch and assume that the GPU has stopped. Retain this slot
    // until the upstream response drains; a network error pauses the worker.
    const deadline = setTimeout(() => end(job,'failed','generation_timeout'), remainingMs);
    try {
      let lastError = job.repairReason??null;
      const attemptLimit=job.maxAttempts??2;
      for (let attempt=job.attempts??0; attempt<attemptLimit && job.state === 'running'; attempt++) {
        if (!job.callReserved) {
          // Automatic quality repair needs a new provider call.
          const reason = unavailableReason();
          if (reason) { end(job, 'failed', reason); break; }
          reserveCall(job);
        }
        job.callReserved = false;
        job.attempts=attempt+1; job.phase=attempt===0?'generating':'repairing';
        const isTarot = job.context.version === tarotContextVersion;
        const isDream = job.context.version === dreamContextVersion;
        const isShort = job.context.version === shortFortuneContextVersion;
        const selectedPrompt = isDream ? dreamPrompt : isTarot ? tarotPrompt : isShort ? shortFortunePrompt : prompt;
        const selectedHash = isDream ? dreamPromptHash : isTarot ? tarotPromptHash : isShort ? shortFortunePromptHash : promptHash;
        const base = job.model.baseUrl.replace(/\/$/,'');
        const upstream = new URL(base+'/chat/completions');
        const kimiInstant = isShort && job.model.noThink &&
          job.model.model === 'kimi-k3.1-pro' && base === 'https://api.moonshot.ai/v1';
        const response = await fetchImpl(upstream, {
          method:'POST', redirect:'error',
          headers:{'Content-Type':'application/json', ...(job.model.apiKey ? {Authorization:`Bearer ${job.model.apiKey}`} : {})},
          body:JSON.stringify({model:job.model.model, messages:isDream ? dreamMessages(job.context,job.model.noThink) : isTarot ? tarotMessages(job.context,job.model.noThink) : messages(job.context,job.model.noThink && !kimiInstant,attempt===1,lastError,job.previousReply), stream:false, ...(kimiInstant ? {thinking:{type:'disabled'}} : {}), temperature:selectedPrompt.temperature,max_tokens:selectedPrompt.maxTokens}),
        });
        const raw = await response.text();
        if (job.state !== 'running') break;
        if (!response.ok) { end(job,'failed','upstream_unavailable'); break; }
        if (raw.length > 256000) { end(job,'failed','invalid_response'); break; }
        let data;
        try { data = JSON.parse(raw); } catch { end(job,'failed','invalid_response'); break; }
        const choice = data.choices?.[0];
        const text = choice?.message?.content;
        job.previousReply=typeof text==='string'?text.slice(0,12000):null;
        const error = isDream ? dreamQualityError(text,choice?.finish_reason) : isTarot ? tarotQualityError(text,choice?.finish_reason,job.context) : qualityError(text,choice?.finish_reason,job.context,false) ?? exampleRepetitionError(text,job.context);
        lastError = error; job.qualityReason=error;
        if (!error) {
          job.result = {qualityWarnings:(isTarot||isDream)?[]:qualityWarnings(text,job.context),diagnostics:{code:"completed",stage:job.phase,attempts:attempt+1,durationMs:(job.productionMs??0)+Date.now()-job.startedAt},text:text.trim(),model:job.model.model,modelAlias:job.alias,promptVersion:selectedPrompt.version,promptHash:selectedHash,temperature:selectedPrompt.temperature,maxTokens:selectedPrompt.maxTokens,noThink:!!job.model.noThink,durationMs:(job.productionMs??0)+Date.now()-job.startedAt,attempts:attempt+1,reasoningTokens:data.usage?.completion_tokens_details?.reasoning_tokens??null,reasoningReturned:!!choice?.message?.reasoning_content};
          end(job,'completed');
        } else if (attempt + 1 >= attemptLimit) end(job,'failed','quality_rejected');
      }
    } catch {
      // An interrupted socket is not proof that a remote generation stopped.
      stalled = true; end(job,'failed','upstream_state_unknown');
      for (const pending of jobs.values()) if (pending.state === 'queued') end(pending,'failed','upstream_state_unknown');
    } finally {
      job.productionMs=(job.productionMs??0)+Date.now()-job.startedAt;
      clearTimeout(deadline); active = null; queueMicrotask(pump);
    }
  }
  const maintenance = setInterval(() => {
    for (const [id,j] of jobs) {
      if (j.state === 'queued' && Date.now()-j.createdAt > queueMs) end(j,'failed','queue_timeout');
      if (j.endedAt && j.archived && !j.saved) { persist(j); continue; }
      if (j !== active && j.endedAt && Date.now()-j.endedAt > retentionMs) { jobs.delete(id); dedupe.delete(j.key); }
    }
    void pump();
  },1000).unref();
  const reply = (res, status, data, extra={}) => { res.writeHead(status, {'Content-Type':'application/json; charset=utf-8','Cache-Control':'no-store',...extra}); res.end(JSON.stringify(data)); };
  const server = http.createServer(async (req,res) => {
    try {
      const token = req.headers.authorization?.match(/^Bearer ([A-Za-z0-9_-]{32,128})$/)?.[1];
      let owner = token ? tokens().find(t => !t.revoked && t.hash === hash(token))?.id : null;
      if (!owner) return reply(res,401,{error:'unauthorized'});
      const url = new URL(req.url,'http://localhost');
      const route = url.pathname;
      const guest = req.headers['x-atlas-guest'];
      if (archive && route.startsWith('/api/ai/v1/jobs')) {
        let user;
        try { user = await archive.owner(guest); } catch { }
        if (!user) return reply(res,401,{error:'guest_required'});
        owner += ':' + user;
      }
      if (req.method === 'GET' && route === '/api/ai/v1/capabilities') {
        const reason = unavailableReason();
        return reply(res,200,{apiVersion:1,reportVersion:saveReport?1:null,contextVersions:['atlas-fortune-context-v1','atlas-fortune-context-v2','atlas-fortune-context-v3','atlas-fortune-context-v4',shortFortuneContextVersion,tarotContextVersion,dreamContextVersion],dream:{promptVersion:dreamPrompt.version,promptHash:dreamPromptHash},shortFortune:{promptVersion:shortFortunePrompt.version,promptHash:shortFortunePromptHash},tarot:{promptVersion:tarotPrompt.version,promptHash:tarotPromptHash},clientRepetitionRepair:true,serverInstanceId:instance,promptVersion:prompt.version,promptHash,models:Object.keys(models()),available:reason === null,...(reason && {unavailableReason:reason}),capacity:10});
      }
      const horoscopeSign = route.match(/^\/api\/ai\/v1\/horoscopes\/([a-z]+)$/)?.[1];
      if(req.method === 'GET' && horoscopeSign) {
        if(!horoscopeDirectory) return reply(res,503,{error:'horoscopes_not_configured'});
        try { return reply(res,200,await readHoroscope(horoscopeDirectory,horoscopeSign,{now:horoscopeNow})); }
        catch { return reply(res,503,{error:'today_horoscope_unavailable'}); }
      }
      if (req.method === 'POST' && route === '/api/ai/v1/reports') {
        if (!saveReport) return reply(res,503,{error:'reporting_unavailable'});
        const window = reportCounts.get(owner);
        const current = window && Date.now()-window.at < 3600000 ? window : {at:Date.now(),count:0};
        if (current.count >= 30) return reply(res,429,{error:'report_limit'});
        current.count++; reportCounts.set(owner,current);
        const chunks=[]; let size=0;
        for await (const chunk of req) { size+=chunk.length; if(size>65536) return reply(res,413,{error:'too_large'}); chunks.push(chunk); }
        try {
          const body=JSON.parse(Buffer.concat(chunks).toString('utf8'));
          await saveReport(owner,body);
          return reply(res,201,{version:1,status:'received',reportId:body.id});
        } catch (error) {
          return reply(res,['invalid_report','report_conflict'].includes(error.message)?400:503,{error:'report_not_saved'});
        }
      }
      if (req.method === 'POST' && route === '/api/ai/v1/jobs') {
        const chunks=[]; let size=0;
        for await (const chunk of req) { size+=chunk.length; if(size>32768) return reply(res,413,{error:'too_large'}); chunks.push(chunk); }
        let body;
        try {
          body=JSON.parse(Buffer.concat(chunks).toString('utf8'));
          exact(body,['context','modelAlias','promptVersion',...(Object.hasOwn(body,'generationLimits')?['generationLimits']:[])]);
          if (body.context?.version === dreamContextVersion) validateDreamContext(body.context); else if (body.context?.version === tarotContextVersion) validateTarotContext(body.context); else validateContext(body.context);
          if(Object.hasOwn(body,'generationLimits')) {
            exact(body.generationLimits,['maxAttempts','maxDurationMs']);
            const limits=body.generationLimits;
            if(!Number.isSafeInteger(limits.maxAttempts)||limits.maxAttempts<1||limits.maxAttempts>2||!Number.isSafeInteger(limits.maxDurationMs)||limits.maxDurationMs<1||limits.maxDurationMs>180000) throw new Error();
          }
          const expectedPrompt = body.context.version === dreamContextVersion ? dreamPrompt : body.context.version === tarotContextVersion ? tarotPrompt :
            body.context.version === shortFortuneContextVersion ? shortFortunePrompt : prompt;
          if(body.promptVersion !== expectedPrompt.version) throw new Error();
          if([tarotContextVersion,dreamContextVersion].includes(body.context.version) && body.generationLimits?.maxAttempts !== 1) throw new Error();
        } catch { return reply(res,400,{error:'invalid_context_or_version'}); }
        const idempotency = req.headers['idempotency-key'];
        if(typeof idempotency!=='string' || !/^[a-zA-Z0-9-]{16,80}$/.test(idempotency)) return reply(res,400,{error:'idempotency_required'});
        if (archive && (![shortFortuneContextVersion,tarotContextVersion].includes(body.context.version) ||
            !/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(idempotency))) {
          return reply(res,400,{error:'invalid_coffee_request'});
        }
        const key = owner+':'+idempotency, digest=hash(JSON.stringify(archive ?
          [body.context,body.modelAlias,body.promptVersion] : body));
        const existing=dedupe.get(key);
        if(existing) return existing.digest === digest ? reply(res,202,{jobId:existing.id,serverInstanceId:instance,pollAfterMs:3000}) : reply(res,409,{error:'idempotency_conflict'});
        const pending = pendingReservations.get(key);
        if (pending) {
          if (pending.digest !== digest) return reply(res,409,{error:'idempotency_conflict'});
          return reply(res,202,{jobId:await pending.reservation,serverInstanceId:instance,pollAfterMs:3000});
        }
        const reason = unavailableReason();
        if (reason) {
          // A replay can recover an archived job after a restart without reserving a new one.
          const stored = await archive?.findRequest?.(guest, idempotency);
          if (stored) {
            if (stored.request_hash !== digest) return reply(res,409,{error:'idempotency_conflict'});
            return reply(res,202,{jobId:stored.job_id,serverInstanceId:instance,pollAfterMs:3000});
          }
          return reply(res,503,{error:reason});
        }
        const availableModels=models();
        const model=typeof body.modelAlias==='string' && Object.hasOwn(availableModels,body.modelAlias) ? availableModels[body.modelAlias] : null;
        if(!model) return reply(res,400,{error:'unknown_model'});
        const open=[...jobs.values()].filter(j=>j.state==='queued'||j.state==='running'||j===active);
        if(open.length>=10 || open.some(j=>j.owner===owner)) return reply(res,429,{error:'busy'},{'Retry-After':'5'});
        const id=randomUUID();
        const job={id,key,owner,digest,context:body.context,alias:body.modelAlias,model:{...model},state:'queued',createdAt:Date.now(),maxAttempts:body.generationLimits?.maxAttempts??2,maxDurationMs:body.generationLimits?.maxDurationMs??runtimeMs};
        // Claim the first call before the async wallet reservation. Other guests
        // cannot reserve a reading against the same last test call.
        reserveCall(job);
        if (archive) {
          const feature=body.context.version===tarotContextVersion?(body.context.spread==='three'?'tarot':'daily'):'coffee';
          try {
            const reservation = archive.reserve(guest,idempotency,id,digest,feature,req.headers['x-atlas-stone']==='1');
            pendingReservations.set(key, {digest, reservation});
            const assigned = await reservation;
            if (assigned !== id) {
              releaseUnusedCall(job);
              return reply(res,202,{jobId:assigned,serverInstanceId:instance,pollAfterMs:3000});
            }
          } catch (error) {
            releaseUnusedCall(job);
            throw error;
          } finally {
            pendingReservations.delete(key);
          }
        }
        job.archived = Boolean(archive);
        jobs.set(id,job); dedupe.set(key,job);
        reply(res,202,{jobId:id,serverInstanceId:instance,pollAfterMs:3000}); void pump(); return;
      }
      const id=route.match(/^\/api\/ai\/v1\/jobs\/([a-f0-9-]{36})$/)?.[1];
      const job=id?jobs.get(id):null;
      if ((!job || job.owner !== owner) && archive && id && req.method === 'GET') {
        const stored = await archive.status(guest,id);
        if (stored) {
          const expired = stored.state === 'queued' &&
            Date.now() - Date.parse(stored.created_at) > queueMs + runtimeMs;
          return reply(res,200,{jobId:id,serverInstanceId:instance,
            state:expired ? 'failed' : stored.state, result:stored.answer,
            diagnostics:{code:expired ? 'server_restarted' : stored.state}});
        }
      }
      if(!job || job.owner!==owner) return reply(res,404,{error:'not_found'});
      if(req.method==='POST') {
        const chunks=[]; let size=0;
        for await(const chunk of req) { size+=chunk.length; if(size>128) return reply(res,413,{error:'too_large'}); chunks.push(chunk); }
        try { const body=JSON.parse(Buffer.concat(chunks).toString('utf8')); exact(body,['reason']); if(body.reason!=='repetition') throw new Error(); }
        catch { return reply(res,400,{error:'invalid_repair'}); }
        if(job.repairRequested) return reply(res,202,{jobId:job.id,serverInstanceId:instance});
        if(job.state!=='completed' || job.attempts!==1 || job.attempts >= (job.maxAttempts??2) || job===active) return reply(res,409,{error:'repair_unavailable'});
        if (job.reopening) return reply(res,409,{error:'repair_in_progress'});
        const reason = unavailableReason();
        if (reason && !stalled) return reply(res,503,{error:reason});
        const open=[...jobs.values()].filter(j=>j.state==='queued'||j.state==='running'||j===active);
        if(stalled || open.length>=10 || open.some(j=>j.owner===owner)) return reply(res,429,{error:'busy'});
        reserveCall(job);
        if (job.archived) {
          job.reopening = true;
          try {
            await job.saving;
            await archive.reopen(job.id);
            job.saved = false;
          } catch (error) {
            releaseUnusedCall(job);
            throw error;
          } finally { job.reopening = false; }
        }
        job.repairRequested=true; job.repairReason='repetition'; job.result=null; job.endedAt=null; job.state='queued';
        reply(res,202,{jobId:job.id,serverInstanceId:instance}); void pump(); return;
      }
      if(req.method==='DELETE') { end(job,'cancelled'); return reply(res,200,{state:job.state}); }
      if(req.method==='GET') {
        if (job.archived && job.endedAt && !job.saved) {
          persist(job); await job.saving;
          if (!job.saved) return reply(res,503,{error:'archive_unavailable'});
        }
        const queue=[...jobs.values()].filter(j=>j.state==='queued');
        return reply(res,200,{jobId:job.id,serverInstanceId:instance,state:job.state,phase:job.phase??null,queuePosition:job.state==='queued'?queue.indexOf(job)+1:0,result:job.result??null,error:job.error??null,diagnostics:job.diagnostics??null});
      }
      reply(res,405,{error:'method_not_allowed'});
    } catch { if(!res.headersSent) reply(res,500,{error:'service_error'}); else res.end(); }
  });
  server.requestTimeout=15000; server.headersTimeout=10000;
  server.on('close',()=>{stopping=true;clearInterval(maintenance);});
  return server;
}
if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const filename=process.env.ATLAS_AI_CONFIG;
  if(!filename) throw new Error('Set ATLAS_AI_CONFIG to the private configuration file.');
  const load=()=>JSON.parse(readFileSync(filename,'utf8'));
  const initial=load();
  for(const model of Object.values(initial.models)) {
    const u=new URL(model.baseUrl);
    if(u.protocol!=='https:' && !(u.protocol==='http:' && ['localhost','127.0.0.1','[::1]'].includes(u.hostname))) throw new Error('Upstream must be loopback HTTP or HTTPS.');
  }
  const server=createGateway({config:load,tokens:()=>load().testers,saveReport:reportStore(join(dirname(filename),'content-reports')),horoscopeDirectory:initial.horoscopes?.directory??null});
  server.listen(initial.port??8787,'127.0.0.1',()=>console.log('Atlas AI gateway listening on loopback. No request contents are logged.'));
}
