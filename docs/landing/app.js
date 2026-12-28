(function(){
var d=document,root=d.documentElement;function $(s,c){return (c||d).querySelector(s)}function $$(s,c){return Array.prototype.slice.call((c||d).querySelectorAll(s))}
var reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;
// theme
var tb=$('.theme');function cur(){return root.getAttribute('data-theme')||(matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light')}
function sync(){if(tb)tb.setAttribute('aria-pressed',cur()==='dark')}
if(tb){tb.addEventListener('click',function(){var n=cur()==='dark'?'light':'dark';root.setAttribute('data-theme',n);try{localStorage.setItem('heed-theme',n)}catch(e){}sync()});sync()}
// progress line, rail, marker
var tl=$('.topline'),railEl=$('.rail'),marker=$('.marker'),scenes=$$('.scene, .done');
var tick=false;
function onScroll(){if(tick)return;tick=true;requestAnimationFrame(function(){tick=false;var h=root.scrollHeight-innerHeight;if(tl)tl.style.transform='scaleX('+(h>0?scrollY/h:0)+')';
 if(railEl){var f=$('.pillar');if(f){var r=f.getBoundingClientRect();railEl.classList.toggle('show',r.top<innerHeight*.5&&r.bottom>innerHeight*.4)}}
 if(marker&&scenes.length){var a=scenes[0].getBoundingClientRect().top,b=scenes[scenes.length-1].getBoundingClientRect().bottom;marker.classList.toggle('show',a<innerHeight*.5&&b>innerHeight*.5)}})}
addEventListener('scroll',onScroll,{passive:true});addEventListener('resize',onScroll);
// scenes
if('IntersectionObserver' in window&&scenes.length){var so=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting){e.target.classList.add('in');var n=e.target.getAttribute('data-n');$$('.marker a').forEach(function(a){a.classList.toggle('on',a.getAttribute('data-n')===n)})}})},{rootMargin:'-35% 0px -45% 0px',threshold:0});scenes.forEach(function(s){so.observe(s)});
 var so2=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting)e.target.classList.add('in')})},{threshold:.15});scenes.forEach(function(s){so2.observe(s)})}else scenes.forEach(function(s){s.classList.add('in')});
// steps (feature pages)
var steps=$$('.step');
function activate(step){var feat=step.closest('.feature');var i=+step.getAttribute('data-i');$$('.step',feat).forEach(function(s){s.classList.toggle('cur',s===step)});step.classList.add('in');
 $$('.slide',feat).forEach(function(s){s.classList.toggle('on',+s.getAttribute('data-i')===i)});
 var sb=$('.sbt',feat);if(sb)sb.textContent=step.getAttribute('data-sb');var c=$('.c-i',feat);if(c)c.textContent=i+1;
 $$('.rail li li').forEach(function(li){li.classList.toggle('on',li.getAttribute('data-s')===step.id)})}
if('IntersectionObserver' in window&&steps.length){var io=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting)activate(e.target)})},{rootMargin:'-42% 0px -48% 0px',threshold:0});steps.forEach(function(s){io.observe(s)})}else steps.forEach(function(s){s.classList.add('in','cur')});
// feature rows
var areas=$$('.area');
function pos(a){var row=$('.row',a),items=$$('.fi',a).filter(function(x){return x.style.display!=='none'});var n=items.length,pa=$('.p-a',a),pb=$('.p-b',a),pn=$('.p-n',a);if(pn)pn.textContent=n;if(!n){pa.textContent=0;pb.textContent=0;return}
 var rr=row.getBoundingClientRect(),first=n,last=1;items.forEach(function(it,i){var r=it.getBoundingClientRect();if(r.right>rr.left+24&&r.left<rr.right-24){if(i+1<first)first=i+1;if(i+1>last)last=i+1}});if(first>last)first=last;pa.textContent=first;pb.textContent=last}
