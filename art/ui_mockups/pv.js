const root=document.querySelector('main'), mode=root.classList[0], state=new URLSearchParams(location.search).get('state'), many=state==='crowded',book=state==='grimoire'
const data=[
 ['garlic','Garlic','A circle of garlic damages nearby enemies twice a second.','4 damage per hit'],
 ['tome_damage','Sharp Focus','spell damage','+3%'],
 ['ricochet','Ricochet','Fire a bouncing shot that jumps between enemies.','13 damage per hit'],
 ['fusion_blizzard_halo','Blizzard Halo','Orbiting ice shards chill enemies and pulse with frost.','arcane_orbit','frost_nova'],
 ['fusion_satellite_battery','Satellite Battery','Orbiting shards fire bolts at nearby enemies.','magic_bolt','arcane_orbit'],
 ['fusion_shatter_shot','Shatter Shot','Each bolt bursts into frost, chilling nearby enemies.','magic_bolt','frost_nova'],
 ['fusion_steam_burst','Steam Burst','Scalding mist burns and slows enemies for 4 seconds.','frost_nova','fireball']]
const icon=id=>`<img src="../../godot/assets/icons/${id}.png">`
const clips={} // e.g. {garlic:'previews/garlic.mp4'}
function media(i){
 let id=data[i][0],src=clips[id]||'../../review/img/s_'+(i>=3?id.replace('fusion_','fuse_'):'spell_'+id)+'.jpg'
 return `<div class="film ${clips[id]?'':'still'}">${/mp4|webm/.test(src)?'<video autoplay muted loop playsinline src="'+src+'"></video>':'<img src="'+src+'">'}<b>▶ &nbsp;LOOP</b></div>`
}
let focus=book?3:state==='tome'?1:0
const recipe=i=>`<div class="recipe">${icon(data[i][3])} + ${icon(data[i][4])}</div>`
function card(i){
 const [id,n,d,val]=data[i],f=i===focus,fu=i>=3,t=i===1
 return `<button data-i="${i}" class="card ${t?'tome':fu?'fusion':'spell'} ${f?'on':''}">
 <label>✦ ${t?'TOME':fu?'FUSION':'NEW SPELL'}</label>
 ${f&&mode==='C'&&!t?media(i):'<div class="art">'+(fu?icon(val)+'<span>➜</span>':'')+icon(id)+(fu?'<span>⬅</span>'+icon(data[i][4]):'')+'</div>'}
 <strong>${n}</strong>${t?'<em>'+val+'</em>':''}<p>${d}</p>
 ${t?'<small>COMMON</small>':fu?'<small>Merges both. Frees a slot.</small>':'<small>'+val+'</small>'}
 ${t?'':'<div class="gems">♦ <span>♦ ♦</span></div>'}</button>`
}
function stage(i){return `<aside>${media(i)}<strong>${data[i][1]}</strong><p>${book?data[i][2]:["Hits nearby enemies every 0.5s.","","Bounces between enemies.","Ice shards orbit you and chill enemies.","Orbiting shards fire bolts.","Bolts burst into frost on impact.","Hot mist burns and slows enemies."][i]}</p>${book?recipe(i):''}</aside>`}
function row(ids){
 let items=ids.map(card)
 if(many&&mode==='A'&&focus!==1&&ids.includes(focus))items.splice(ids.indexOf(focus)+1,0,'<div class="pop">'+media(focus)+'</div>')
 return '<section>'+items.join('')+'</section>'
}
function library(){
 const tiles=[3,4,5,6,...Array(9).fill(-1)].map((i,j)=>i<0?`<div class="locked">???${recipe(3+j%4)}</div>`:`<button data-i="${i}" class="${i===focus?'on':''}">${icon(data[i][0])}${data[i][1]}${recipe(i)}</button>`).join('')
 return `<article><h1>GRIMOIRE</h1><div class="library"><div><h2>FUSIONS　4 / 13</h2><div class="tiles">${tiles}</div></div><div class="detail">${mode==='B'?stage(focus):(mode==='A'?'<div class="pop">'+media(focus)+'</div>':'')+card(focus)}</div></div><a href="?">BACK</a></article>`
}
function draw(){
 root.className=mode+' screen '+(many?'many ':'')+(book?'book ':'')+(focus===1?'passive':'')
 root.innerHTML=book?library():`<header>LEVEL UP<div>A/D choose　·　Space select　·　R reroll　·　X skip　·　B banish this card</div></header>
 <div class="hand"><div class="rows">${row([0,1,2])}${many?row([3,4,5,6]):''}</div>${mode==='B'&&focus!==1?stage(focus):''}</div>
 <footer>${['↻　REROLL','▶▶　SKIP','⊘　BANISH'].map((s,i)=>'<div>'+s+' <kbd>'+'RXB'[i]+'</kbd><b>×'+[2,1,1][i]+'</b></div>').join('')}</footer>`
 if(!book&&!many&&mode==='A'&&focus!==1)root.querySelector('.on').insertAdjacentHTML('beforeend','<div class="pop">'+media(focus)+'</div>')
}
function choose(i){if(i!==focus){focus=i;draw()}}
root.onpointermove=e=>{let el=e.target.closest('[data-i]');if(el)choose(+el.dataset.i)}
onkeydown=e=>{
 let ids=book?[3,4,5,6]:many?[0,1,2,3,4,5,6]:[0,1,2],k=e.key.toLowerCase()
 if(['tab','arrowleft','arrowright','a','d','arrowup','arrowdown'].includes(k)){e.preventDefault();choose(ids[(ids.indexOf(focus)+ids.length+(['arrowleft','a','arrowup'].includes(k)||e.shiftKey?-1:1))%ids.length])}
}
onresize=()=>root.style.transform='translate(-50%,-50%) scale('+Math.min(innerWidth/1280,innerHeight/720)+')'
draw();onresize()


