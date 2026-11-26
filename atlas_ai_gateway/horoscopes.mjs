import { mkdir, open, readFile, readdir, rename, rm, unlink } from 'node:fs/promises';
import { join } from 'node:path';
import { randomUUID } from 'node:crypto';

export const signs=['aries','taurus','gemini','cancer','leo','virgo','libra','scorpio','sagittarius','capricorn','aquarius','pisces'];
export const signLabels=['Koç','Boğa','İkizler','Yengeç','Aslan','Başak','Terazi','Akrep','Yay','Oğlak','Kova','Balık'];
export const publicationDay=(now=new Date())=>new Intl.DateTimeFormat('en-CA',{
  timeZone:'Europe/Istanbul',year:'numeric',month:'2-digit',day:'2-digit'}).format(now);
async function atomic(file,data,beforeCommit=()=>{}) {
  const pending=`${file}.${randomUUID()}.pending`;
  const handle=await open(pending,'wx',0o600);
  try {
    try {
      await handle.writeFile(JSON.stringify(data));
      await handle.sync();
    } finally {
      await handle.close();
    }
    beforeCommit();
    await rename(pending,file);
  } catch(error) {
    await rm(pending,{force:true}).catch(()=>{});
    throw error;
  }
}
const validText=text=>typeof text==='string'&&text.trim().length>=80&&
  text.length<=12000&&!/<\/?think|```|\b(system|assistant|analysis|reasoning)\s*:/iu.test(text);

function validateDay(data,day) {
  if(data?.version!==1||data.day!==day||data.timeZone!=='Europe/Istanbul'||!data.signs||
    Object.keys(data.signs).length!==signs.length||!signs.every(sign=>validText(data.signs[sign]))) {
    throw new Error('horoscopes_unavailable');
  }
  return data;
}
export async function readHoroscope(directory,sign,{now=()=>new Date()}={}) {
  if(!signs.includes(sign))throw new Error('invalid_sign');
  const day=publicationDay(now());
  const data=validateDay(JSON.parse(await readFile(join(directory,`${day}.json`),'utf8')),day);
  return {version:1,day,timeZone:'Europe/Istanbul',sign,text:data.signs[sign]};
}

async function prunePublishedDays(directory,day) {
  for(const entry of await readdir(directory,{withFileTypes:true})) {
    if(!entry.isFile())continue;
    const dated=entry.name.match(/^(\d{4}-\d{2}-\d{2})\.(json|checkpoint\.json)$/u);
    if(dated&&(dated[1]<day||(dated[1]===day&&dated[2]==='checkpoint.json'))) {
      await rm(join(directory,entry.name),{force:true});
    }
  }
}

async function removePreviousDays(directory,day,onProgress) {
  try {
    await prunePublishedDays(directory,day);
  } catch {
    // The set is already visible. The next scheduled run can retry cleanup.
    onProgress({day,status:'cleanup_pending',completed:signs.length,reason:'cleanup_failed'});
  }
}

/** Publisher for scheduled or explicit operator use. GET never calls it.
 * Durable attempt markers prevent repeating an uncertain paid generation.
 * One worker + one durable filesystem are required; no distributed-store claim.
 */
export async function publishHoroscopes({directory,generate,now=()=>new Date(),onProgress=()=>{}}) {
  const day=publicationDay(now());
  const checkDay=()=>{
    if(publicationDay(now())!==day)throw new Error('publication_day_changed');
  };
  await mkdir(directory,{recursive:true,mode:0o700});
  const file=join(directory,`${day}.json`);
  async function existingPublication() {
    let existing;
    try { existing=validateDay(JSON.parse(await readFile(file,'utf8')),day); }
    catch(error) { if(error.code==='ENOENT')return null; throw error; }
    onProgress({day,status:'already_published',completed:signs.length});
    await removePreviousDays(directory,day,onProgress);
    return existing;
  }
  const existing=await existingPublication();
  if(existing)return existing;
  const lockFile=join(directory,`${day}.lock`);
  const lock=await open(lockFile,'wx',0o600);
  try {
    const recent=await existingPublication();
    if(recent)return recent;
    const checkpoint=join(directory,`${day}.checkpoint.json`);
    let state;
    try { state=JSON.parse(await readFile(checkpoint,'utf8')); }
    catch(error) { if(error.code!=='ENOENT')throw error; state={version:1,day,attempts:{},signs:{}}; }
    if(state.version!==1||state.day!==day||!state.attempts||!state.signs)throw new Error('invalid_checkpoint');
    let completed=signs.filter(sign=>validText(state.signs[sign])).length;
    onProgress({day,status:'publishing',completed});
    for(const sign of signs) {
      if(Object.hasOwn(state.signs,sign)) {
        if(!validText(state.signs[sign]))throw new Error('invalid_checkpoint');
        continue;
      }
      if(state.attempts[sign])throw new Error('uncertain_attempt_requires_operator_review');
      checkDay();
      state.attempts[sign]='started';
      await atomic(checkpoint,state,checkDay); // Commit before any billable request.
      const text=await generate(sign,day);
      if(!validText(text))throw new Error('invalid_horoscope');
      state.signs[sign]=text.trim();state.attempts[sign]='completed';
      await atomic(checkpoint,state,checkDay);
      onProgress({day,status:'sign_completed',completed:++completed});
    }
    const result=validateDay({version:1,day,timeZone:'Europe/Istanbul',signs:state.signs},day);
    await atomic(file,result,checkDay);
    onProgress({day,status:'published',completed});
    await removePreviousDays(directory,day,onProgress);
    return result;
  } finally { await lock.close(); await unlink(lockFile); }
}