areas.forEach(function(a){var row=$('.row',a);row.addEventListener('scroll',function(){pos(a)},{passive:true});$('.prev',a).addEventListener('click',function(){row.scrollBy({left:-row.clientWidth*.85,behavior:reduce?'auto':'smooth'})});$('.next',a).addEventListener('click',function(){row.scrollBy({left:row.clientWidth*.85,behavior:reduce?'auto':'smooth'})});pos(a)});
addEventListener('resize',function(){areas.forEach(pos)});
var inp=$('#fsearch');if(inp){var cnt=$('#fcount'),none=$('#fnone'),all=$$('.fi');inp.addEventListener('input',function(){var v=inp.value.trim().toLowerCase(),shown=0;all.forEach(function(li){var ok=!v||li.getAttribute('data-f').indexOf(v)>-1;li.style.display=ok?'':'none';if(ok)shown++});areas.forEach(function(a){var any=$$('.fi',a).some(function(x){return x.style.display!=='none'});a.hidden=!any;if(any)pos(a)});cnt.textContent=v?shown+' of '+all.length+' features':'';none.hidden=!!shown||!v})}
// split slider
var sp=$('#split');if(sp&&!reduce){var inner=$('.split-in',sp),h=$('.split-h',sp),dragging=false;
 function set(p){p=Math.max(0,Math.min(100,p));sp.style.setProperty('--pos',p+'%');h.setAttribute('aria-valuenow',Math.round(p));h.setAttribute('aria-valuetext',Math.round(p)+' percent '+(cur()==='dark'?'dark':'light')+' on the left')}
 function fromEvent(e){var r=inner.getBoundingClientRect();set((e.clientX-r.left)/r.width*100)}
 inner.addEventListener('pointerdown',function(e){dragging=true;inner.setPointerCapture(e.pointerId);fromEvent(e)});inner.addEventListener('pointermove',function(e){if(dragging)fromEvent(e)});inner.addEventListener('pointerup',function(){dragging=false});inner.addEventListener('pointercancel',function(){dragging=false});
 h.addEventListener('keydown',function(e){var v=+h.getAttribute('aria-valuenow');var k=e.key;if(k==='ArrowLeft'||k==='ArrowDown')v-=5;else if(k==='ArrowRight'||k==='ArrowUp')v+=5;else if(k==='Home')v=0;else if(k==='End')v=100;else return;e.preventDefault();set(v)});
 window.heedSplit=set}
onScroll();
})();
// ---- v3 extras
(function(){
var d=document,root=d.documentElement;function $(s,c){return (c||d).querySelector(s)}function $$(s,c){return Array.prototype.slice.call((c||d).querySelectorAll(s))}
var reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;
// owl blink
function blink(el){if(reduce)return;el.classList.remove('blink');void el.offsetWidth;el.classList.add('blink')}
$$('.brand, .owlw, .fb').forEach(function(w){w.addEventListener('pointerenter',function(){$$('img',w).forEach(blink)});w.addEventListener('click',function(){$$('img',w).forEach(blink)})});
if(!root.classList.contains('calm'))setInterval(function(){var o=$('.owlw img:not([style*="none"])');if(o&&d.visibilityState==='visible'&&Math.random()<.5)$$('.owlw img').forEach(blink)},7000);
// footer line
var fl=$('.ftline');if(fl){var lines=JSON.parse(fl.getAttribute('data-lines')),k=Math.floor(Math.random()*lines.length);fl.textContent=lines[k];if(!reduce&&!root.classList.contains('calm'))setInterval(function(){fl.classList.add('out');setTimeout(function(){k=(k+1)%lines.length;fl.textContent=lines[k];fl.classList.remove('out')},500)},7000);fl.addEventListener('click',function(){k=(k+1)%lines.length;fl.textContent=lines[k]})}
// key shortcuts: g then a / r / w
var pend=0,T=null;var map={a:'attention',r:'memory',w:'finish'};
addEventListener('keydown',function(e){if(e.metaKey||e.ctrlKey||e.altKey)return;var t=e.target;if(t&&(/^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName)||t.isContentEditable))return;var k=e.key.toLowerCase();
 if(k==='g'){pend=1;clearTimeout(T);T=setTimeout(function(){pend=0},1200);$$('.tip .key')[0]&&flash($$('.tip .key')[0]);return}
 if(pend&&map[k]){pend=0;var id=map[k],sc=d.getElementById(id);var tips=$$('.tip .key');tips.forEach(function(x){if(x.textContent===k)flash(x)});
  if(sc&&(sc.classList.contains('scene')||sc.classList.contains('done'))){sc.scrollIntoView({behavior:reduce?'auto':'smooth',block:'start'});sc.classList.add('flashed');setTimeout(function(){sc.classList.remove('flashed')},1100);$$('.kc .key',sc).forEach(flash)}
  else{var a=$('a[href$="features/'+id+'/"], a[href$="../'+id+'/"], .subnav a[href$="'+id+'/"]');if(a)location.href=a.href}
  e.preventDefault()}
});
function flash(el){el.classList.remove('flash');void el.offsetWidth;el.classList.add('flash')}
// errands
var errs=$$('.errands li');if(errs.length&&root.classList.contains('js-motion')&&'IntersectionObserver' in window){var num=$('#bh-num'),total=errs.length;num.textContent=total;var left=total;
 var eio=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting&&!e.target.classList.contains('done')){var li=e.target;setTimeout(function(){li.classList.add('done');left--;num.textContent=left},120*errs.indexOf(li))}})},{rootMargin:'0px 0px -22% 0px',threshold:.6});errs.forEach(function(li){eio.observe(li)})}
