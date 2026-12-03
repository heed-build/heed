/* heed · calm: components and boards. Fixture names only. */
const ORG={acme:'#C79EF7',ingest:'#5CE0C0',markgraph:'#5CC8E0',editor:'#C9E27A',web:'#67B0F9'};
const REPO={'docs-toolkit':['a',ORG.acme],'docs-website':['a',ORG.web],ingest:['u',ORG.ingest],markgraph:['g',ORG.markgraph],'editor-rules':['i',ORG.editor]};
const svg=(p,s=16,c='currentColor',w=1.5,f='none')=>`<svg width="${s}" height="${s}" viewBox="0 0 16 16" fill="${f}" stroke="${c}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round">${p}</svg>`;
const G={
 working:()=>`<svg width="16" height="16" viewBox="0 0 16 16"><circle cx="8" cy="8" r="5.5" fill="none" stroke="#67B0F933" stroke-width="2"/><path d="M8 2.5a5.5 5.5 0 0 1 5.5 5.5" fill="none" stroke="#67B0F9" stroke-width="2" stroke-linecap="round"/></svg>`,
 idle:()=>svg('<circle cx="8" cy="8" r="5.2"/>',16,'#7C838C',1.5),
 blocked:()=>svg('<path d="M5.2 8.2V3.9a1 1 0 0 1 2 0V7.2m0-4.3a1 1 0 0 1 2 0V7.2m0-3.4a1 1 0 0 1 2 0V8.6m0-2.2a1 1 0 0 1 2 0V10c0 2.6-1.8 4.2-4.2 4.2-1.7 0-2.8-.8-3.7-2.2L2.9 9.4a1 1 0 0 1 1.6-1.2l.7 1"/>',16,'#F9BB51',1.3,'#F9BB5130'),
 asking:()=>`<svg width="16" height="16" viewBox="0 0 16 16"><circle cx="8" cy="8" r="6.5" fill="#C79EF7"/><text x="8" y="11.6" text-anchor="middle" font-size="10" font-weight="700" fill="#14101C" font-family="-apple-system">?</text></svg>`,
 done:()=>`<svg width="16" height="16" viewBox="0 0 16 16"><circle cx="8" cy="8" r="6.5" fill="#72D699"/><path d="M5 8.2 7.1 10.3 11 6" fill="none" stroke="#0C1A12" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
 limited:()=>svg('<circle cx="8" cy="8" r="5.3" stroke-dasharray="2.4 2"/>',16,'#F9BB51',1.5),
 stalled:()=>`<svg width="16" height="16" viewBox="0 0 16 16"><rect x="3" y="3" width="10" height="10" rx="2.5" fill="#F97770"/></svg>`,
 exited:()=>svg('<rect x="3.2" y="3.2" width="9.6" height="9.6" rx="2"/>',16,'#7C838C',1.5),
 issue:()=>svg('<circle cx="8" cy="8" r="5.4"/><circle cx="8" cy="8" r="1.2" fill="#72D699" stroke="none"/>',16,'#72D699',1.5),
 pr:(c='#67B0F9')=>svg('<circle cx="4.5" cy="3.8" r="1.5"/><circle cx="4.5" cy="12.2" r="1.5"/><circle cx="11.5" cy="12.2" r="1.5"/><path d="M4.5 5.3v5.4M11.5 10.7V7a2.5 2.5 0 0 0-2.5-2.5H7.5"/>',16,c,1.4),
 merged:()=>G.pr('#C79EF7'),
 pin:()=>svg('<path d="M9.5 2.5 13.5 6.5 11.3 7 9.5 9.2 9 11.8 4.2 7 6.8 6.5 9 4.7zM4.5 11.5 2.5 13.5"/>',13,'#7C838C',1.3)
};
const gl=(k,extra='')=>`<span class="gl" ${extra}>${G[k]()}</span>`;
const tile=r=>{const [l,c]=REPO[r]||['·','#848B93'];return `<span class="tile" style="background:${c}">${l}</span>`};
const hl=(t,x,y)=>`<span class="hl" style="left:${x}px;top:${y}px">${t}</span>`;
const hi=t=>`<span class="hl in">${t}</span>`;
const hr=(t,css)=>`<span class="hl" style="${css}">${t}</span>`;
const kh=t=>`<span class="kh">${t}</span>`;
const ico={
 filter:svg('<path d="M2.5 4h11M4.5 8h7M6.5 12h3"/>',15,'#A9AEB6'),plus:svg('<path d="M8 3v10M3 8h10"/>',15,'#A9AEB6'),
 refresh:svg('<path d="M13 8a5 5 0 1 1-1.6-3.7M13 2.5V5h-2.5"/>',15,'#A9AEB6'),gh:svg('<path d="M6 3h7v7M13 3 5 11"/>',15,'#A9AEB6'),
 folder:svg('<path d="M2 4.5h4l1.3 1.5H14v6.5H2z"/>',15,'#A9AEB6'),gear:svg('<circle cx="8" cy="8" r="2.2"/><path d="M8 1.8v1.6M8 12.6v1.6M1.8 8h1.6M12.6 8h1.6M3.6 3.6l1.1 1.1M11.3 11.3l1.1 1.1M3.6 12.4l1.1-1.1M11.3 4.7l1.1-1.1"/>',15,'#A9AEB6'),
 search:svg('<circle cx="7" cy="7" r="4.2"/><path d="m10.3 10.3 3.2 3.2"/>',15,'#7C838C'),
 check:svg('<path d="M3.5 8.5 6.5 11.5 12.5 4.5"/>',13,'#72D699',1.8),chev:svg('<path d="m6 4 4 4-4 4"/>',12,'#7C838C',1.5)
};
const VIEWS=['Sessions','Goals','Autopilot','Browse','Insights'];
function topbar(active,needs=true,hint=false){return `<div class="topbar"><div class="lights"><i style="background:#ff5f57"></i><i style="background:#febc2e"></i><i style="background:#28c840"></i></div>${VIEWS.map((v,i)=>`<span class="vt ${v==active?'on':''}" style="position:relative">${v}${hint?`<span class="hl in">${i+1}</span>`:''}</span>`).join('')}<span class="spacer"></span>${needs?`<span class="needs">${G.blocked().replace('width="16" height="16"','width="11" height="11"')} 1 blocked <span style="opacity:.5">·</span> 1 asking</span>`:''}</div>`}
const MODES={NORMAL:'#DFE3E8',INSERT:'#72D699',VISUAL:'#F9BB51',COMMAND:'#C79EF7',HINT:'#73DFDF',FILTER:'#67B0F9',ASK:'#F59BC4',ZOOM:'#9AA4FF'};
function status(mode,ctx,right){return `<div class="statusbar"><span class="mode" style="--m:${MODES[mode]}">${mode}</span><span class="ctx">${ctx}</span><span class="hint">${right||`<span>F keys</span><span>? help</span>`}<span class="fg4">1 of 7</span></span></div>`}
function srow(o){const [,c]=REPO[o.repo]||[];return `<div class="row ${o.sel?'sel':''}" style="position:relative">${gl(o.g)}<div style="min-width:0"><div class="t">${o.t}</div><div class="m">${tile(o.repo)}<span>${o.repo}</span>${o.act?`<span class="fg4">·</span><span class="act ${o.cls||''}">${o.act}</span>`:''}</div></div><span class="age">${o.hint?'':(o.pin?G.pin():'')+' '+(o.age||'')}</span>${o.hint?`<span class="hl" style="right:10px;top:9px">${o.hint}</span>`:''}</div>`}
const TERM=`<div class="mono" style="padding:6px 18px;font-size:12.5px;line-height:1.7;color:#CFD3D8">
<div style="color:#A9AEB6">claude <span class="fg3">· fix-anchors-redirects</span></div><br>
<div>&gt; Fix broken anchors in redirects.yml. Every target must hit a heading.</div><br>
<div><span style="color:#C79EF7">●</span> Making anchor lookups slug-aware, then adding moved-page fixtures.</div><br>
<div><span style="color:#72D699">●</span> Update(RedirectFile.cs) <span class="fg3">+4 −2</span></div>
<div><span style="color:#72D699">●</span> Write(moved-page.yml) <span class="fg3">18 lines</span></div>
<div><span style="color:#67B0F9">●</span> Bash(dotnet test) <span class="fg3">212 passed, 0 failed so far</span></div><br>
<div style="color:#F9BB51">✱ Running tests… <span class="fg3">14m · esc</span></div></div>`;

/* ---------------- Sessions ---------------- */
function sessions(hint){
 const H=(t,x,y)=>hint?hl(t,x,y):'';
 return `<div class="app">${hint?'<div class="scrim"></div>':''}${topbar('Sessions',true,hint)}
 <div class="body">
 <div class="sec" style="width:330px">
  <div class="sh"><h4>Sessions</h4><span class="spacer"></span><span class="ib" style="width:26px;height:26px;background:none;box-shadow:none">${ico.filter}</span><span class="ib" style="width:26px;height:26px;background:none;box-shadow:none">${ico.plus}</span>${hint?kh('/')+kh('o'):''}</div>
  <div class="pad" style="overflow:hidden">
   <div class="group warn"><b>Needs you</b><span class="fg4">3</span></div>
   ${srow({g:'asking',t:'Backpressure in ingest stage',repo:'ingest',act:'3 questions waiting',age:'48m',hint:'a'})}
   ${srow({g:'blocked',t:'Cross-link validator for assemblies',repo:'docs-toolkit',act:'wants to run dotnet publish',cls:'w',age:'2h',hint:'s'})}
   ${srow({g:'stalled',t:'Sequence diagram arrowheads',repo:'markgraph',act:'stalled after 3 rounds',cls:'e',age:'3h',hint:'d'})}
   <div class="group"><b>Working</b><span class="fg4">2</span></div>
   ${srow({g:'working',t:'Fix broken anchors in redirects',repo:'docs-toolkit',act:'getting it green',sel:1,pin:1,age:'14m',hint:'f'})}
   ${srow({g:'done',t:'Bump spec tests to 0.17',repo:'editor-rules',act:'a helper is on it',age:'1d',hint:'g'})}
   <div class="group"><b>Quiet</b><span class="fg4">3 parked or watching</span><span style="margin-left:auto">${ico.chev}</span></div>
  </div>
  <div style="margin-top:auto;padding:12px 16px;color:var(--fg4);font-size:12px">6 repos · 11 worktrees</div>
 </div>
 <div class="sec focus" style="flex:1">
  <div class="tabs" style="position:relative"><span class="on" style="position:relative">agent${hint?hi('h'):''}</span><span style="position:relative">shell${hint?hi('j'):''}</span><span style="position:relative">tests${hint?hi('k'):''}</span><span style="color:var(--fg4)">+</span><span class="spacer"></span>${hint?kh('i insert')+kh('^w v split'):''}</div>
  <div style="display:grid;grid-template-columns:1fr 1fr;flex:1;min-height:0;border-top:1px solid var(--hair)">
   <div style="position:relative;border-right:1px solid var(--hair)">${hint?hr('l','right:12px;top:10px'):''}${TERM}</div>
   <div style="position:relative">${hint?hr(';','right:12px;top:10px'):''}<div class="mono" style="padding:12px 18px;font-size:12.5px;line-height:1.7;color:#CFD3D8"><span style="color:#5CC8E0">fix-anchors</span> % git status -s<br> M src/…/RedirectFile.cs<br>?? tests/redirects/moved-page.yml<br><span style="color:#5CC8E0">fix-anchors</span> % <span style="background:#CFD3D8;color:#0A0B0D"> </span></div></div>
  </div>
 </div>
 <div class="sec" style="width:330px">
  <div class="sh"><h4>Summary</h4></div>
  <div style="padding:0 16px 12px;color:#CFD3D8;font-size:13px;line-height:1.55">Redirect targets are now checked against the headings they point at. Two review rounds, both addressed; waiting on the last approval.</div>
  <div style="padding:0 12px 6px"><div class="card" style="display:flex;gap:10px;align-items:center;padding:10px 12px"><span style="width:22px;height:22px;border-radius:50%;box-shadow:inset 0 0 0 2px #F9BB51;display:inline-flex;align-items:center;justify-content:center;font:700 9px var(--mono);color:#F9BB51">5.6</span><span>Anchors survive page moves</span><span class="spacer"></span><span class="fg3" style="font-size:12px">goal</span></div></div>
  <div class="sh" style="padding-top:16px"><h4>Pull requests</h4></div>
  <div class="pad">
   <div class="row" style="position:relative">${hint?hr('z','right:10px;top:9px'):''}${gl('pr','')}<div><div class="t">Redirects for moved pages</div><div class="m"><span>#1920</span><span class="fg4">·</span><span style="color:var(--done)">ready</span></div></div></div>
   <div class="row" style="position:relative">${hint?hr('x','right:10px;top:9px'):''}${gl('pr')}<div><div class="t">Fix broken anchors in redirects</div><div class="m"><span>#2841</span><span class="fg4">·</span><span class="act e">1 check failing</span><span class="fg4">·</span><span class="act w">changes requested</span></div></div></div>
   <div class="row">${gl('merged')}<div><div class="t sub">Redirect checker: first pass</div><div class="m"><span>docs-toolkit #2836 · merged</span></div></div></div>
  </div>
  <div class="sh" style="padding-top:12px"><h4>Loose ends</h4><span class="q">2</span></div>
  <div style="padding:0 16px;color:var(--fg2);font-size:12.5px;line-height:1.7">Moved-page redirects in docs-website<br>2 review threads on #2841 are open</div>
 </div></div>
 ${status(hint?'HINT':'NORMAL','docs-toolkit / fix-anchors-redirects #2841',hint?'<span>type a label</span><span>⎋ cancel</span>':'')}
 </div>`}

/* ---------------- Browse ---------------- */
function brow(o){return `<div class="row ${o.sel?'sel':''}" style="position:relative;align-items:center">${gl(o.pr?'pr':'issue')}<div style="min-width:0;flex:1"><div class="t">${o.t} <span class="fg4 mono" style="font-size:11.5px">#${o.n}</span></div><div class="m">${o.l?o.l.map(x=>`<span>${x}</span>`).join('<span class="fg4">·</span>'):''}${o.you?`<span class="fg4">·</span><span style="color:var(--ask)">assigned to you</span>`:''}</div></div>${o.ready?`<span class="chip c" style="--c:#72D699">${o.ready}% ready</span>`:''}<span class="age">${o.age}</span></div>`}
function railItem(t,n,on,ic,dot){return `<div class="row ${on?'sel':''}" style="align-items:center;padding:7px 10px">${ic||'<span style="width:16px"></span>'}<span style="color:${on?'var(--fg)':'var(--fg2)'}">${t}</span>${dot?'<span class="dot" style="background:var(--busy);margin-left:6px"></span>':''}<span class="age" style="padding:0">${n||''}</span></div>`}
function browse(){
 return `<div class="app">${topbar('Browse')}<div class="body">
 <div class="sec" style="width:250px">
  <div class="group" style="padding-top:16px"><b>For you</b></div><div class="pad">
   ${railItem('Waiting on you',4,0,gl('blocked'),1)}${railItem('New since you looked',7,0,gl('working'),1)}${railItem('Review requested',2,0,gl('pr'))}${railItem('Assigned to you',6)}${railItem('Mentioned',3)}${railItem('My PRs',3)}</div>
  <div class="group"><b>Queries</b></div><div class="pad">${railItem('Agent-ready',23)}${railItem('Bugs nobody touched',14)}</div>
  <div class="group"><b>Repos</b><span style="margin-left:auto" class="ib" >${ico.plus}</span></div><div class="pad">
   ${railItem('acme',144,0,tile('docs-toolkit'))}${railItem('docs-toolkit',83,1,'<span style="width:16px"></span>')}${railItem('ingest',40,0,'<span style="width:16px"></span>')}${railItem('markgraph',21,0,'<span style="width:16px"></span>')}${railItem('globex',64,0,tile('docs-website'))}</div>
 </div>
 <div class="sec" style="flex:1;flex-direction:column">
  <div style="display:flex;align-items:center;gap:12px;padding:12px 18px;border-bottom:1px solid var(--hair)">${tile('docs-toolkit').replace('width:15px;height:15px','width:22px;height:22px')}<b style="font-size:15px">docs-toolkit</b><span class="seg" style="margin-left:8px"><span class="on">Issues & PRs</span><span>Worktrees</span></span><span class="spacer"></span><span class="fg3" style="font-size:12px">main <span style="color:var(--block)">↓3</span> · merging auto · green ask</span><span class="ib">${ico.refresh}</span><span class="ib">${ico.gh}</span><span class="ib">${ico.folder}</span><span class="ib">${ico.gear}</span></div>
  <div style="display:flex;flex:1;min-height:0">
   <div style="width:520px;border-right:1px solid var(--hair);display:flex;flex-direction:column">
    <div style="display:flex;gap:8px;padding:12px 14px"><span class="field" style="flex:1">${ico.search} Filter issues and pull requests</span></div>
    <div class="pad" style="overflow:hidden">
     ${brow({t:'Anchors lost when a page is moved',n:2830,l:['bug'],you:1,ready:82,age:'3d',sel:1})}
     ${brow({t:'Redirect loop on /reference',n:2833,l:['bug','redirects'],age:'2d'})}
     ${brow({t:'Support nested includes in snippets',n:2851,l:['enhancement'],age:'5d'})}
     ${brow({t:'Add dark mode to the code switcher',n:2790,l:['good first issue'],ready:88,age:'3w'})}
     ${brow({t:'Changelog generator skips squashed merges',n:2802,l:['bug'],age:'5w'})}
    </div>
    <div class="fg3" style="padding:10px 18px;font-size:12px;margin-top:auto">47 open in the last 3 months · <span style="color:var(--busy)">show older</span></div>
   </div>
   <div style="flex:1;padding:18px 22px;overflow:hidden">
    <div class="fg3" style="font-size:12px">docs-toolkit · issue #2830 · <span style="color:var(--done)">open</span> · opened 3d ago by @mara-k</div>
    <div style="font-size:21px;font-weight:600;margin:6px 0 14px;letter-spacing:-.01em">Anchors lost when a page is moved</div>
    <div class="card" style="margin-bottom:14px"><div class="fg3" style="font-size:12px;margin-bottom:6px">heed's read · only on this Mac</div><div style="line-height:1.55;color:#CFD3D8">A bug, small (about one file), and 82% ready for an agent. Moving a page drops the heading anchors from its redirects, so deep links 404. The fix is in how <span class="mono" style="font-size:12px">AnchorMap</span> keys on the old path. Possibly the same as #2701.</div></div>
    <div style="display:flex;gap:8px;margin-bottom:16px"><span class="btn">Fix it</span><span class="btn g">Implement</span><span class="btn g">Chat</span><span class="btn g">Review</span><span class="spacer"></span><span class="btn s">Open on GitHub</span></div>
    <div style="border-left:2px solid var(--hair2);padding-left:14px;color:#CFD3D8;line-height:1.55"><b>@mara-k</b> <span class="fg3">3d</span><br>After moving guide/setup.md to start/setup.md every #heading link into it 404s. The redirect is there but the fragment is dropped.<br><br><b>@jdoe</b> <span class="fg3">2d</span><br>Reproduced on 3.1. The anchor table is built before redirects are applied.</div>
   </div>
  </div>
 </div></div>${status('NORMAL','docs-toolkit · Issues & PRs')}</div>`}

/* ---------------- Worktrees ---------------- */
function worktrees(){
 const R=(g,n,p,s,c,pr,age,b)=>`<div class="row" style="align-items:center;padding:12px 14px;${b?'background:var(--raise2)':''}">${gl(g)}<div style="flex:1.4"><div class="t mono" style="font-size:13px">${n}</div><div class="m mono">${p}</div></div><div style="flex:1;color:var(--fg2)">${s}</div><div class="mono fg3" style="width:120px;font-size:12px">${c}</div><div style="width:110px">${pr}</div><span class="age" style="width:40px;text-align:right">${age}</span></div>`;
 return `<div class="app">${topbar('Browse')}<div class="body">
 <div class="sec" style="width:250px"><div class="group" style="padding-top:16px"><b>Repos</b><span class="ib" style="margin-left:auto">${ico.plus}</span></div><div class="pad">${railItem('acme',144,0,tile('docs-toolkit'))}${railItem('docs-toolkit','<span style="color:var(--block)">◆</span>',1)}${railItem('ingest')}${railItem('markgraph')}${railItem('globex',64,0,tile('docs-website'))}</div></div>
 <div class="sec" style="flex:1">
  <div style="display:flex;align-items:center;gap:12px;padding:12px 18px;border-bottom:1px solid var(--hair)">${tile('docs-toolkit').replace('width:15px;height:15px','width:22px;height:22px')}<b style="font-size:15px">docs-toolkit</b><span class="seg" style="margin-left:8px"><span>Issues & PRs</span><span class="on">Worktrees <span class="fg4" style="margin-left:4px">6</span></span></span><span class="spacer"></span><span class="fg3" style="font-size:12px">main <span style="color:var(--block)">↓3</span> · merging auto · green ask</span><span class="ib">${ico.refresh}</span><span class="ib">${ico.gh}</span><span class="ib">${ico.folder}</span><span class="ib">${ico.gear}</span></div>
  <div class="pad" style="padding-top:10px;flex:1;overflow:hidden">
   ${R('blocked','cross-link-validator','~/code/wt/docs-toolkit/cross-link-validator','claude · blocked','↑0 ↓0 −0','<span class="fg2">#2838</span> <span class="fg3">running</span>','2h',1)}
   ${R('working','fix-anchors-redirects','~/code/wt/docs-toolkit/fix-anchors-redirects','claude · working','↑0 ↓0 −2','<span class="fg2">#2841</span> <span style="color:var(--err)">CI failing</span>','4h')}
   ${R('idle','docs-nav-spike','~/code/wt/docs-toolkit/docs-nav-spike','opencode · parked','↑1 ↓0 −4','<span class="fg2">#2852</span> <span class="fg3">draft</span>','2d')}
   ${R('idle','flake-hunt <span class="chip c" style="--c:#72D699;margin-left:6px">devbox</span>','/home/you/code/wt/flake-hunt','claude · idle','↑0 ↓4 −0','<span class="fg4">no PR</span>','3d')}
   ${R('exited','toc-ordering','~/code/wt/docs-toolkit/toc-ordering','no session','↑0 ↓0 −0','<span class="fg4">no PR</span>','9d')}
  </div>
  <div style="display:flex;align-items:center;gap:14px;padding:12px 18px;border-top:1px solid var(--hair);color:var(--fg3);font-size:12.5px"><span>Cleanup removes worktrees idle for 14 days · <span style="color:var(--block)">off</span></span><span class="spacer"></span><span class="btn g">Clean up</span><span class="btn s">Settings</span></div>
 </div></div>${status('NORMAL','docs-toolkit · Worktrees')}</div>`}

/* ---------------- Goals ---------------- */
function gcard(k,kc,t,m,sel){return `<div class="card" style="${sel?'box-shadow:inset 0 0 0 1.5px var(--fg4)':''}"><div style="display:flex;gap:8px;align-items:center;font-size:11.5px;color:${kc}"><span style="width:6px;height:6px;border-radius:50%;background:${kc}"></span>${k}</div><div class="t" style="margin-top:6px">${t}</div>${m?`<div class="m">${m}</div>`:''}</div>`}
function gcol(t,n,cards){return `<div class="sec" style="flex:1;background:#101216"><div class="sh"><h4>${t}</h4><span class="q">${n}</span></div><div style="padding:0 10px 10px;display:flex;flex-direction:column;gap:8px">${cards}</div></div>`}
function goals(){
 return `<div class="app">${topbar('Goals')}<div style="padding:4px 10px 0;flex:none"><div style="display:flex;align-items:baseline;gap:12px"><span style="font-size:24px;font-weight:600;letter-spacing:-.01em">Anchors survive page moves</span><span class="fg3 mono" style="font-size:12px">v3</span></div><div class="fg2" style="margin-top:4px">A page that moves keeps every inbound anchor working: old URLs redirect to the right heading, and the build fails before a broken one ships.</div></div>
 <div class="body">
  ${gcol('To explore',2,gcard('Question','#F9BB51','Do assemblies need a redirects file of their own?','asked in a chat',1)+gcard('Question','#F9BB51','Should a removed heading redirect to the page top?','the docs reader asked'))}
  ${gcol('Planned',4,gcard('Item','#A9AEB6','Redirects for moved assemblies','from GOAL.md v2')+gcard('Swarm','#F9BB51','Sample site with moved pages','a swarm plan')+gcard('Review','#C79EF7','Redirect targets are matched by heading title','<span style="color:var(--err)">RedirectResolver.cs:88</span>'))}
  ${gcol('Working',1,gcard('Session','#67B0F9','Anchor ids from heading text','ids from heading text'))}
  ${gcol('Verify',3,gcard('Review','#C79EF7','Resolve redirect targets to headings','<span style="color:var(--err)">evaluator 5.5, bar 7: 6 steps…</span>')+gcard('PR','#72D699','Redirects for moved website pages','#1920 · CI ok')+gcard('PR','#72D699','Cross-link validator in CI','#2838 · running'))}
  ${gcol('Done',2,gcard('PR','#72D699','Redirect checker, first pass','#2836 merged')+gcard('Question','#F9BB51','Where do redirect rules live?','redirects.yml'))}
  <div style="width:290px;display:flex;flex-direction:column;gap:10px"><div class="sec"><div class="sh"><h4>Criteria</h4><span class="q">1 of 3</span></div><div style="padding:0 16px 14px;display:flex;flex-direction:column;gap:11px;color:var(--fg2)"><div style="display:flex;gap:10px"><span style="color:var(--done)">${ico.check}</span>every redirect target resolves to a real heading</div><div style="display:flex;gap:10px"><span class="dot" style="margin:5px 3px;box-shadow:0 0 0 1.5px var(--fg4);background:none;width:10px;height:10px;border-radius:3px"></span>the cross-link validator runs in CI for assemblies</div><div style="display:flex;gap:10px"><span class="dot" style="margin:5px 3px;box-shadow:0 0 0 1.5px var(--fg4);background:none;width:10px;height:10px;border-radius:3px"></span>a moved page in the sample site keeps its anchors</div></div></div>
  <div class="sec"><div class="sh"><h4>GOAL.md</h4></div><div style="padding:0 16px 16px;color:var(--block)">3 changes wait for you</div></div></div>
 </div>${status('NORMAL','Goal · Anchors survive page moves')}</div>`}

/* ---------------- Autopilot ---------------- */
function atile(ic,c,name,desc,state,wk,sel){return `<div class="card" style="padding:16px;display:flex;flex-direction:column;gap:10px;min-height:150px;${sel?'box-shadow:inset 0 0 0 1.5px var(--fg4)':''}"><div style="display:flex;gap:10px;align-items:center"><span style="width:30px;height:30px;border-radius:9px;background:${c}22;color:${c};display:inline-flex;align-items:center;justify-content:center">${ic}</span><b style="font-size:14.5px">${name}</b></div><div class="fg2" style="line-height:1.5">${desc}</div><div style="margin-top:auto;display:flex;color:var(--fg3);font-size:12px"><span>${state}</span><span class="spacer"></span><span>${wk}</span></div></div>`}
function autopilot(){
 return `<div class="app">${topbar('Autopilot')}
 <div style="display:flex;align-items:center;gap:14px;padding:0 6px;flex:none"><span class="seg"><span class="on">Can do</span><span>Where <span class="fg4">5</span></span><span>Now <span class="fg4">5</span></span><span>Done <span class="fg4">53</span></span></span><span class="spacer"></span><span class="fg3">this week heed took <b style="color:var(--done)">53 things</b> off your hands</span></div>
 <div class="body"><div class="sec" style="flex:1;padding:14px"><div style="display:grid;grid-template-columns:repeat(3,1fr);gap:12px">
 ${atile(svg('<path d="M3.5 8.5 6.5 11.5 12.5 4.5"/>',16,'currentColor',1.8),'#67B0F9','Green','Review comments and failing checks go to the PR\'s agent; heed checks again after each push.','on in 2 of 5 repos · 2 ask','28 this week',1)}
 ${atile(svg('<path d="M8 13V6M4 4.5l4 2 4-2"/>',16,'currentColor',1.6),'#72D699','Merge','Merges a PR once it is green, by GitHub\'s auto-merge or heed\'s own rules.','on in 1 of 5 repos · 1 ask','13 this week')}
 ${atile(svg('<circle cx="8" cy="8" r="5"/><circle cx="8" cy="8" r="1.8"/>',16,'currentColor',1.5),'#C79EF7','Copilot','Hands merge conflicts and review comments to Copilot, so your agent\'s tokens aren\'t spent.','on in 2 of 5 repos','2 this week')}
 ${atile(svg('<circle cx="6" cy="6" r="2"/><circle cx="11" cy="7" r="1.6"/><path d="M2.5 12.5c.5-2 2-3 3.5-3s3 1 3.5 3"/>',16,'currentColor',1.4),'#5CE0C0','Reviewers','Asks the people, teams or Copilot you name to review once a PR is ready.','on in 3 of 5 repos','3 this week')}
 ${atile(svg('<path d="M4 4l8 8M12 4 4 12"/>',16,'currentColor',1.6),'#F9BB51','Cleanup','Removes worktrees idle for a while whose work is pushed; never dirty or unpushed work.','off','would remove 1')}
 ${atile(svg('<path d="M8 2.5 13.5 8 8 13.5 2.5 8z"/>',16,'currentColor',1.5),'#C9E27A','Goals','Puts each session on the goal it belongs to, and asks when it isn\'t sure.','on','1 this week')}
 ${atile(svg('<path d="M3 4.5h10M3 8h10M3 11.5h6"/>',16,'currentColor',1.5),'#A9AEB6','Summaries','Writes a summary of each piece of work and keeps every version of it.','on · 4 triggers','3 this week')}
 ${atile(svg('<path d="M13 8a5 5 0 1 1-1.6-3.7M13 2.5V5h-2.5"/>',16,'currentColor',1.5),'#7DD3FC','Continue','After a resume, tells agents that were mid-turn to carry on.','on','1 this week')}
 ${atile(svg('<path d="M3 13 11 5M10 3.5l2.5 2.5"/>',16,'currentColor',1.5),'#F59BC4','Names','Names sessions from what they turn out to be about.','on','2 this week')}
 </div></div>
 <div class="sec" style="width:400px"><div style="padding:18px 20px"><div style="display:flex;gap:12px;align-items:center"><span style="width:38px;height:38px;border-radius:11px;background:#67B0F922;color:#67B0F9;display:inline-flex;align-items:center;justify-content:center">${svg('<path d="M3.5 8.5 6.5 11.5 12.5 4.5"/>',20,'currentColor',1.8)}</span><div><b style="font-size:17px">Green</b><div class="fg3">gets a PR green without you in the loop</div></div></div>
 <div class="group" style="padding:20px 0 6px"><b>How it goes</b></div><div class="fg2" style="line-height:1.6;font-size:13px">A review comment or failing check arrives on a PR your session tracks. heed sends what is open to a helper in its own worktree, then checks again after each push. After three rounds without a new approval it stops and the PR shows stalled.</div>
 <div class="group" style="padding:18px 0 8px"><b>Where it is on</b></div><div style="display:flex;flex-wrap:wrap;gap:6px"><span class="chip c" style="--c:#72D699">docs-toolkit</span><span class="chip">docs-website · off</span><span class="chip c" style="--c:#72D699">editor-rules</span><span class="chip c" style="--c:#F9BB51">ingest · ask</span><span class="chip c" style="--c:#F9BB51">markgraph · ask</span></div>
 <div style="display:flex;gap:8px;margin-top:22px"><span class="btn">Turn on for docs-website</span><span class="btn g">All repos</span></div></div></div>
 </div>${status('NORMAL','Autopilot · Green')}</div>`}

/* ---------------- Insights ---------------- */
function stat(v,d,l,c){return `<div class="sec" style="flex:1;padding:16px 18px"><div style="display:flex;align-items:baseline;gap:8px"><span style="font-size:30px;font-weight:600;letter-spacing:-.02em">${v}</span><span style="color:${c};font-size:12.5px">${d}</span></div><div class="fg3" style="margin-top:2px">${l}</div></div>`}
function insights(){
 const S=(t,m,c)=>`<div class="row" style="align-items:center;padding:11px 14px;border-left:2px solid ${c};border-radius:6px;background:var(--raise);margin:5px 0"><div><div class="t">${t}</div><div class="m mono" style="font-size:11.5px">${m}</div></div></div>`;
 return `<div class="app">${topbar('Insights')}
 <div style="display:flex;align-items:center;gap:14px;padding:0 6px;flex:none"><span class="seg"><span class="on">Dashboard</span><span>History <span class="fg4">7</span></span><span>Ledger <span class="fg4">5</span></span><span>Mindmap</span><span>Standup</span><span>Audit</span></span><span class="spacer"></span><span class="seg"><span class="on">Week</span><span>4 weeks</span><span>12 weeks</span></span></div>
 <div style="padding:10px 8px 2px;flex:none"><div style="font-size:30px;font-weight:600;letter-spacing:-.02em">A good week: <span style="color:var(--done)">12 PRs merged</span>, 5 more than before.</div><div class="fg2" style="margin-top:4px">Your agents worked about 44 h and waited 21 min on your answers. 16 days in a row with something merged.</div></div>
 <div style="display:flex;gap:10px;flex:none">${stat('12','▲ 5','PRs merged','var(--done)')}${stat('≈44 h','▲ 36%','agent time, up to 3 at once','var(--done)')}${stat('7 m','▼ 3 m','your median answer to an agent','var(--done)')}${stat('$0.12','','reported cost per merged PR','var(--fg3)')}</div>
 <div class="body" style="min-height:0"><div class="sec" style="flex:1.6"><div class="sh"><h4>Shipped</h4><span class="q">12 merged · median 1 h 19 m from start to merge</span></div><div style="padding:0 14px;display:grid;grid-template-columns:1fr 1fr;gap:0 12px">
 ${S('Fix toc ordering <span class="fg4">#2810</span>','docs-toolkit · claude · 2 h 8 m · today','#C79EF7')}${S('Fix redirect typos <span class="fg4">#1912</span>','docs-website · claude · 39 m · fastest','#67B0F9')}${S('Bump spec tests to 0.17 <span class="fg4">#412</span>','editor-rules · claude · 1 h 3 m','#C9E27A')}${S('Spec runner timeouts <span class="fg4">#1006</span>','editor-rules · claude · 3 h 52 m','#C9E27A')}${S('Anchor ids survive moves <span class="fg4">#1009</span>','markgraph · claude · 1 h 16 m','#5CC8E0')}${S('Spec runner timeouts <span class="fg4">#1012</span>','docs-website · opencode · 2 h 36 m','#67B0F9')}</div></div>
 <div class="sec" style="flex:1"><div class="sh"><h4>Goals that moved</h4><span class="q">this week</span></div><div style="padding:0 16px;display:flex;flex-direction:column;gap:14px;color:var(--fg2)">
  <div style="display:flex;gap:12px;align-items:center"><span class="mono" style="width:30px;height:30px;border-radius:50%;box-shadow:inset 0 0 0 2px #72D699;font-size:10px;display:flex;align-items:center;justify-content:center;color:#72D699">10</span><span style="color:var(--fg)">One docs nav model</span><span class="spacer"></span><span>done</span></div>
  <div style="display:flex;gap:12px;align-items:center"><span class="mono" style="width:30px;height:30px;border-radius:50%;box-shadow:inset 0 0 0 2px #F9BB51;font-size:10px;display:flex;align-items:center;justify-content:center;color:#F9BB51">5.6</span><span style="color:var(--fg)">Anchors survive page moves</span><span class="spacer"></span><span>15 steps</span></div>
  <div style="display:flex;gap:12px;align-items:center"><span class="mono" style="width:30px;height:30px;border-radius:50%;box-shadow:inset 0 0 0 2px #F97770;font-size:10px;display:flex;align-items:center;justify-content:center;color:#F97770">1.0</span><span style="color:var(--fg)">Sequence diagrams read cleanly</span><span class="spacer"></span><span>1 step</span></div></div>
  <div class="sh" style="padding-top:22px"><h4>Next up</h4></div><div style="padding:0 16px;color:var(--fg2);line-height:1.55">Anchors survive page moves still needs 2 criteria without evidence and code review 5.7 under 7.5.</div></div></div>
 <div class="body" style="flex:none;height:190px"><div class="sec" style="flex:1.6"><div class="sh"><h4>Your agents</h4><span class="q">merged of ended, time</span></div><div style="padding:0 18px;display:flex;flex-direction:column;gap:11px;color:var(--fg2)">
  ${['claude|8 of 8|34 h|100|#72D699','codex|3 of 3|3 h|100|#72D699','opencode|1 of 4|≈8 h|25|#F9BB51'].map(x=>{const [n,m,t,p,c]=x.split('|');return `<div style="display:flex;gap:14px;align-items:center"><span style="width:80px;color:var(--fg)">${n}</span><div class="bar"><i style="width:${p}%;background:${c}"></i></div><span class="fg3" style="width:60px;text-align:right">${m}</span><span class="fg3" style="width:44px;text-align:right">${t}</span></div>`}).join('')}</div></div>
 <div class="sec" style="flex:1"><div class="sh"><h4>Where the time went</h4><span class="q">by repo</span></div><div style="padding:0 18px;display:flex;flex-direction:column;gap:11px;color:var(--fg2)">
  ${['docs-toolkit|32 h|100|#C79EF7','markgraph|≈7 h|22|#5CC8E0','editor-rules|4 h|13|#C9E27A'].map(x=>{const [n,t,p,c]=x.split('|');return `<div style="display:flex;gap:14px;align-items:center"><span style="width:100px;color:var(--fg)">${n}</span><div class="bar"><i style="width:${p}%;background:${c}"></i></div><span class="fg3" style="width:44px;text-align:right">${t}</span></div>`}).join('')}</div></div></div>
 ${status('NORMAL','Insights · Dashboard')}</div>`}
const BOARDS={sessions:()=>sessions(false),hint:()=>sessions(true),browse,worktrees,goals,autopilot,insights};
