import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {randomUUID} from 'node:crypto';
import {stripTypeScriptTypes} from 'node:module';
import vm from 'node:vm';
import * as contract from '../../atlas_ai_gateway/contract.mjs';

// Isolate the hosted handler from network access while exercising its actual background work.
test('one generation, durable result before FCM, owner reads and exact replay',async()=>{
 const who=randomUUID(),job=randomUUID(),requested=randomUUID(),events=[];
 let handler,work,saved=null,remaining=1;
 const token='synthetic_device_registration_token';
 const key='fixture-only';
 class SignJWT {setProtectedHeader(){return this} setIssuer(){return this} setAudience(){return this}
   setIssuedAt(){return this} setExpirationTime(){return this} async sign(){return 'fixture'}}
 const mockFetch=async(url,options={})=>{
   const path=new URL(url).pathname,body=options.body && typeof options.body==='string'?JSON.parse(options.body):{};
   const ok=v=>Response.json(v);
   if(path==='/auth/v1/user') return ok({id:who});
   if(path.endsWith('/atlas_mobile_remaining')) return ok(remaining);
   if(path.endsWith('/atlas_mobile_setting')) return ok(body.setting==='atlas_mobile_kimi'?key:null);
   if(path.endsWith('/atlas_mobile_claim')){
     assert.equal(body.who,who); assert.equal(body.device,token);assert.equal(body.requested,requested);
     const fresh=remaining===1;remaining=0;return ok({job,new:fresh});
   }
   if(path.endsWith('/chat/completions')){
     events.push('provider');assert.equal(options.headers.Authorization,'Bearer '+key);
     assert.equal(body.model,'kimi-k3.1-pro');assert.equal(body.thinking.type,'disabled');
     assert.equal(body.max_tokens,contract.shortFortunePrompt.maxTokens);
     return ok({choices:[{finish_reason:'stop',message:{content:Array(75).fill('gündelik').join(' ')+' Eşinle.'}}]});
   }
   if(path.endsWith('/atlas_mobile_finish')){
     assert.equal(body.outcome,'completed');assert.equal(body.payload.promptHash,contract.shortFortunePromptHash);
     saved=body.payload;events.push('saved');return ok(true);
   }
   if(path.endsWith('/atlas_mobile_notify')) return ok(body.delivered?null:token);
   if(path==='/token') return ok({access_token:'fake'});
   if(path.endsWith('/messages:send')){
     events.push('push');assert.equal(body.message.data.jobId,job);
     assert.equal(body.message.token,token);assert.equal(body.message.notification.title,'Falın hazır');
     assert.ok(!JSON.stringify(body.message).includes(saved.text));return ok({name:'simulated'});
   }
   if(path==='/rest/v1/coffee_requests') return ok([{state:'completed',answer:saved}]);
   assert.fail('Unexpected fixture request '+path);
 };
 const source=readFileSync(new URL('../functions/atlas-coffee/index.ts',import.meta.url),'utf8')
   .replace(/^import[\s\S]*?from "\.\/coffee-contract\.mjs";/,'');
 const globals={URL,Request,Response,URLSearchParams,AbortSignal,crypto:globalThis.crypto,TextEncoder,setTimeout,
   ...contract,prompt:contract.shortFortunePrompt,hash:contract.shortFortunePromptHash,version:contract.shortFortuneContextVersion,
   fetch:mockFetch,SignJWT,importPKCS8:async()=>({}),Deno:{serve:fn=>{handler=fn},env:{get:k=>({
     SUPABASE_URL:'https://db.example',SUPABASE_SERVICE_ROLE_KEY:'service',SUPABASE_ANON_KEY:'anon',
     ATLAS_FCM_SERVICE_ACCOUNT:JSON.stringify({project_id:'fixture',client_email:'fixture',private_key:'fixture'})
   })[k]}},EdgeRuntime:{waitUntil:p=>{work=p}}};
 vm.runInNewContext(stripTypeScriptTypes(source),globals);
 const fixture=JSON.parse(readFileSync(new URL('../../atlas_ai_gateway/test/fixtures/fortune-v4-cases.json',import.meta.url)));
 const context={...fixture.context,version:contract.shortFortuneContextVersion,readingFocus:'love',
   creativeSymbol:{catalogVersion:'atlas-creative-symbols-v1',origin:'creativeSelectionNotVisualDetection',symbolId:'bird',symbolName:'Kuş'},
   personalization:{age:37,maritalStatus:'married'}};
 const url='https://edge.example/atlas-coffee/api/ai/v1/jobs';
 const post=()=>handler(new Request(url,{method:'POST',headers:{Authorization:'Bearer guest','Idempotency-Key':requested,'X-Atlas-Device':token},
 body:JSON.stringify({modelAlias:'atlas',promptVersion:contract.shortFortunePrompt.version,context})}));
 assert.equal((await post()).status,202);await work;
 assert.deepEqual(events,['provider','saved','push']);assert.equal((await post()).status,202);
 const get=await handler(new Request(url+'/'+job,{headers:{Authorization:'Bearer guest'}}));
 assert.equal((await get.json()).result.text,saved.text);assert.equal(events.length,3);
});
