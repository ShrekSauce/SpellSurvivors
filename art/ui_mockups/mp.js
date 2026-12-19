const theme=document.body.className, connect=location.search.includes('connect'),screenEl=document.querySelector('main')
const button=(s,c='')=>`<button class="${c}">${s}</button>`
const art=w=>`<img src="img/wiz_${w.toLowerCase()}.png">`
const party=['Ada','Bo','Sam','Open slot'].map((name,i)=>{
let wizard=['Orbit','Rime','Kiln','Clover'][i]
return `<article style="--p:${['#ffd23f','#53ecff','#ff8fbe','#8fd16a'][i]}"><div class=model>${art(wizard)}</div><div class=bio><strong>${name}${i?'':' <small>(you)</small>'}</strong><div>${i===3?'Invite with code':wizard+' · '+['Magic Bolt','Frost Nova','Fireball'][i]}</div></div><div class=state>${['<b class=host>HOST</b>','<b>✓ READY</b><small>32 ms</small>','<b class=wait>NOT READY</b><small>48 ms</small>',''][i]}</div></article>`
}).join('')
const code=`<section class=code><div><label>ROOM CODE</label><em>K7M2Q</em></div>${button('COPY','gold')}</section>`
const map=`<section class=map><div class=pic></div><strong>Sunlit Park</strong>${button('MAP')}</section>`
const roster=`<div class=party>${party}</div>`
const title=`<h1>${connect?'MULTIPLAYER':'LOBBY'}</h1>`
const actions=`<div class=actions>${button('LEAVE')}${button('WIZARD','focus')}<span>Waiting for Sam to ready up</span><button disabled>START</button></div>`
const nameField='<label>YOUR NAME</label><input value="Ada" aria-label="Your name">'
const host=`<div class=hostbox>${nameField}${button('HOST ONLINE','go focus')}${button('Host LAN','lan')}</div>`
const join=`<div class=join><label>JOIN A ROOM</label><input placeholder="Room code, LAN code or IP">${button('JOIN','gold')}<span>Room not found. Check the code.</span></div>`
const trio=`<div class=trio>${art('Rime')+art('Orbit')+art('Kiln')}</div>`
const book=(l,r)=>`<div class=book><div>${l}</div><div>${r}</div></div>`
screenEl.innerHTML=(connect?
(theme==='C'?book(title+host,trio+join):theme==='A'?title+trio+'<div class=boxes>'+host+join+'</div>':'<div class=poster>'+title+trio+'</div><div class=stack>'+host+join+'</div>')+button('‹ BACK','back'):
(theme==='A'?'<header>'+title+code+map+'</header>'+roster:theme==='B'?title+'<div class=left>'+code+map+'</div>'+roster:book('<h2>Party <small>3 / 4</small></h2>'+roster,'<h2>Destination</h2>'+map+code))+actions)+
`<footer><span><kbd>WASD</kbd> / Arrows &nbsp; Move　<kbd>Space</kbd> Select</span><span><i>A</i> Select　<i>B</i> Back</span><span>Tap to select</span>${connect?'':button('LAN details ›','details')}<a href="?state=${connect?'lobby':'connect'}">${connect?'Lobby':'Connect'} ↗</a></footer>`
screenEl.classList.toggle('connect',connect)
onresize=()=>screenEl.style.transform='translate(-50%,-50%) scale('+Math.min(innerWidth/1280,innerHeight/720)+')'
onresize()
if(!connect){
 const client=location.search.includes('client'),ready=location.search.includes('ready')
 if(client){
 document.querySelector('.bio small').remove()
 document.querySelectorAll('.bio strong')[1].innerHTML+=' <small>(you)</small>'
 document.querySelectorAll('.state')[1].innerHTML='<b class=wait>NOT READY</b>'
 document.querySelector('.state').innerHTML+='<small>32 ms</small>'
 document.querySelector('.map button').remove()
 document.querySelector('.actions span').textContent='Ready up when you’re set'
 }
 if(ready){
 document.querySelector('.wait').outerHTML='<b>✓ READY</b>'
 document.querySelector('.actions span').textContent='Everyone is ready'
 }
 if(client||ready)document.querySelector('.actions button:disabled').outerHTML=button(client?'READY':'START','go primary')
}