else if(errs.length){var n=$('#bh-num');if(n)n.textContent='0'}
// demo
var win=$('.dwin');if(win&&root.classList.contains('js-motion')){var CAP=['Your agent opened a PR. It is on the session now.','The plan changed: two new steps.','psst. A PR got review comments. Its agent has them now.','Checks went red on the docs fix. Its agent is on it.','Merged. heed moved the session to Can close.'];
 var SB=['ef \u00b7 PR #2860 opened \u00b7 attached','ef \u00b7 plan changed \u00b7 6 steps','docs-toolkit #2860 \u00b7 changes requested \u00b7 sent to ef','docs-toolkit #2860 \u00b7 lint failed \u00b7 sent to ef','docs-toolkit #2860 \u00b7 merged \u00b7 can close'];
 var DUR=[4200,4600,5000,5600,4600];var i=0,timer=null,playing=false,inView=false,user=false;
 var cap=$('#d-cap'),sb=$('#d-sb'),dots=$$('.dots button'),pp=$('.d-play');
 function show(n){i=(n+5)%5;win.setAttribute('data-beat',i);cap.textContent=CAP[i];sb.textContent=SB[i];dots.forEach(function(b,j){b.classList.toggle('on',j===i)})}
 function sched(){clearTimeout(timer);if(playing)timer=setTimeout(function(){show(i+1);sched()},DUR[i])}
 function setPlay(p){playing=p;pp.setAttribute('aria-pressed',p);pp.setAttribute('aria-label',p?'Pause the demo':'Play the demo');sched()}
 pp.addEventListener('click',function(){user=playing;setPlay(!playing)});
 $('.d-prev').addEventListener('click',function(){show(i-1);sched()});$('.d-next').addEventListener('click',function(){show(i+1);sched()});
 dots.forEach(function(b){b.addEventListener('click',function(){show(+b.getAttribute('data-b'));sched()})});
 if(!root.classList.contains('calm')&&'IntersectionObserver' in window){new IntersectionObserver(function(es){es.forEach(function(e){inView=e.isIntersecting;if(inView&&!user&&!playing)setPlay(true);else if(!inView&&playing){setPlay(false)}})},{threshold:.35}).observe(win)}
 d.addEventListener('visibilitychange',function(){if(d.hidden&&playing)setPlay(false)});
 show(0);setPlay(false);window.heedDemo={show:show,play:function(){setPlay(true)},pause:function(){user=true;setPlay(false)}}}
})();
// ---- v4: memory map and the done moment
(function(){
var d=document,root=d.documentElement;function $(s,c){return (c||d).querySelector(s)}function $$(s,c){return Array.prototype.slice.call((c||d).querySelectorAll(s))}
var motion=root.classList.contains('js-motion');
// memory map: chips travel in, then the four channels light one by one
var mms=$$('.mm');mms.forEach(function(mm){
 if(!motion){mm.classList.add('on','s1','s2','s3','s4');return}
 function run(){mm.classList.add('on');[1,2,3,4].forEach(function(n,i){setTimeout(function(){mm.classList.add('s'+n)},1500+i*850)})}
 if('IntersectionObserver' in window){var o=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting){run();o.disconnect()}})},{threshold:.3});o.observe(mm)}else run()});
// the done moment is a still; a subtle one-time reveal when it enters
var still=$('.done.still');if(still){if(!motion||!('IntersectionObserver' in window)){still.classList.add('in')}else{var ro=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting){still.classList.add('in');ro.disconnect()}})},{threshold:.12});ro.observe(still)}}

// attention comparator
var cmp=$('#cmp');if(cmp){var cin=$('.cmp-in',cmp),ch=$('.cmp-h',cmp),cd=false;
 function cset(p){p=Math.max(0,Math.min(100,p));cmp.style.setProperty('--pos',p+'%');ch.setAttribute('aria-valuenow',Math.round(p));ch.setAttribute('aria-valuetext',Math.round(p)+' percent by repo on the left')}
 function cfrom(e){var r=cin.getBoundingClientRect();cset((e.clientX-r.left)/r.width*100)}
 cin.addEventListener('pointerdown',function(e){cd=true;cin.setPointerCapture(e.pointerId);cfrom(e)});cin.addEventListener('pointermove',function(e){if(cd)cfrom(e)});cin.addEventListener('pointerup',function(){cd=false});cin.addEventListener('pointercancel',function(){cd=false});
 ch.addEventListener('keydown',function(e){var v=+ch.getAttribute('aria-valuenow'),k=e.key;if(k==='ArrowLeft'||k==='ArrowDown')v-=5;else if(k==='ArrowRight'||k==='ArrowUp')v+=5;else if(k==='Home')v=0;else if(k==='End')v=100;else return;e.preventDefault();cset(v)});
 window.heedCmp=cset}
