export const officeCss = `
/* Thanh điều hướng. Nội dung riêng chỉ hiện trong dự án. */
.side { flex:none; width:234px; overflow:auto; }
.brand strong { font-size:19px; letter-spacing:-.4px; }
.brand { padding:6px 10px 22px; }
.nav { padding-bottom:18px; }
.nav button,.of-row,.of-between,.of-action,.of-end,.of-state { display:flex; align-items:center; gap:9px; }
.nav button { width:100%; min-height:42px; font-weight:500; line-height:1.35; overflow-wrap:anywhere; }
#office-nav button { margin-bottom:2px; }
#office-nav button:last-child { color:var(--accent); }
.nav-caption,.of-eyebrow { font-size:11px; font-weight:700; letter-spacing:1.35px; text-transform:uppercase; }
.nav-caption { color:var(--muted); margin:20px 12px 8px; }
.of-icon { width:18px; height:18px; stroke:currentColor; stroke-width:1.75; stroke-linejoin:round; stroke-linecap:round; fill:none; flex:none; }
#toggle-nav { display:none; margin-left:auto; }
.main:has(.office) .top { max-width:1192px; margin:auto; padding:24px 36px 16px; gap:12px; }
.main:has(.office) .top h2 { font-size:23px; letter-spacing:-.6px; overflow-wrap:anywhere; }
.main:has(.office) .top button { flex:none; }
#content:has(.office) { padding:6px 36px 36px; }
.office { margin:auto; max-width:1120px; gap:20px; container-type:inline-size; }
.office,.of-dialog { overflow-wrap:anywhere; }
.office h3,.of-dialog h3 { font-size:17px; line-height:1.35; letter-spacing:-.35px; margin:0; font-weight:650; }
.office button:not(.btn),.of-dialog button:not(.btn) { color:inherit; font:inherit; text-align:left; cursor:pointer; padding:0; border:none; background:none; }
.office .btn,.of-dialog .btn { font-size:14px; font-weight:550; min-height:39px; }
.office .btn.primary,.of-dialog .btn.primary { background:#5148db; border-color:#5148db; }
.office .btn.primary:hover,.of-dialog .btn.primary:hover { background:#443ac2; }
.of-action { justify-content:center; }
.of-row,.of-between,.of-end { flex-wrap:wrap; }
.of-between { justify-content:space-between; }
.of-end { justify-content:flex-end; }
.of-grow { flex:1; min-width:0; }
.of-muted,.of-copy,.of-hint { color:var(--muted); font-size:13px; line-height:1.55; }
.of-muted .of-icon { width:15px; height:15px; }
.of-copy { white-space:pre-wrap; font-size:14px; }
.of-number { background:var(--card); padding:1px 8px; color:var(--muted); border:1px solid var(--line); border-radius:7px; font-size:12px; font-weight:600; }
.office .of-tile,.of-dialog { display:block; background:var(--card); border:1px solid var(--line); border-radius:16px; box-shadow:0 2px 4px #14174704; }
.office button.of-tile { border:1px solid var(--line); background:var(--card); transition:box-shadow .16s,border-color .16s; }
.office button.of-tile:hover { border-color:var(--accent); box-shadow:0 5px 20px #24268d12; }
.of-hero { position:relative; display:flex; justify-content:space-between; align-items:center; overflow:hidden; border-radius:18px; isolation:isolate; background:radial-gradient(ellipse at 82% 85%,#827cff 0%,transparent 48%),linear-gradient(102deg,#252856,#39358a 52%,#5946d1); color:#fff; min-height:196px; }
.of-hero::before { content:""; position:absolute; inset:0; z-index:-1; background:radial-gradient(#d8e9ff5e 1px,transparent 1.3px) center / 21px 21px; mask-image:linear-gradient(90deg,transparent 29%,#000 100%); }
.of-info { padding:26px 0 30px 34px; }
.of-eyebrow { display:flex; align-items:center; gap:10px; color:#e5e6ff; font-size:12px; }
.of-stats { display:flex; margin-top:22px; }
.of-stat { display:grid; gap:4px; font-size:14px; color:#e1e2ff; }
.of-stat strong { font-size:36px; line-height:1.15; font-weight:620; color:white; font-variant-numeric:tabular-nums; }
.of-stat + .of-stat { margin-left:clamp(16px,3cqw,44px); padding-left:clamp(16px,3cqw,44px); border-left:1px solid #dedcff40; }
.of-orbit { position:relative; display:grid; place-items:center; width:32%; align-self:stretch; z-index:-1; }
.of-orbit::before,.of-orbit::after { content:""; position:absolute; width:104%; aspect-ratio:2.3; border:1px solid #cfceff63; border-radius:50%; transform:rotate(-15deg); background:radial-gradient(circle at 86% 15%,#e9fcfe 2px,transparent 4px); }
.of-orbit::after { transform:rotate(22deg); width:85%; background:radial-gradient(circle at 8% 23%,#95e8fe 3px,transparent 5px); }
.of-orbit img { width:80%; max-width:226px; z-index:1; filter:drop-shadow(0 9px 12px #18196960); }
.of-grid { display:grid; grid-template-columns:repeat(3,minmax(0,1fr)); gap:17px; }
.of-grid .of-tile { min-width:0; }
.office button.of-project { display:flex; flex-direction:column; overflow:hidden; }
.sea,.tone-0 { --tint:#ff8a56; --shade:#c85224; }
.ship,.tone-1 { --tint:#2bc2a0; --shade:#008869; }
.personal,.tone-2 { --tint:#a78afa; --shade:#784cca; }
.folder,.tone-3 { --tint:#659ded; --shade:#346fc1; }
.of-picture,.of-symbol,.of-avatar { background:color-mix(in srgb,var(--tint) 20%,var(--card)); }
.of-picture { position:relative; display:grid; place-items:center; width:100%; height:135px; overflow:hidden; isolation:isolate; background-image:linear-gradient(120deg,#fff1,transparent),radial-gradient(#ffffff99 1.4px,transparent 1.6px); background-size:auto,24px 24px; }
.of-picture::before,.of-picture::after { position:absolute; content:""; background:color-mix(in srgb,var(--tint) 15%,transparent); width:125%; height:140%; border-radius:50%; bottom:-105%; left:-39%; z-index:-1; transform:rotate(12deg); }
.of-picture::after { left:15%; transform:rotate(-12deg); }
.of-picture img { height:110px; max-width:95%; }
.of-symbol { width:30px; height:30px; border-radius:9px; display:grid; place-items:center; flex:none; overflow:hidden; }
.of-symbol img { width:121%; }
.nav .of-symbol { margin-left:-5px; }
.of-body { padding:17px 19px; width:100%; flex:1; display:flex; flex-direction:column; gap:9px; }
.of-body h3 { font-size:19px; flex:1; }
.of-body .of-icon { color:var(--muted); }
.of-body .of-row { gap:6px; margin-bottom:8px; }
.of-numbers { margin-top:auto; border-top:1px solid var(--line); padding-top:13px; font-size:13px; gap:5px; }
.of-review { color:var(--warn); }
.of-round { background:var(--accent-soft); width:44px; height:44px; border-radius:13px; display:grid; place-items:center; color:var(--accent); flex:none; }
.of-round svg { width:22px; height:22px; }
.office button.of-library,.office .of-intro { display:flex; gap:16px; align-items:center; padding:20px; }
.of-intro .of-copy { max-height:108px; overflow:auto; }
.of-intro .of-symbol { width:62px; height:62px; border-radius:16px; }
.office button.of-record { display:flex; flex-direction:column; padding:20px; gap:12px; }
.of-record .of-between { width:100%; color:var(--muted); }
.of-record .of-copy { display:-webkit-box; -webkit-line-clamp:5; -webkit-box-orient:vertical; overflow:hidden; }
.of-tabs { display:flex; flex-wrap:wrap; gap:8px; border-bottom:1px solid var(--line); }
.office .of-tabs button { padding:8px 13px 12px; border-bottom:3px solid transparent; font-weight:550; color:var(--muted); }
.office .of-tabs button:hover { color:var(--accent); }
.office .of-tabs [aria-pressed=true] { border-color:var(--accent); color:var(--accent); }
.of-split { display:grid; align-items:start; grid-template-columns:minmax(0,1fr) minmax(268px,32%); gap:18px; }
.office .of-block,.of-form { display:flex; flex-direction:column; gap:16px; padding:21px; }
.of-split > * { min-width:0; }
.of-telegram .of-round { background:#e1f3ff; color:#087ebc; width:36px; height:36px; }
.of-command,.of-group-name { padding:12px 14px; border:1px solid var(--line); background:var(--bg); border-radius:10px; }
.of-command { font:13px/1.6 ui-monospace,Consolas,monospace; user-select:all; white-space:pre-wrap; }
.of-pair { display:flex; flex-wrap:wrap; align-items:center; gap:16px; }
.of-pair .of-grow { display:grid; gap:9px; min-width:min(195px,100%); }
.of-pair .qr { margin:0; width:min(148px,100%); height:auto; background:white; border-radius:10px; padding:0; }
.of-pair a { display:inline-flex; align-items:center; gap:5px; font-weight:600; color:var(--accent); }
.of-empty { display:grid; gap:10px; justify-items:center; text-align:center; padding:60px 12px; }
.of-leader { display:flex; gap:9px; align-items:center; background:var(--accent-soft); border-radius:10px; padding:10px; }
.of-leader img { width:54px; }
.office button.of-person,.office button.of-task { display:flex; align-items:center; gap:12px; width:100%; }
.office button.of-task { padding:16px 0; border-top:1px solid var(--line); flex-wrap:wrap; }
.of-task .of-grow { min-width:90px; }
.of-task .of-icon,.of-person .of-icon { color:var(--muted); width:16px; }
.office button.of-task:hover,.office button.of-person:hover { color:var(--accent); }
.of-state,.of-chip { border-radius:7px; font-size:12px; font-weight:550; padding:4px 9px; color:var(--muted); background:var(--bg); }
.of-chip,.of-state.doing { color:var(--accent); background:var(--accent-soft); }
.of-state.done { color:var(--good); background:var(--good-bg); }
.of-state.review { color:var(--warn); background:var(--warn-bg); }
.of-avatar { width:36px; height:36px; border-radius:50%; display:grid; place-items:center; font-weight:650; color:color-mix(in srgb,var(--shade),var(--text) 45%); flex:none; }
.of-filter select { width:auto; }
.of-hint { padding:12px 14px; background:var(--accent-soft); color:var(--text); border-radius:10px; }
.of-dialog { margin:auto; width:min(490px,95vw); color:var(--text); padding:0; box-shadow:0 20px 65px #1015313d; }
.of-dialog:not([open]) { display:none; }
.of-dialog::backdrop { background:#10143070; }
.of-form .of-between { flex-wrap:nowrap; align-items:flex-start; }
.of-form h3 { font-size:19px; }
.of-dialog button.of-x { width:34px;height:34px;display:grid;place-items:center;border-radius:7px;background:var(--bg);flex:none; }
.of-error:empty { display:none; }
.of-error { color:var(--bad); font-size:13px; }
.of-field { display:grid; gap:6px; font-weight:550; }
.of-form .field { font-weight:400; padding:9px 10px; min-width:0; resize:vertical; }
.of-form fieldset { border:1px solid var(--line); border-radius:10px; min-width:0; margin:0; }
.of-options { display:grid; grid-template-columns:1fr 1fr; gap:7px; }
.of-options label { cursor:pointer; display:flex; align-items:center; font-size:13px; gap:5px; }
.of-options input { accent-color:var(--accent); }
/* Trợ lý dự án. */
.tm-grid { display:grid; grid-template-columns:repeat(2,minmax(0,1fr)); gap:17px; }
.office .tm-card { display:flex; flex-direction:column; gap:10px; padding:20px; min-width:0; }
.tm-head { flex-wrap:nowrap; align-items:flex-start; }
.tm-head .of-avatar { width:46px; height:46px; font-size:19px; }
.office button.tm-name:hover h3,.office button.tm-link { color:var(--accent); }
.tm-clip { display:-webkit-box; -webkit-line-clamp:2; -webkit-box-orient:vertical; overflow:hidden; }
.tm-foot { margin-top:auto; padding-top:4px; }
.tm-pill { flex:none; border-radius:7px; font-size:12px; font-weight:550; padding:4px 9px; color:var(--muted); background:var(--bg); }
.tm-pill.good { color:var(--good); background:var(--good-bg); }
.tm-pill.warn { color:var(--warn); background:var(--warn-bg); }
.tm-pill.bad { color:var(--bad); background:var(--bad-bg); }
.tm-pill.work { color:var(--accent); background:var(--accent-soft); }
.office button.tm-add { display:grid; place-content:center; justify-items:center; gap:8px; text-align:center; min-height:150px; padding:20px; border:1px dashed var(--muted); border-radius:16px; }
.tm-add .of-row { color:var(--accent); font-size:16px; }
.office button.tm-add:hover { border-color:var(--accent); }
.tm-line { padding:12px 0; border-top:1px solid var(--line); flex-wrap:nowrap; }
.tm-list { max-height:46vh; overflow:auto; }
.tm-split { grid-template-columns:minmax(0,1fr) minmax(250px,30%); }
.tm-log { display:flex; flex-direction:column; gap:14px; max-height:calc(100vh - 330px); min-height:260px; overflow:auto; }
.tm-log .say.me { align-self:flex-end; }
.tm-turn { display:flex; gap:12px; align-items:flex-start; }
.tm-reply { display:flex; flex-direction:column; gap:10px; }
.tm-answer { white-space:pre-wrap; overflow-wrap:anywhere; padding-top:6px; }
.tm-busy { display:grid; gap:4px; color:var(--muted); padding-top:6px; }
.tm-busy div:nth-last-child(2) { color:var(--text); }
.tm-box { display:grid; gap:8px; padding:14px 16px; border-radius:12px; background:var(--bg); }
.tm-box ul { margin:0; padding-left:18px; }
.tm-box.ask { background:var(--warn-bg); }
.tm-box.ask > strong { color:var(--warn); }
.tm-file { flex-wrap:nowrap; }
.tm-note { color:var(--muted); font-size:13px; }
.tm-code { font:13px/1.6 ui-monospace,Consolas,monospace; white-space:pre-wrap; overflow-wrap:anywhere; max-height:220px; overflow:auto; margin:0; }
.tm-send { display:flex; gap:10px; align-items:flex-end; border-top:1px solid var(--line); padding-top:14px; }
.tm-send .field { flex:1; }
.tm-buttons { display:grid; gap:6px; }
.tm-side { display:grid; gap:14px; }
.office .tm-panel { padding:16px 18px; gap:10px; }
.tm-panel .btn.ghost { border-color:transparent; color:var(--accent); min-height:0; padding:2px 4px; }
.office .tm-item { display:block; width:100%; }
.tm-item strong { font-weight:550; }
.office button.tm-item:hover strong { color:var(--accent); }
.tm-grant { flex-wrap:nowrap; }
.tm-grant .tm-code { max-height:64px; }
.tm-wide { width:min(760px,95vw); }
.tm-diff { font:13px/1.55 ui-monospace,Consolas,monospace; max-height:58vh; overflow:auto; border:1px solid var(--line); border-radius:10px; padding:8px 0; }
.tm-row { white-space:pre-wrap; padding:0 12px; }
.tm-row.plus { background:var(--good-bg); color:var(--good); }
.tm-row.minus { background:var(--bad-bg); color:var(--bad); }
.tm-row.gap { color:var(--muted); }
.tm-check { display:flex; gap:8px; align-items:flex-start; }
.tm-auto { display:grid; gap:10px; }
@container (max-width:780px) { .tm-grid,.tm-split { grid-template-columns:1fr; } .tm-log { max-height:none; } }
@container (max-width:815px) {
  .of-grid { gap:12px; }
  .of-picture { height:110px; }
  .of-picture img { width:80%; }
  .of-body { padding:14px; }
  .of-info { padding-left:22px; }
  .of-stat + .of-stat { margin-left:14px; padding-left:14px; }
  .of-hero { min-height:166px; }
  .office .of-block { padding:15px; }
  .of-split { grid-template-columns:minmax(0,1fr) minmax(235px,34%); gap:12px; }
}
@container (max-width:680px) {
  .of-grid,.of-split { grid-template-columns:1fr; }
  .office button.of-project { flex-direction:row; }
  .of-picture { width:30%; height:auto; min-height:130px; }
  .of-picture img { width:96%; height:auto; }
  .of-hero { min-height:155px; }
  .of-stat { font-size:12px; }
  .of-stat strong { font-size:28px; }
  .of-orbit { width:25%; }
  .of-stat + .of-stat { margin-left:10px; padding-left:10px; }
  .of-intro { flex-wrap:wrap; }
  .of-intro .of-grow { min-width:145px; }
  .of-tabs { gap:2px; }
  .office .of-tabs button { padding:10px 6px; }
}
@container (max-width:475px) {
  .of-info { padding:20px 14px; width:100%; }
  .of-orbit { position:absolute; top:1px; right:7px; width:79px; }
  .of-stats { margin-top:25px; justify-content:space-between; }
  .of-stat + .of-stat { margin-left:0; padding-left:8px; }
  .of-stat { font-size:11px; }
  .of-stat strong { font-size:23px; }
  .of-body { padding:12px; gap:5px; width:68%; }
  .of-body .of-row { margin-bottom:3px; }
  .of-numbers { padding-top:7px; }
  .of-picture { min-height:116px; }
  .of-body h3 { font-size:16px; }
  .of-dot { display:none; }
  .of-tabs { display:grid; grid-template-columns:1fr 1fr; }
  .office .of-tabs button { justify-content:center; }
  .office button.of-library { padding:14px; gap:10px; }
}
@media(max-width:800px) {
  #app { flex-direction:column; }
  #toggle-nav { display:block; }
  .side { width:100%; border-bottom:1px solid var(--line); padding:8px 14px; max-height:80vh; }
  .side:not(.expanded) :is(.nav,.side-foot) { display:none; }
  .brand { padding:0; }
  .side .nav { margin-top:14px; }
  #content:has(.office),.main:has(.office) .top { padding:14px; }
  .main:has(.office) .top h2 { font-size:19px; }
  .main:has(.office) .top { padding-bottom:0; }
  .of-form .field { font-size:16px; }
}
`;
