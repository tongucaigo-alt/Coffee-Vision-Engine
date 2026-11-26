import { importPKCS8, SignJWT } from "npm:jose@6.1.3";
import {testPlayPurchase} from "./play-verification.mjs";

const base = Deno.env.get("SUPABASE_URL")!;
const publicKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const headers = (key:string, token=key) => ({apikey:key,Authorization:"Bearer "+token,"Content-Type":"application/json"});
const hash = async (s:string) => Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(s))),x=>x.toString(16).padStart(2,"0")).join("");
const reply = (status:number,data:object) => Response.json(data,{status,headers:{"Cache-Control":"no-store"}});
async function rpc(name:string,body:object) {
  const response=await fetch(base+"/rest/v1/rpc/"+name,{method:"POST",headers:headers(service),body:JSON.stringify(body)});
  if(!response.ok) throw Error("database");
}
async function publisherToken(raw:string) {
  const account=JSON.parse(raw);
  const endpoint="https://oauth2.googleapis.com/token";
  const assertion=await new SignJWT({scope:"https://www.googleapis.com/auth/androidpublisher"})
    .setProtectedHeader({alg:"RS256"}).setIssuer(account.client_email).setAudience(endpoint)
    .setIssuedAt().setExpirationTime("5m").sign(await importPKCS8(account.private_key,"RS256"));
  const r=await fetch(endpoint,{method:"POST",body:new URLSearchParams({
    grant_type:"urn:ietf:params:oauth:grant-type:jwt-bearer",assertion})});
  if(!r.ok) throw Error("publisher");
  return (await r.json()).access_token;
}
Deno.serve(async req=>{
  if(req.method!=="POST") return reply(405,{error:"method"});
  try {
    const token=req.headers.get("Authorization")?.match(/^Bearer (.+)$/i)?.[1];
    if(!token) return reply(401,{error:"session"});
    const auth=await fetch(base+"/auth/v1/user",{headers:headers(publicKey,token)});
    if(!auth.ok) return reply(401,{error:"session"});
    const user=await auth.json();
    const data=await req.json();
    if(data.action==="prepare_merge") {
      if(!user.is_anonymous || typeof data.idToken!=="string") return reply(403,{error:"guest_required"});
      const target=await fetch(base+"/auth/v1/token?grant_type=id_token",{method:"POST",headers:headers(publicKey),
        body:JSON.stringify({provider:"google",id_token:data.idToken,...(data.nonce?{nonce:data.nonce}:{})})});
      if(!target.ok) return reply(403,{error:"google_authentication"});
      const session=await target.json();
      if(session.user.is_anonymous || session.user.id===user.id ||
        !session.user.identities?.some((i:{provider:string})=>i.provider==="google")) return reply(409,{error:"identity"});
      const ticket=crypto.randomUUID()+crypto.randomUUID();
      await rpc("atlas_issue_merge",{source_id:user.id,target_id:session.user.id,fingerprint:await hash(ticket)});
      return reply(200,{ticket,session});
    }
    if(!["play_ready","play_verify"].includes(data.action)) return reply(400,{error:"action"});
    const google=!user.is_anonymous && user.identities?.some((i:{provider:string})=>i.provider==="google");
    if(!google) return reply(403,{error:"google_required"});
    const accountId=await hash("atlas-play:"+user.id);
    const credentials=Deno.env.get("ATLAS_PLAY_SERVICE_ACCOUNT");
    const pkg=Deno.env.get("ATLAS_PLAY_PACKAGE");
    const eligible=(Deno.env.get("ATLAS_PLAY_TEST_ACCOUNTS")??"").split(",").includes(accountId);
    const ready=Boolean(credentials && pkg && eligible);
    if(data.action==="play_ready") return reply(200,{ready,accountId,package:pkg??null});
    if(!ready) return reply(403,{error:"test_store_unavailable"});
    const sku=data.sku, purchase=data.purchaseToken;
    if(!["atlas_stone_1","atlas_stone_3","atlas_stone_5"].includes(sku) || typeof purchase!=="string" || !purchase || purchase.length>5000)
      return reply(400,{error:"invalid_purchase"});
    const authHeader={Authorization:"Bearer "+await publisherToken(credentials!)};
    const path="https://androidpublisher.googleapis.com/androidpublisher/v3/applications/"+encodeURIComponent(pkg!)+
      "/purchases/products/"+encodeURIComponent(sku)+"/tokens/"+encodeURIComponent(purchase);
    const result=await fetch(path,{headers:authHeader});
    if(!result.ok) return reply(409,{error:"purchase_unverified"});
    const order=await result.json();
    if(!testPlayPurchase(order,sku,accountId)) return reply(409,{error:"not_approved_test_purchase"});
    await rpc("atlas_credit_play",{who:user.id,receipt:await hash(pkg+":"+purchase),sku,quantity:order.quantity??1});
    if(order.consumptionState!==1) {
      const consumed=await fetch(path+":consume",{method:"POST",headers:authHeader});
      if(!consumed.ok) return reply(503,{error:"retry_consumption"});
    }
    return reply(200,{credited:true});
  } catch { return reply(503,{error:"temporarily_unavailable"}); }
});
