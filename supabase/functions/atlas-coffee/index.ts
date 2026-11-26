import { SignJWT, importPKCS8 } from "npm:jose@6.1.3";
import { validateContext, messages, qualityError, qualityWarnings, exampleRepetitionError,
 shortFortunePrompt as prompt, shortFortunePromptHash as hash, shortFortuneContextVersion as version } from "./coffee-contract.mjs";

const base = Deno.env.get("SUPABASE_URL")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
const instance = "atlas-mobile-v24";
const model = "kimi-k3.1-pro";
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const headers = (key:string, bearer=key) => ({apikey:key,Authorization:"Bearer "+bearer,"Content-Type":"application/json"});
const reply = (status:number,data:unknown) => Response.json(data,{status,headers:{"Cache-Control":"no-store"}});
async function rpc(name:string, params:object) {
 const r=await fetch(base+"/rest/v1/rpc/atlas_mobile_"+name,{method:"POST",headers:headers(service),body:JSON.stringify(params)});
 if(!r.ok) throw Error((await r.json()).message ?? "storage_unavailable");
 return await r.json();
}
async function setting(name:string) {return await rpc("setting",{setting:"atlas_mobile_"+name});}
async function deliver(job:string) {
 const raw=Deno.env.get("ATLAS_FCM_SERVICE_ACCOUNT") || await setting("fcm");
 if(!raw) return;
 const account=JSON.parse(raw);
 for(let attempt=0;attempt<2;attempt++) {
  const device=await rpc("notify",{job});
  if(!device) return;
  try {
   const endpoint="https://oauth2.googleapis.com/token";
   const jwt=await new SignJWT({scope:"https://www.googleapis.com/auth/firebase.messaging"})
    .setProtectedHeader({alg:"RS256"}).setIssuer(account.client_email).setAudience(endpoint).setIssuedAt().setExpirationTime("5m")
    .sign(await importPKCS8(account.private_key,"RS256"));
   const auth=await fetch(endpoint,{method:"POST",body:new URLSearchParams({grant_type:"urn:ietf:params:oauth:grant-type:jwt-bearer",assertion:jwt})});
   if(!auth.ok) throw Error("fcm_auth");
   const response=await fetch("https://fcm.googleapis.com/v1/projects/"+encodeURIComponent(account.project_id)+"/messages:send",{
    method:"POST",headers:{Authorization:"Bearer "+(await auth.json()).access_token,"Content-Type":"application/json"},
    body:JSON.stringify({message:{token:device,notification:{title:"Falın hazır",body:"Kahve falını açmak için dokun."},
     data:{jobId:job},android:{priority:"HIGH",notification:{tag:job}}}})});
   if(!response.ok) throw Error("fcm_delivery");
   await rpc("notify",{job,delivered:true}); return;
  } catch { if(!attempt) await new Promise(done=>setTimeout(done,31000)); }
 }
}
async function repeated(text:string, hashes:string[]) {
 const normalize=(s:string)=>s.toLowerCase().replaceAll("ı","i").replace(/[^a-zçğöşü0-9\s]/gu,"").replace(/\s+/gu," ").trim();
 const sentences=text.split(/[.!?\n]+/u).map(normalize).filter(s=>s.split(" ").length>=8);
 if(new Set(sentences).size!==sentences.length) return true;
 const opening=normalize(text).split(" ").slice(0,10);
 const markers=sentences.map(s=>"line:"+s);
 if(opening.length===10) markers.push("open:"+opening.join(" "));
 const prior=new Set(hashes);
 for(const marker of markers) {
  const digest=await crypto.subtle.digest("SHA-256",new TextEncoder().encode(marker));
  if(prior.has(Array.from(new Uint8Array(digest),n=>n.toString(16).padStart(2,"0")).join(""))) return true;
 }
 return false;
}
async function generate(job:string, context:object,key:string,hashes:string[]) {
 const started=Date.now();
 let payload=null;
 try {
  const r=await fetch("https://api.moonshot.ai/v1/chat/completions",{method:"POST",redirect:"error",signal:AbortSignal.timeout(85000),
   headers:{"Content-Type":"application/json",Authorization:"Bearer "+key},
   body:JSON.stringify({model,messages:messages(context,false),stream:false,thinking:{type:"disabled"},temperature:prompt.temperature,max_tokens:prompt.maxTokens})});
  if(!r.ok) throw Error("provider");
  const data=await r.json(), choice=data.choices?.[0], text=choice?.message?.content;
  if(qualityError(text,choice?.finish_reason,context,false) || exampleRepetitionError(text,context) || await repeated(text,hashes)) throw Error("quality");
  const durationMs=Date.now()-started;
  payload={text:text.trim(),model,modelAlias:"atlas",promptVersion:prompt.version,promptHash:hash,temperature:prompt.temperature,
    maxTokens:prompt.maxTokens,noThink:true,attempts:1,durationMs,qualityWarnings:qualityWarnings(text,context),
    reasoningTokens:data.usage?.completion_tokens_details?.reasoning_tokens??null,reasoningReturned:!!choice.message.reasoning_content,
    diagnostics:{code:"completed",stage:"generating",attempts:1,durationMs}};
 } catch { /* An upstream or quality failure leaves the wallet untouched. */ }
 for(let attempt=0;attempt<3;attempt++) {
  try {
   await rpc("finish",{job,outcome:payload?"completed":"failed",payload});
   if(payload) await deliver(job);
   return;
  } catch { await new Promise(done=>setTimeout(done,500*(attempt+1))); }
 }
}
Deno.serve(async req=>{
 try {
  const token=req.headers.get("Authorization")?.match(/^Bearer (.+)$/i)?.[1];
  if(!token) return reply(401,{error:"session"});
  const auth=await fetch(base+"/auth/v1/user",{headers:headers(anon,token)});
  if(!auth.ok) return reply(401,{error:"session"});
  const who=(await auth.json()).id;
  const path=new URL(req.url).pathname.split("/atlas-coffee").pop();
  if(path==="/push-config" && req.method==="GET") {
   const raw=Deno.env.get("ATLAS_FCM_ANDROID") || await setting("android");
   const pkg=req.headers.get("X-Atlas-Package")??"";
   const known=["com.coffeeplatform.atlas_contribution_app","com.coffeeplatform.atlas_contribution_app.beta"];
   const config=raw && known.includes(pkg)?JSON.parse(raw)[pkg]:null;
   return reply(200,{android:config?{apiKey:config.apiKey,appId:config.appId,
    messagingSenderId:config.messagingSenderId,projectId:config.projectId}:null});
  }
  const remaining=await rpc("remaining",{who});
  if(path==="/api/ai/v1/capabilities" && req.method==="GET") {
   let available=remaining>0;
   const replay=req.headers.get("Idempotency-Key");
   if(!available && remaining!==null && replay && uuid.test(replay)) {
    const saved=await fetch(base+"/rest/v1/coffee_requests?select=job_id&owner_id=eq."+who+"&request_id=eq."+replay,{headers:headers(anon,token)});
    available=saved.ok && (await saved.json()).length===1;
   }
   return reply(200,{apiVersion:1,models:["atlas"],available,remaining:remaining??0,
    ...(!available?{unavailableReason:remaining===null?"test_access_required":"test_budget_exhausted"}:{}),serverInstanceId:instance,
    shortFortune:{promptVersion:prompt.version,promptHash:hash},contextVersions:[version],clientRepetitionRepair:false});
  }
  const id=path?.match(/^\/api\/ai\/v1\/jobs\/([a-f0-9-]{36})$/i)?.[1];
  if(id && uuid.test(id)) {
   const read=()=>fetch(base+"/rest/v1/coffee_requests?select=state,answer,queued_at&job_id=eq."+id,{headers:headers(anon,token)});
   const r=await read();
   if(!r.ok) throw Error("storage_unavailable");
   let row=(await r.json())[0]; if(!row) return reply(404,{error:"not_found"});
   if(req.method==="DELETE") {await rpc("finish",{job:id,outcome:"cancelled",payload:null});return reply(200,{jobId:id});}
   if(req.method!=="GET") return reply(409,{error:"test_budget_exhausted"});
   if(row.state==="queued" && Date.now()-Date.parse(row.queued_at)>150000) {
    await rpc("finish",{job:id,outcome:"failed",payload:null});
    const current=await read();
    if(!current.ok) throw Error("storage_unavailable");
    row=(await current.json())[0]; if(!row) return reply(404,{error:"not_found"});
   }
   return reply(200,{jobId:id,serverInstanceId:instance,state:row.state,result:row.answer,phase:"generating",diagnostics:{code:row.state}});
  }
  if(path!=="/api/ai/v1/jobs" || req.method!=="POST") return reply(404,{error:"not_found"});
  if(remaining===null) return reply(403,{error:"test_access_required"});
  const requested=req.headers.get("Idempotency-Key");
  if(!requested || !uuid.test(requested)) return reply(400,{error:"request_id"});
  const raw=await req.text();
  if(raw.length>96000) return reply(413,{error:"size"});
  let body;
  try { body=JSON.parse(raw); if(body.modelAlias!=="atlas" || body.promptVersion!==prompt.version || body.context.version!==version) throw Error();
    validateContext(body.context);
    if(body.repeatHashes!==undefined && (!Array.isArray(body.repeatHashes) || body.repeatHashes.length>1024 ||
      body.repeatHashes.some((v:unknown)=>typeof v!=="string" || !/^[a-f0-9]{64}$/.test(v)))) throw Error();
  } catch {return reply(400,{error:"invalid_context"});}
  const key=Deno.env.get("ATLAS_KIMI_KEY") || await setting("kimi"); if(!key) throw Error("provider_setup");
  const fingerprint=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(JSON.stringify(body.context)))),v=>v.toString(16).padStart(2,"0")).join("");
  const device=req.headers.get("X-Atlas-Device");
  if(device && !/^[A-Za-z0-9_:\-]{20,4096}$/.test(device)) return reply(400,{error:"invalid_device"});
  const claim=await rpc("claim",{who,requested,fingerprint,spend:req.headers.get("X-Atlas-Stone")==="1",device});
  if(claim.new) EdgeRuntime.waitUntil(generate(claim.job,body.context,key,body.repeatHashes??[]));
  return reply(202,{jobId:claim.job,serverInstanceId:instance,pollAfterMs:3000});
 } catch(e) {
  const code=e instanceof Error?e.message:"";
  if(["test_budget_exhausted","reading_in_progress","insufficient_stones","stone_confirmation_required","request_conflict","guest_retired"].includes(code))
   return reply(409,{error:code});
  return reply(503,{error:"service_unavailable"});
 }
});
