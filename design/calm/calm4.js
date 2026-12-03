/* heed · calm, round 4: keyboard-native Settings, quick-settings popover. Fixture names only. */
function withStatus(html,st){return html.replace(/<\/div>\s*$/,`<div style="padding:0 10px 10px;flex:none">${st}</div></div>`)}
function settingsFocus(){
 const rows=[
  srow2({t:'Default agent',d:'The agent Start work picks when nothing else does.',ctl:sel('claude')}),
  srow2({t:'Resume on launch',d:'Ask lists the sessions that were open; Always resumes them; Never starts empty.',ctl:segc(['Ask','Always','Never'],0)}).replace(/class="setrow\s*"/,'class="setrow focus"'),
  srow2({t:'Continue prompt',d:'Typed into a resumed session that was mid-turn, once idle. Empty turns it off.',ctl:txt('Continue where you left off.',280),mod:1}),
  srow2({t:'Shell split',d:'New sessions open a shell beside the agent; off is one pane.',ctl:tg(0)}),
  srow2({t:'Name sessions',d:'Heed names each session from what it is doing; a title you give it stays.',ctl:tg(1)})];
 const html=setWindow('Settings','General',['Sessions','Outside the window'],pageHead('General','How sessions start and come back, and what heed shows outside its window.')+setsec('Sessions',rows)+setsec('Outside the window',[srow2({t:'Menu bar item',d:'How many sessions need you, those sessions, Start work and Open Heed.',ctl:tg(1)})]));
 return withStatus(html,status('NORMAL','Settings · General · Resume on launch','<span>h l change</span><span>/ search</span>'))}
function settingsSearch(){
 const res=(path,row)=>`<div style="margin-bottom:18px"><div class="fg3" style="font-size:12px;margin:0 4px 7px">${path}</div><div class="card" style="padding:0;overflow:hidden">${row}</div></div>`;
 let html=setWindow('Settings','General',null,pageHead('Search','3 settings match “resume”. Changes apply here, in place.')
  +res('Heed <span class="fg4">›</span> General <span class="fg4">›</span> Sessions',srow2({t:'Resume on launch',d:'Ask lists the sessions that were open; Always resumes them; Never starts empty.',ctl:segc(['Ask','Always','Never'],0)}).replace(/class="setrow\s*"/,'class="setrow focus"'))
  +res('Heed <span class="fg4">›</span> General <span class="fg4">›</span> Sessions',srow2({t:'Continue prompt',d:'Typed into a <b>resumed</b> session that was mid-turn, once idle. Empty turns it off.',ctl:txt('Continue where you left off.',280),mod:1}))
  +res('Agents <span class="fg4">›</span> Agents',srow2({t:'Resume command',d:'How heed resumes a <b>closed</b> agent session, per agent.',ctl:sel('claude --resume')})));
 html=html.replace('<div class="field">','<div class="field on">').replace('<span style="flex:1">Search settings</span>','<span style="flex:1;color:var(--fg)">resume</span><span style="width:1.5px;height:15px;background:var(--filter)"></span><span class="fg4 mono" style="font-size:11px;margin-left:8px">3</span>');
 return withStatus(html,status('FILTER','Settings · search “resume”','<span>⏎ keep</span><span>⎋ clear</span>'))}
function quickPop(){
 const base=sessions({}).replace(/<\/div>\s*$/,'');
 const pop=`<div style="position:absolute;z-index:20;left:1030px;top:446px;width:376px;background:#1C1F24;border-radius:16px;padding:14px 16px 14px;box-shadow:0 20px 56px #000d,inset 0 0 0 1px var(--hair2)">
 <div style="position:absolute;top:-6px;left:92px;width:12px;height:12px;background:#1C1F24;transform:rotate(45deg);box-shadow:-1px -1px 0 var(--hair2)"></div>
 <div style="display:flex;align-items:center;gap:9px"><span style="color:var(--busy);display:inline-flex">${HAND}</span><b style="font-size:14px">Make it green</b><span class="fg3 mono" style="font-size:12px">docs-toolkit #2841</span></div>
 <div class="fg2" style="margin:8px 0 12px;line-height:1.5;font-size:12.5px">Heed will <b>not</b> start this on its own here: <span class="mono">green = ask</span>. The button always works.</div>
 <div style="display:flex;align-items:center;gap:10px;margin-bottom:12px"><span style="width:84px;color:var(--fg2)">Level</span><span class="seg"><span style="display:inline-flex;gap:6px;align-items:center">${HAND}Off</span><span class="on" style="display:inline-flex;gap:6px;align-items:center">${HAND}Ask</span><span style="display:inline-flex;gap:6px;align-items:center">${AUTO}Auto</span></span></div>
 <div style="display:flex;align-items:center;gap:10px;margin-bottom:12px"><span style="width:84px;color:var(--fg2)">Applies to</span>${sel('docs-toolkit only')}</div>
 <div style="display:flex;align-items:center;gap:10px;margin-bottom:14px"><span style="width:84px;color:var(--fg2)">Max rounds</span>${stp(3)}<span class="fg3" style="font-size:12px;margin-left:4px">then it shows stalled</span></div>
 <div style="display:flex;align-items:center;gap:10px;padding-top:12px;border-top:1px solid var(--hair)"><span class="btn blue sm">${HAND} Make it green now</span><span class="spacer"></span><span class="btn s sm" style="color:var(--busy)">More in Settings ›</span></div></div>`;
 return base+pop+'</div>'}
Object.assign(BOARDS,{'settings-focus':settingsFocus,'settings-search':settingsSearch,'quick-settings':quickPop});