// keys scene
var vs=$('#vimstage');if(vs){root.classList.add('js-keys');var zp=0,zt=null;
 function vset(st){vs.setAttribute('data-state',st)}
 function vkey(k){if(k==='Shift'||k==='CapsLock')return false;if(k==='Escape'){vset('n');zp=0;return true}
  if(zp){zp=0;clearTimeout(zt);if(k==='Q'||k==='Z'){vset('zen');return true}}
  if(k===':'){vset('cmd');return true}if(k==='!'){vset('task');return true}if(k==='F'||k==='f'){vset('hint');return true}if(k==='i'){vset('insert');return true}if(k==='?'){vset('help');return true}
  if(k==='z'){zp=1;zt=setTimeout(function(){zp=0},1200);return true}return false}
 var vwin=$('#keys');
 addEventListener('keydown',function(e){if(e.metaKey||e.ctrlKey||e.altKey)return;var t=e.target;if(t&&(/^(INPUT|TEXTAREA|SELECT)$/.test(t.tagName)||t.isContentEditable))return;
  var r=vwin.getBoundingClientRect();if(!(r.top<innerHeight*.7&&r.bottom>innerHeight*.3))return;
  if(vkey(e.key))e.preventDefault()},true);
 $$('.keys-list button').forEach(function(b){b.addEventListener('click',function(){var k=b.getAttribute('data-k');vset('n');if(k==='zQ')vset('zen');else vkey(k);vs.focus({preventScroll:true})})});
 vs.addEventListener('click',function(){vs.focus({preventScroll:true})})}

// zen slider
var zs=$('#zs');if(zs){var zin=$('.zs-in',zs),zh=$('.zs-h',zs),zd=false;
 function zset(p){p=Math.max(0,Math.min(100,p));zs.style.setProperty('--pos',p+'%');zh.setAttribute('aria-valuenow',Math.round(p));zh.setAttribute('aria-valuetext',Math.round(p)+' percent the window on the left, Zen on the right')}
 function zfrom(e){var r=zin.getBoundingClientRect();zset((e.clientX-r.left)/r.width*100)}
 zin.addEventListener('pointerdown',function(e){zd=true;zin.setPointerCapture(e.pointerId);zfrom(e)});zin.addEventListener('pointermove',function(e){if(zd)zfrom(e)});zin.addEventListener('pointerup',function(){zd=false});zin.addEventListener('pointercancel',function(){zd=false});
 zh.addEventListener('keydown',function(e){var v=+zh.getAttribute('aria-valuenow'),k=e.key;if(k==='ArrowLeft'||k==='ArrowDown')v-=5;else if(k==='ArrowRight'||k==='ArrowUp')v+=5;else if(k==='Home')v=0;else if(k==='End')v=100;else return;e.preventDefault();zset(v)});
 window.heedZen=zset}

// v8: header shrink, reveals, field pause, pointer parallax
(function(){var sc=false;function chk(){var y=scrollY>24;if(y!==sc){sc=y;root.classList.toggle('scrolled',y)}}chk();addEventListener('scroll',chk,{passive:true});
 var fields=$$('.field');
 if(!root.classList.contains('calm')&&'IntersectionObserver' in window&&fields.length){var fo=new IntersectionObserver(function(es){es.forEach(function(e){e.target.classList.toggle('off',!e.isIntersecting)})},{rootMargin:'80px'});fields.forEach(function(f){fo.observe(f)})}
 if(root.classList.contains('js-motion')&&'IntersectionObserver' in window){
  var sel='.scene > .w > *, .why-in > *, .demo > .w > *, .trust .w > *, .faq .narrow > *, .closer .w > *, .final .w > *';
  var els=$$(sel).filter(function(e){return !e.closest('.done .done-in')||e.classList.contains('done-in')});
  els=els.filter(function(e,i){return els.indexOf(e)===i});
  var ro=new IntersectionObserver(function(es){es.forEach(function(e){if(e.isIntersecting){e.target.classList.add('in');ro.unobserve(e.target)}})},{rootMargin:'0px 0px -8% 0px',threshold:.05});
  els.forEach(function(e){if(e.querySelector('.field'))return;e.classList.add('rv');ro.observe(e)})}
 var fine=matchMedia('(pointer:fine)').matches,reduce=matchMedia('(prefers-reduced-motion: reduce)').matches;
 if(fine&&!reduce&&!root.classList.contains('calm')&&fields.length){var tx=0,ty=0,raf=0;addEventListener('pointermove',function(e){tx=(e.clientX/innerWidth-.5)*2;ty=(e.clientY/innerHeight-.5)*2;if(!raf)raf=requestAnimationFrame(function(){raf=0;fields.forEach(function(f){if(f.classList.contains('off'))return;f.style.setProperty('--px',(tx*-10).toFixed(1)+'px');f.style.setProperty('--py',(ty*-7).toFixed(1)+'px')})})},{passive:true})}
})();
})();
