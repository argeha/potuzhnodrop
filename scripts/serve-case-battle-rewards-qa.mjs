// Loopback-only rewards fixture. All profiles, money and operations are disposable.
// Supply a public skin catalogue JSON as the first argument. No live API or
// credential is used by this server; the production Worker runs in memory.
import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { resolve, sep, extname } from 'node:path';
import { randomUUID } from 'node:crypto';
import { createCaseBattleFixture } from './test-case-battle.mjs';

const raw=JSON.parse(await readFile(process.argv[2]||'.wrangler/qa/case-battle-skins.json','utf8'));
const fixture=createCaseBattleFixture(raw),you=await fixture.player('ЛОКАЛЬНИЙ ТЕСТ',false,10000);
const opponent=await fixture.player('ТЕСТОВИЙ СУПЕРНИК',false,10000);
await fixture.cb(null,'catalog');
const service=[...fixture.objects.values()].find(o=>o.caseBattleService).caseBattleService;
const catalog=await service.options.catalog();
const pick=catalog.find(c=>c.id==='farm_rush').pool.slice(0,4);
const inventory=pick.map((skin,i)=>({...skin,id:`qa-owned-${i}`,sourceSkinId:skin.id,
  price:skin.variants.find(v=>v.code==='FT')?.price||skin.variants[0].price,
  wear:{code:'FT',name:'Field-Tested'},virtual:true,inventoryProtected:i===3}));
const before=await fixture.cb(you,'status');
const payload={...before.profile.payload,inventory};
const saved=await fixture.post('/api/profile/sync',{...you,action:'save',revision:before.profile.revision,payload});
if(saved.httpStatus!==200)throw Error('Could not seed disposable profile');
const seedId=randomUUID(),root=resolve('dist');
const seed={potuzhno_v5_notice:'accepted',potuzhno_v5_started:'1',potuzhno_v2_started:'1',
  potuzhno_v2_balance:'10000',potuzhno_v2_inventory:JSON.stringify(inventory),
  potuzhno_v6_account:JSON.stringify({nick:'ЛОКАЛЬНИЙ ТЕСТ',cloud:{id:you.accountId,recoveryCode:you.recoveryCode,revision:saved.revision,updatedAt:Date.now()}}),
  potuzhno_v6_game:JSON.stringify(payload.gameState)};
const types={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.json':'application/json','.png':'image/png','.svg':'image/svg+xml','.mp3':'audio/mpeg'};
const send=(res,status,data)=>{res.writeHead(status,{'Content-Type':'application/json','Cache-Control':'no-store'});res.end(JSON.stringify(data));};
createServer(async(req,res)=>{
  try{
    const url=new URL(req.url,'http://127.0.0.1:8801');
    if(url.pathname==='/'){
      const script=`<script>if(location.hostname==='127.0.0.1'&&localStorage.getItem('battle-qa-seed')!==${JSON.stringify(seedId)}){localStorage.clear();for(const[k,v]of Object.entries(${JSON.stringify(seed)}))localStorage.setItem(k,v);localStorage.setItem('battle-qa-seed',${JSON.stringify(seedId)})}</script>`;
      res.writeHead(200,{'Content-Type':types['.html'],'Cache-Control':'no-store'});
      res.end((await readFile(resolve(root,'index.html'),'utf8')).replace('<head>',`<head>${script}`));return;
    }
    if(url.pathname==='/api/catalog/skins'){send(res,200,raw);return;}
    if(url.pathname==='/api/community'){send(res,200,{leaderboard:[],events:[]});return;}
    if(url.pathname==='/api/steam/session'){send(res,200,{connected:false});return;}
    if(url.pathname==='/qa/status'){
      const data=await fixture.cb(you,'status'),p=data.profile?.payload;
      send(res,200,{xp:p?.gameState?.xp||0,balance:p?.balance,inventory:p?.inventory?.length,protected:p?.inventory?.filter(s=>s.inventoryProtected).length});return;
    }
    if(url.pathname==='/api/case-battle'||url.pathname==='/api/profile/sync'){
      let body='';for await(const chunk of req)body+=chunk;
      const input=JSON.parse(body),data=await fixture.post(url.pathname,input);
      if(url.pathname==='/api/case-battle'&&input.action==='create'&&data.room){
        await fixture.cb({...opponent,ticketId:randomUUID()},'join',{roomId:data.room.id,expectedCost:data.room.cost});
        send(res,200,await fixture.cb({...you,ticketId:input.ticketId},'status',{roomId:data.room.id}));return;
      }
      send(res,data.httpStatus,data);return;
    }
    if(url.pathname.startsWith('/api/')){send(res,503,{error:'Ізольований локальний тест'});return;}
    const path=resolve(root,`.${url.pathname}`);
    if(!path.startsWith(root+sep)){send(res,404,{});return;}
    const data=await readFile(path);res.writeHead(200,{'Content-Type':types[extname(path)]||'application/octet-stream','Cache-Control':'no-store'});res.end(data);
  }catch(error){if(res.headersSent)return res.destroy();send(res,500,{error:error.message});}
}).listen(8801,'127.0.0.1',()=>console.log('Disposable Case Battle QA: http://127.0.0.1:8801/#casebattle (no live accounts)'));
