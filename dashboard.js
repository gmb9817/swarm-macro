"use strict";
if (window.chrome?.webview && location.hostname === "127.0.0.1") {
  const chromeBar = document.querySelector(".chrome");
  chromeBar.classList.add("native-frame");
  const controls = document.createElement("div");
  controls.className = "window-buttons";
  const paths={
    minimize:"M2.5 8.5h11",
    maximize:"M3 2.5h10a.5.5 0 0 1 .5.5v10a.5.5 0 0 1-.5.5H3a.5.5 0 0 1-.5-.5V3a.5.5 0 0 1 .5-.5Z",
    restore:"M5.5 4.5v-2h8v8h-2M2.5 5.5h8v8h-8Z",
    close:"M3 3l10 10M13 3 3 13"
  };
  const bridge=window.chrome.webview;
  for (const [action,title] of [["minimize","최소화"],["maximize","최대화 또는 복원"],["close","닫기"]]) {
    const button = document.createElement("button");
    button.type = "button";
    button.title = title;
    button.setAttribute("aria-label",title);
    button.dataset.windowAction=action;
    button.innerHTML='<svg aria-hidden="true" viewBox="0 0 16 16" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.25" stroke-linecap="round" stroke-linejoin="round"><path d="'+paths[action]+'"/></svg>';
    button.onclick = () => bridge.postMessage(action);
    controls.append(button);
  }
  chromeBar.append(controls);
  const maximizePath=controls.querySelector('[data-window-action="maximize"] path');
  bridge.addEventListener?.("message",({data})=>{
    if(data==="maximized" || data==="normal")
      maximizePath.setAttribute("d",data==="maximized"?paths.restore:paths.maximize);
  });
  bridge.postMessage("window-state");
  chromeBar.addEventListener("mousedown", event => {
    if (event.button || event.target.closest("button, .rail, input, select")) return;
    event.preventDefault();
    window.chrome.webview.postMessage(event.detail === 2 ? "maximize" : "drag");
  });
}
const dashboardTranslations = {
  BlueBerry:"블루베리", StrawBerry:"딸기", CloudVial:"구름병", AntPass:"개미 패스",
  Default:"기본 순서", Polar:"북극곰", Story:"정규 퀘스트", Black:"검은곰", Brown:"갈색곰", Bucko:"벅코 벌", Riley:"라일리 벌",
  Blue:"파랑", Red:"빨강", Mountain:"산꼭대기", "At Hive":"벌집에서", Gathering:"채집 중",
  Attacking:"전투 중", Microconverter:"마이크로 컨버터", Whirligig:"바람개비", Enzymes:"효소",
  GatherStart:"채집 시작 시", Snowflake:"눈송이", Off:"끄기", Deeplink:"앱에서 열기",
  Browser:"브라우저", ToSlot:"지정한 벌집", "To Slot":"지정한 벌집", Detect:"빈자리 탐색",
  Basic:"기본", Silver:"실버", Golden:"골든", Diamond:"다이아몬드", Supreme:"슈프림",
  Full:"완전히 자라면", Timed:"시간 지정", "30 mins":"30분", "1 hour":"1시간", "":"선택 안 함",
  Random:"무작위", Ignore:"건너뛰기", Upper:"위", Lower:"아래"
};
for (let i=2;i<=6;i++) dashboardTranslations[i+" hours"] = i+"시간";
const returnNames = {Walk:"걸어서", Reset:"리셋", Whirligig:"바람개비"};
function fieldSummary(row) {
  const e = row.engine || {};
  const turn = e.FieldRotateDirection === "Left" ? "왼쪽" : e.FieldRotateDirection === "Right" ? "오른쪽" : "";
  const details = [returnNames[e.FieldReturnType],turn ? turn+" "+e.FieldRotateTimes+"회" : "",
    !["stationary","Kettle"].includes(row.pattern) && e.FieldPatternReps ? "너비 "+e.FieldPatternReps : ""];
  return details.filter(Boolean).map(item=>" · "+item).join("");
}

function dashboardGroup(section,key,title) {
  if (section === "Shrine") return ["바람 신사 · 수량이나 횟수가 0이면 건너뜀","engine-group shrine"];
  if (section === "Collect") {
    if (key.startsWith("Stinger")) return ["사악한 벌","engine-group"];
    if (key === "MonsterRespawnTime") return ["공통 재등장 보정","engine-group"];
    if (key.startsWith("Bugrun")) return ["일반 몬스터","engine-group"];
    return ["보스","engine-group"];
  }
  if (section === "Boost") {
    if (key.endsWith("BoosterCheck")) return ["부스트 채집 대상 밭","engine-group"];
    if (key.startsWith("Hotbar")) return ["핫바 자동 사용","engine-group hotbar"];
    if (key.startsWith("AFBDice")) return ["주사위","engine-group"];
    if (key.startsWith("AFBGlitter")) return ["글리터","engine-group"];
    if (/^FieldBooster|AFBField/.test(key)) return ["필드 부스터","engine-group"];
    return ["부스트 동작","engine-group"];
  }
  if (section === "Settings") return [/Server|Reconnect|ClaimMethod|PublicFallback/.test(key) ? "재접속과 서버" : "이동과 변환","engine-group"];
  if (section.startsWith("Slot ")) return ["순서 "+key.match(/Cycle(\d+)/)[1],"engine-group cycle"];
  return [title,"engine-group"];
}

let collection = "dispensers";
function selectCollection(name = collection) {
  collection = name;
  for (const button of document.querySelectorAll(".collect-nav button"))
    button.setAttribute("aria-current",String(button.dataset.group === name));
  for (const section of document.querySelectorAll("#collect-grid .collect-group"))
    section.hidden = section.id !== "collect-group-"+name;
}
const bugRoutes = [
  ["Spider","거미밭",5],
  ["Ladybugs","딸기밭 · 버섯밭 · 클로버밭",0],
  ["RhinoBeetles","클로버밭 · 파란 꽃밭 · 대나무밭 · 파인애플밭",0],
  ["Mantis","파인애플밭 · 소나무숲",10],
  ["Werewolf","호박밭",15],
  ["Scorpions","장미밭",15]
];

function buildBugrun() {
  const form = $("engine-options-form");
  const list = $("bugrun-list");
  for (const [kind,route] of bugRoutes) {
    const row = document.createElement("div");
    row.className = "bug-row";
    row.dataset.kind = kind;
    const check = form.elements["Bugrun"+kind+"Check"];
    const loot = form.elements["Bugrun"+kind+"Loot"];
    if (!check || !loot) continue;
    check.setAttribute("form",form.id);
    loot.setAttribute("form",form.id);
    const destination = document.createElement("span");
    destination.textContent = route;
    const cooldown = document.createElement("span");
    cooldown.className = "bug-cooldown";
    loot.closest("label").querySelector("span").textContent = "보상 줍기";
    row.append(check.closest("label"),destination,cooldown,loot.closest("label"));
    list.append(row);
  }
  const interrupt = form.elements.BugrunInterruptCheck;
  if (interrupt) interrupt.closest("label").querySelector("span").textContent = "재등장하면 채집 도중에도 출발 (F1)";
}

function updateBugrun(runtime, bees, locked) {
  if (page !== "combat") return;
  let selected = 0, available = 0;
  const now = Math.floor(Date.now()/1000);
  const rows = $("bugrun-list").children;
  for (const row of rows) {
    const kind = row.dataset.kind;
    const minimum = bugRoutes.find(route=>route[0]===kind)[2];
    const enabled = row.querySelector("[name$=Check]").checked;
    const rate = $("engine-options-form").elements.MonsterRespawnTime?.valueAsNumber;
    const pair = runtime.bugrunTimers?.[kind];
    const ready = pair && Number.isInteger(rate) && rate>=0 && rate<=40 && runtime.phase==="ready"
      ? Number(pair[0])+Math.floor(pair[1]*(1-rate/100))+1 : runtime.bugrunReady?.[kind];
    const retry=Number(pair?.[2])||0;
    const remaining = Math.max(ready,retry) - now;
    const eligible = Number(bees) >= minimum && remaining <= 0;
    const cooldown = row.querySelector(".bug-cooldown");
    cooldown.textContent = Number(bees)<minimum ? "벌 "+minimum+"마리 필요"
      : eligible ? "출발 가능" : Number.isFinite(remaining) ? (retry>now && retry>=ready?"재시도 ":"")+clockText(remaining) : "시간 확인 중";
    cooldown.classList.toggle("available",eligible);
    row.querySelector("[name$=Loot]").closest("label").hidden = !enabled;
    if (enabled) selected++;
    if (enabled && eligible) available++;
  }
  $("run-bugs").disabled = locked || !available;
  $("all-bugs").disabled = locked;
  $("all-bugs").textContent = selected===rows.length ? "전체 해제" : "전체 선택";
  $("bugrun-ready").textContent = runtime.phase==="running" || runtime.phase==="paused"
    ? dashboardStatus(runtime) : selected ? selected+"종 선택 · 지금 출발 가능 "+available+"종" : "사냥할 몬스터를 선택하세요.";
}

function dashboardPage(name) {
  $("bugrun").hidden = name !== "combat";
  $("bugrun-list").replaceChildren();
  if (name === "combat") buildBugrun();
  document.body.dataset.page = name;
  $("restore-page").hidden = name==="gather" || name==="status";
  $("overview").hidden = name !== "gather";
  $("goals").hidden = name !== "gather";
  $("planter-live").hidden = name !== "planter";
  document.querySelector(".side").hidden = name !== "gather";
  $("engine-options-title").textContent = pages[name][0];
  if (name === "collect") selectCollection();
  if (name === "quest") {
    for (const label of $("preference-list").querySelectorAll("label")) {
      label.prepend(label.querySelector("input"));
      const note = document.createElement("span");
      note.className = "progress-note";
      label.append(note);
    }
  }
  if (name === "settings") refreshHive();
  for (const input of document.querySelectorAll("#engine-options-fields [name]")) {
    const key = input.name;
    const caption = input.closest("label").querySelector("span");
    if (key.startsWith("ShrineItem")) {
      for (const option of input.options) {
        if (option.value === "Sunflower") option.textContent="해바라기씨";
        if (option.value === "Pineapple") option.textContent="파인애플";
      }
    }
    if (/^Hotbar(Time|Max)/.test(key)) caption.textContent = key.includes("Time") ? "간격 (초)" : "최대 횟수";
    if (/^MSlot/.test(key)) caption.textContent = caption.textContent.replace(/^.*?회차\s*|^\d+번\s*·\s*/,"");
    if (key.endsWith("PlanterCheck") || key === "PlanterOfPlentyCheck") {
      const img = document.createElement("img");
      img.alt = "";
      img.src = "/planters/"+key.replace(/Check$/,"")+".png";
      caption.prepend(img);
    }
  }
  updateDependencies();
  renderMetrics();
}

function updateDependencies() {
  const form = $("engine-options-form");
  const mode = form.elements.PlanterMode?.value;
  let hint = $("manual-slot-hint");
  if (mode === "1") {
    if (!hint) {
      hint = document.createElement("p");
      hint.id = "manual-slot-hint";
      hint.setAttribute("role","status");
      hint.textContent = "수동 슬롯이 비어 있습니다. 자동 방문을 시작하려면 슬롯 1의 첫 회차에 화분과 밭을 모두 선택하세요.";
      form.elements.PlanterMode.closest("label").after(hint);
    }
    hint.hidden = ["Planter","Field"].every(key => {
      const value = form.elements["MSlot1Cycle1"+key]?.value;
      return value && value !== "None";
    });
  } else if (hint) hint.hidden = true;
  for (const input of form.querySelectorAll("[name]")) {
    const key = input.name;
    let hide = false;
    if (mode !== undefined && key !== "PlanterMode") {
      const manual = /^M(Slot|Harvest|Planter|GatherPlanterLoot|ConvertFullBagHarvest)/.test(key);
      hide = manual ? mode !== "1" : mode !== "2";
      if (key === "HarvestInterval" && (form.elements.AutomaticHarvestInterval?.checked || form.elements.HarvestFullGrown?.checked)) hide = true;
    }
    if (/^Hotbar(Time|Max)/.test(key)) {
      const unused = form.elements["HotbarWhile"+key.slice(-1)]?.value === "Never";
      input.closest("label").classList.toggle("unused",unused);
      input.disabled = unused || phase !== "ready";
    }
    if (/^AFB(Dice|Glitter)(Limit|Hotbar)/.test(key)) {
      hide = !form.elements[key.replace(/LimitEnable|Limit|Hotbar/,"Enable")]?.checked;
      if (key.endsWith("Limit") && !form.elements[key+"Enable"]?.checked) hide=true;
    }
    if (key.endsWith("BoosterCheck")) hide = !form.elements.BoostChaserCheck?.checked;
    if (key === "AFBHoursLimit") hide = !form.elements.AFBHoursLimitEnable?.checked;
    if (key === "KingBeetleBabyCheck" || key === "KingBeetleAmuletMode") hide = !form.elements.KingBeetleCheck?.checked;
    if (key === "TunnelBearBabyCheck") hide = !form.elements.TunnelBearCheck?.checked;
    if (key === "ChickTime") hide = !form.elements.CommandoCheck?.checked;
    if (key === "AutoFieldBoostRefresh") hide = !form.elements.AutoFieldBoostActive?.checked;
    if (key === "ShellAmuletMode" || key === "SnailTime") hide = !form.elements.StumpSnailCheck?.checked;
    if (/^FieldBooster[123]/.test(key)) hide = !form.elements.AFBFieldEnable?.checked;
    if (key.startsWith("Stinger") && key !== "StingerCheck") hide = !form.elements.StingerCheck?.checked;
    if (key.endsWith("Loot") && key.startsWith("Bugrun")) hide = !form.elements[key.replace("Loot","Check")]?.checked;
    if (key === "ConvertMins") hide = form.elements.ConvertBalloon?.value !== "Every";
    input.closest("label").hidden = hide;
  }
  for (const group of form.querySelectorAll("fieldset,details"))
    group.hidden = !group.querySelector("label:not([hidden])");
}

function layoutFieldEditor() {
  const e = editor.elements;
  $("calibration").hidden=!trackingPatterns.has(e.pattern.value) || !e.calibrated.checked;
  const stationary = e.pattern.value === "stationary";
  const tracking = trackingPatterns.has(e.pattern.value);
  const root = $("field-engine-options");
  const option = name => root.querySelector('[data-field-option="'+name+'"]');
  const kettle=e.pattern.value==="Kettle";
  e.size.closest("label").hidden = stationary || kettle;
  for (const name of ["FieldPatternReps","FieldPatternInvertLR","FieldPatternInvertFB","FieldDriftCheck"])
    option(name).closest("label").hidden = stationary || tracking || kettle;
  option("FieldRotateTimes").closest("label").hidden = option("FieldRotateDirection").value === "None";
  for (const name of ["FieldSprinklerDist","FieldRotateDirection","FieldRotateTimes","FieldReturnType","FieldPatternReps","FieldPatternShift","FieldPatternInvertFB","FieldPatternInvertLR","FieldDriftCheck"])
    if(!root.dataset.arranged)root.append(option(name).closest("label"));
  root.dataset.arranged="1";
  $("token-hint").textContent = e.calibrated.checked ? "현재 창 크기와 카메라 위치를 보정할 때와 같게 맞춰 주세요." : "밭에 도착하면 꽃칸 간격과 이동 범위를 자동으로 측정합니다. 인식 중에는 제자리에서 채집합니다.";
  if (e.pattern.value==="token" && e.calibrated.checked)
    $("token-hint").textContent="위치 오차만큼 이동 범위가 줄어듭니다. 보정할 때와 같은 창 크기와 시점을 사용하세요.";
  renderFieldMap(option);
}

function refreshHive() {
  for (const button of $("hive-slots").children)
    button.setAttribute("aria-pressed",String(button.value === settingsForm.elements.hive.value));
}

function initDashboard(schema,defaultFieldRow,rpc) {
  document.body.classList.add("desktop");
  for (const area of document.querySelectorAll(".main,.field-dialog,.collect-grid")) {
    let hideIndicator;
    area.addEventListener("scroll", () => {
      area.classList.add("scrolling");
      clearTimeout(hideIndicator);
      hideIndicator = setTimeout(() => area.classList.remove("scrolling"), 850);
    }, {passive:true});
  }
  $("queue-title").insertAdjacentHTML("afterend",'<span id="following-field"></span>');
  $("save-state").insertAdjacentHTML("afterend",'<button id="restore-page" type="button" class="button text" hidden>기본값 복원</button>');
  $("check-language").closest("ul").insertAdjacentHTML("beforeend",'<li>Roblox 화면<strong id="viewport"></strong></li><li>속도 보정<strong id="correction"></strong></li>');
  $("field-map").hidden=false;
  fieldDialog.addEventListener("close",()=>$("field-map").stop?.());
  new ResizeObserver(()=>$("field-map").redraw?.()).observe($("field-plan"));
  editor.addEventListener("input",event=>{
    if(event.target.dataset.fieldOption)renderFieldMap(name=>$("field-engine-options").querySelector('[data-field-option="'+name+'"]'));
  });
  editor.addEventListener("change",layoutFieldEditor);
  $("reset-field").onclick = () => {
    fillFieldEditor(defaultFieldRow(editor.elements.field.value));
    editorDirty = true;
    $("editor-title").textContent = "기본값 복원 · 저장하면 적용";
  };
  settingsForm.elements.hive.closest("label").insertAdjacentHTML("afterend",'<div class="hive-map"><strong>벌집 위치</strong><div id="hive-slots"></div><small><span>왼쪽 끝</span><span>대포 쪽 →</span></small></div>');
  settingsForm.elements.hive.closest("label").hidden = true;
  for(let id=6;id>=1;id--) {
    const button=document.createElement("button");
    button.className="button";
    button.type="button";
    button.value=id;
    button.textContent=id;
    button.setAttribute("aria-label",id+"번 벌집");
    button.onclick=()=>{
      settingsForm.elements.hive.value=id;
      refreshHive();
      settingsForm.requestSubmit();
    };
    $("hive-slots").append(button);
  }
  settingsForm.addEventListener("change",()=>settingsForm.requestSubmit());
  settingsForm.elements.language.value = localStorage.getItem("swarmLanguage") || "english";
  config.settings.language = settingsForm.elements.language.value;
  settingsForm.elements.language.onchange = () => localStorage.setItem("swarmLanguage",settingsForm.elements.language.value);
  $("monitor-trigger").textContent = "미니 창 ↗";
  $("monitor-trigger").removeAttribute("aria-expanded");
  $("monitor-trigger").removeAttribute("aria-controls");
  $("monitor-trigger").title = "게임 위에 표시되는 별도 상태창 열기";
  $("overview").innerHTML='<div id="live-info"></div><div id="metrics"></div><progress id="pack-meter" max="100" aria-label="가방 사용률"></progress>';
  $("reports").innerHTML='<div id="totals"></div><div id="chart"></div><div id="failure"></div>';
  $("failure").onclick=async event=>{
    if(!event.target.closest("button")) return;
    const data=await rpc("failure");
    const photo=document.createElement("img");
    photo.src="data:image/jpeg;base64,"+data.image;
    photo.alt="최근 오류 당시 Roblox 창";
    $("failure").append(photo);
    event.target.hidden=true;
  };
  mountSwarmChrome();
  setupSearch(schema);
  $("preference-list").addEventListener("change", renderMetrics);
  $("collect-grid").addEventListener("change",renderMetrics);
}

function setupSearch(schema) {
  const input=$("search"), results=$("results");
  const items=[];
  const add=(title,name,selector,group)=>items.push({title,name,selector,group});
  for(const [name,entry] of Object.entries(pages)) add(entry[0],name);
  for(const [group,data] of Object.entries(collectGroups))
    for (const [key,label] of data.items) add(label,"collect",'[data-collect="'+key+'"]',group);
  add("블렌더 자동 제작","collect","#blender-on","blender");
  for(const [key,title] of preferences.quest) add(title,"quest",'[data-pref="'+key+'"]');
  for(const [key,entry] of Object.entries(schema)) {
    const name={Boost:"boost",Shrine:"boost",Settings:"settings",Planters:"planter",Quests:"quest",Collect:"combat"}[entry.section];
    if (!name || name==="combat" && !/^(MonsterRespawnTime|ChickTime|SnailTime|Bugrun|Stinger|KingBeetle|TunnelBear|StumpSnail|Commando|CocoCrab)/.test(key)) continue;
    if (name==="quest" && !/Interrupt|Mins/.test(key)) continue;
    const selector={HiveSlot:"#hive-slots button",MoveSpeedNum:"[name=speed]",NewWalk:"[name=speedCorrection]"}[key];
    add(entry.label,name,selector || '[name="'+key+'"]');
  }
  add("목표 기반 채집","gather","#goals summary");
  add("수익 자동 최적화","gather","#goals summary");
  add("앱 업데이트","settings","#update-check");
  add("앱 언어","settings","#ui-language");
  add("화면 모드","settings","#ui-theme");
  input.oninput=()=>{
    results.replaceChildren();
    const term=input.value.trim().toLowerCase();
    results.hidden=!term;
    if(!term) return;
    const matches = items.filter(i=>i.title.toLowerCase().includes(term)||Appearance.english(i.title).toLowerCase().includes(term)||Appearance.japanese(i.title).includes(term));
    matches.sort((a,b)=>a.title.toLowerCase().indexOf(term)-b.title.toLowerCase().indexOf(term) || a.title.length-b.title.length);
    for(const item of matches.slice(0,8)){
      const button=document.createElement("button");
      button.textContent=pages[item.name][0]+" · "+item.title;
      button.onclick=()=>{
        openPage(item.name);
        if(item.group) selectCollection(item.group);
        results.hidden=true;
        input.value="";
        const target=item.selector && document.querySelector(item.selector);
        if(target?.offsetWidth) {
          target.scrollIntoView({block:"center"});
          target.focus();
        } else if(item.selector) toast("해당 기능의 사용 설정을 먼저 확인하세요.");
      };
      results.append(button);
    }
    if(!results.children.length) results.textContent="일치하는 설정이 없어요.";
  };
  input.onkeydown=e=>{
    if(e.key==="Escape") results.hidden=true;
    if(e.key==="Enter") results.querySelector("button")?.click();
  };
  document.addEventListener("click",event=>{if(!event.target.closest("#search-box")) results.hidden=true;});
}

const eventNames={Quest:"퀘스트",Story:"정규",Stationary:"제자리 채집",Center:"중앙",Bugrun:"버그런",Attacking:"전투",Looting:"보상 수집",Startup:"준비",UI:"화면 초기화",Begin:"시작",Macro:"매크로",Gathering:"채집",Traveling:"이동",Converting:"변환",Backpack:"가방",Hive:"벌집",Resetting:"재설정",Warning:"경고",Error:"오류",Collected:"수집 완료",Detected:"감지",End:"종료","Main Loop":"자동 진행",Stump:"그루터기밭","Wealth Clock":"풍요의 시계"};
const combatText = {
  "rhino beetles":"코뿔소딱정벌레", "blue flower":"파란 꽃밭", "coconut":"코코넛밭", "pepper":"고추밭", "sunflower":"해바라기밭", "dandelion":"민들레밭", "mountain top":"산꼭대기밭", "cactus":"선인장밭", "pine tree":"소나무숲",
  "ladybugs":"무당벌레", "werewolf":"늑대인간", "scorpions":"전갈", "mantis":"사마귀",
  "spider":"거미", "strawberry":"딸기밭", "mushroom":"버섯밭", "clover":"클로버밭",
  "bamboo":"대나무밭", "pineapple":"파인애플밭", "pumpkin":"호박밭", "rose":"장미밭"
};
const combatWords = new RegExp("\\b(?:"+Object.keys(combatText).join("|")+")\\b","gi");
function eventText(value) {
  if(Appearance.language==="en")return String(value||"");
  return String(value||"")
    .replace(combatWords, word=>combatText[word.toLowerCase()])
    .replace(/Waiting(?: ·|:)? (\d+) Seconds?/gi, "$1초 대기")
    .replace(/Backpack Emptied - Time:/g, "가방 변환 완료 ·")
    .replace(/Backpack Emptied|No confirmed gathering progress|Bag Limit|Return: Walk|Time Limit|Upper Left|Character|Ended|Limit|Time|\b(?:Pine Tree|Wealth Clock|Main Loop|[A-Za-z]+)\b/g,
    word=>eventNames[word]||({"Backpack Emptied":"가방 변환 완료","No confirmed gathering progress":"채집 진행 확인 실패","Bag Limit":"가방 한도","Return: Walk":"걸어서 복귀","Time Limit":"시간 한도","Upper Left":"왼쪽 위",Character:"캐릭터",Ended:"종료",Limit:"제한",Time:"소요"})[word]||word);
}
function dashboardStatus(runtime) {
  if (runtime.hunt) {
    const {phase, pursuit, recoveries} = runtime.hunt;
    if (phase==="roaming") return eventText(runtime.field)+" · 밭 순회 중 · 위치 복구 "+recoveries+"회";
    const label = {home:"시작점 복귀 중", outside:"반경 안의 토큰 대기", scanning:"토큰 탐색 중", pursuing:"토큰으로 이동 중", visual:"위치 확인", estimated:"이동 거리로 추정", waiting:"위치 재확인 중", returning:"제자리 채집 전환 중"}[phase];
    if (label) return eventText(runtime.field)+" · "+label+" · 토큰 추적 시도 "+pursuit+"회 · 위치 복구 "+recoveries+"회";
  }
  if (runtime.repeatTitle && runtime.repeatStep && runtime.state==="Gathering") {
    const step = runtime.beePetals || (Number.isInteger(runtime.petals) && runtime.petalGoal ? (runtime.petalGoal===50 ? "초록" : "분홍")+" 꽃잎 "+runtime.petals+"/"+runtime.petalGoal : "목표 "+runtime.repeatStep);
    return runtime.repeatTitle+" · "+step+" · "+eventText(runtime.field)+" 채집 중";
  }
  if (runtime.story && runtime.state==="Gathering" && runtime.objective?.startsWith("Story Quest")) {
    return runtime.story.split(" · ")[0]+" · "+eventText(runtime.field)+" 채집 중";
  }
  return eventText([runtime.state,runtime.objective].filter(Boolean).join(" · "));
}
let live={}, report={events:[],samples:[],stats:{}}, nextMetrics=0, previousEvents="";
function dashboardHasEvents(){return report.events.length>0;}
async function updateDashboard(runtime,rpc) {
  live=runtime;
  if(Date.now()<nextMetrics) return;
  nextMetrics=Date.now()+4500;
  try {
    report=await rpc("metrics");
    const last=report.events.at(-1);
    if(last && previousEvents!==last) {
      previousEvents=last;
      history=report.events.slice(-100).reverse().map(line=>({time:line.slice(0,8),message:eventText(line.slice(9))}));
      renderLogList("engine-history",100);
      renderLogList("log-list",5);
      $("log-empty").hidden=true;
    }
    renderMetrics();
  } catch {
    $("live-info").textContent="통계 연결 확인 중";
  }
}
function metricList(element,entries) {
  element.replaceChildren();
  for(const [name,value] of entries){
    const block=document.createElement("div");
    const title=document.createElement("span"), number=document.createElement("strong");
    title.textContent=name;
    number.textContent=value;
    block.append(title,number);
    element.append(block);
  }
}
function summarizeReturns(events) {
  let trips=0, success=0, pending=false, resets=0, travel=0, since;
  for(const line of events) {
    const [h,m,s]=line.slice(0,8).split(":").map(Number);
    const time=h*3600+m*60+s;
    if(since!==undefined) {travel+=(time-since+86400)%86400;since=undefined;}
    if(line.includes("Traveling:")) since=time;
    // Alignment and portal recovery are legs of the same return.
    if(/Traveling: Hive\s*$/.test(line) && !pending) {trips++;pending=true;}
    if(line.includes("Resetting:")) {resets++;pending=false;}
    if(pending && (line.includes("End: Macro") || line.includes("Gathering:"))) pending=false;
    if(pending && line.includes("Converting: Backpack Emptied")) {success++;pending=false;}
  }
  const hasRun=events.some(line=>line.includes("Begin: Macro"));
  const returns=trips-Number(pending);
  return {returns,success,resets,travel,hasRun};
}
function renderMetrics() {
  if(!$("live-info")) return;
  const now=Date.now()/1000;
  $("following-field").textContent=config.queue.length>1 ? "다음 밭 · "+$("next-field").textContent : "";
  $("viewport").textContent=live.viewport || "연결 대기";
  const speed=report.speed?.split(",");
  $("correction").textContent=!config.settings.speedCorrection ? "꺼짐" : speed?.length===2 && live.phase==="running" ? "가속 ×"+speed[0]+" · "+speed[1] : "사용 · 이동 시 측정";
  const runs=[...new Set(report.samples)].map(line=>line.split(",").map(Number)).filter(row=>row.length===5 && row.every(Number.isFinite) && row[4]>=10 && row[3]>=0 && row[3]<=row[4]);
  const samplePid=live.phase==="ready" ? runs.at(-1)?.[1] : live.pid;
  const samples=runs.filter(row=>row[1]===samplePid);
  const first=samples[0], last=samples.at(-1);
  const duration=last ? last[0]-first[0] : 0;
  const fresh=last && now-last[0]<50;
  const fmt=n=>Number.isFinite(n) ? Math.round(n).toLocaleString("ko-KR") : "—";
  const gain=duration>0 ? last[2]-first[2] : NaN;
  const pack=fresh && last[4] ? last[3]*100/last[4] : live.phase==="running" ? Number(live.pack) : NaN;
  $("live-info").textContent=live.phase==="running" ? dashboardStatus(live) : live.phase==="paused" ? "일시정지" : last ? "마지막 채집 기록" : "실행 후 측정 시작";
  metricList($("metrics"),[["보유 꿀",fresh?fmt(last[2]):"—"],["꿀 순증가",fmt(gain)],["예상 꿀 / 시간",duration>=60?fmt(gain*3600/duration):"—"],["꽃가루 · 가방",fresh?fmt(last[3])+" / "+fmt(last[4]):Number.isFinite(pack)?fmt(pack)+"%":"—"]]);
  $("pack-meter").value=Number.isFinite(pack)?pack:0;
  const events=report.events.slice(Math.max(0,report.events.findLastIndex(line=>line.includes("Begin: Macro"))));
  const {returns,success,resets,travel,hasRun}=summarizeReturns(events);
  const sessionTime=n=>hasRun ? clockText(n||0) : "—";
  metricList($("totals"),[["채집",sessionTime(live.gather)],["이동 · 로그 기준",sessionTime(travel)],["변환",sessionTime(live.convert)],["복귀 후 변환 완료",returns?Math.round(100*success/returns)+"% ("+success+"/"+returns+")":"—"],["캐릭터 재설정",hasRun?resets+"회":"—"],["퀘스트 완료",hasRun?fmt(live.quests):"—"]]);
  const buckets=new Map();
  for(let i=1;i<samples.length;i++){
    const hour=Math.floor(samples[i][0]/3600);
    buckets.set(hour,(buckets.get(hour)||0)+samples[i][2]-samples[i-1][2]);
  }
  const chart=$("chart");
  chart.replaceChildren();
  const values=[...buckets].slice(-12);
  const peak=Math.max(1,...values.map(([,n])=>Math.abs(n)));
  chart.textContent="시간대별 꿀 순증가"+(values.length?"":" · 실행 중 두 번째 측정부터 표시");
  for(const [hour,n] of values) {
    const row=document.createElement("div"), bar=document.createElement("progress");
    bar.max=peak;
    bar.value=Math.abs(n);
    bar.setAttribute("aria-label","꿀 순증가 "+fmt(n));
    row.append(new Date(hour*3600000).getHours()+"시",bar,fmt(n));
    chart.append(row);
  }
  if(report.failure && $("failure").dataset.time!==report.failure) {
    $("failure").dataset.time=report.failure;
    const button=document.createElement("button");
    button.className="button";
    button.textContent="오류 화면 보기 · "+new Date(report.failure).toLocaleString("ko-KR");
    $("failure").replaceChildren(button);
  }
  const stats=report.stats;
  const names={polar:"Polar",brown:"Brown",black:"Black",honey:"Honey",bucko:"Bucko",riley:"Riley"};
  for(const input of document.querySelectorAll("[data-pref]")){
    const note=input.closest("label").querySelector(".progress-note");
    if(!note) continue;
    const value=input.dataset.pref==="story" ? live.story : stats[names[input.dataset.pref]+"QuestProgress"];
    note.textContent=!input.checked?"꺼짐":value && value!=="Unknown"?value.replaceAll("|"," · "):"확인 대기";
  }
  if(page==="collect"){
    for(const [,items] of Object.entries(collectGroups)) for(const [key,,meta] of items.items) {
      const label=document.querySelector('[data-meta="'+key+'"]');
      const hours=meta?.match(/(\d+)시간/);
      if(!label || !hours) continue;
      const t=Number(stats["Last"+key.replace(/Check$/,"")]);
      const left=Math.ceil((t+Number(hours[1])*3600-now)/60);
      label.textContent=meta+" 주기"+(t>1 ? left>0?" · 약 "+left+"분 남음":" · 이용 가능":"");
    }
  }
  if(page==="planter"){
    $("planter-live").replaceChildren();
    for(let i=1;i<=3;i++){
      const block=document.createElement("div");
      const name=stats["PlanterName"+i];
      const eta=Number(stats["PlanterHarvestTime"+i]);
      const info=document.createElement("span");
      info.textContent=name && name!=="None" ? name+" · "+stats["PlanterField"+i] : "설치 기록 없음";
      const detail=document.createElement("small");
      const growth=live["growth"+i];
      detail.textContent=name && name!=="None" ? (Number.isFinite(growth)?"예상 "+growth+"% · ":"")+(eta>1 && eta<2147483647?"수확 예정 "+new Date(eta*1000).toLocaleTimeString(document.documentElement.lang):"수확 시각 미정") : "";
      if(name && /^[a-z]+$/i.test(name) && name!=="None"){
        const art=document.createElement("img");
        art.src="/planters/"+name+".png";art.alt="";
        block.append(art);
      }
      block.append("슬롯 "+i,info,detail);
      $("planter-live").append(block);
    }
  }
}


// Existing elements keep their event handlers, focus targets and keyboard shortcuts.
function mountSwarmChrome(){
  const shell=document.querySelector(".shell"),head=document.querySelector(".chrome");
  const rail=document.querySelector(".rail"),actions=document.querySelector(".actions");
  const glyphs={
    queue:"M3 6h1m4 0h13M3 12h1m4 0h13M3 18h1m4 0h13",
    gather:"M12 21V11M12 16C6 16 3 12 3 7c6 0 9 3 9 9ZM12 11C12 5 16 3 21 3c0 5-3 8-9 8Z",
    collect:"M3 8h18v4H3zM5 12v9h14v-9M12 8v13M12 8C3 8 5 1 9 4q2 1 3 4Zm0 0c9 0 7-7 3-4q-2 1-3 4Z",
    combat:"M8 9h8a2 2 0 0 1 2 2v4a6 6 0 0 1-12 0v-4a2 2 0 0 1 2-2ZM9 9V7a3 3 0 1 1 6 0v2M3 6l4 4m10 0 4-4M3 14h3m12 0h3M3 21l4-3m10 0 4 3M12 13v7",
    quest:"M9 5H6a2 2 0 0 0-2 2v13a1 1 0 0 0 1 1h14a1 1 0 0 0 1-1V7a2 2 0 0 0-2-2h-3M9 3h6v4H9zM8 14l3 3 5-6",
    planter:"M3 10h18v4H3zM5 14l2 7h10l2-7M12 10C6 10 5 7 5 4q7 0 7 6Zm0 0q0-7 7-7 0 7-7 7Z",
    boost:"M14 2 4 14h7l-1 8 10-13h-7l1-7Z",
    status:"M4 3v17h17M8 16v-5m5 5V6m5 10V9",
    settings:"M3 7h4m4 0h10M3 17h10m4 0h4M11 7a2 2 0 1 1-4 0 2 2 0 0 1 4 0Zm6 10a2 2 0 1 1-4 0 2 2 0 0 1 4 0Z",
    search:"M17 10a7 7 0 1 1-14 0 7 7 0 0 1 14 0Zm-2 5 6 6",
    mini:"M3 5h18v14H3zM12 12h7v5h-7Z",
    honey:"M12 2l9 5v10l-9 5-9-5V7zM7 9l5-3",
    check:"M21 12a9 9 0 1 1-5-8M8 11l4 4L21 5",
    log:"M4 10a8 8 0 1 1 1 7M4 5v5h5m3-3v6l3 2"
  };
  function icon(key){
    const node=document.createElementNS("http://www.w3.org/2000/svg","svg");
    node.setAttribute("viewBox","0 0 24 24");node.setAttribute("aria-hidden","true");
    node.innerHTML='<path d="'+glyphs[key]+'" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/>';
    return node;
  }
  for(const b of rail.querySelectorAll(".nav")){
    b.title=b.textContent.trim();b.setAttribute("aria-label",b.title);
    const label=document.createElement("span");label.textContent=b.title;
    b.replaceChildren(icon(b.dataset.page),label);
  }
  head.querySelector(".run").after($("search-box"));
  $("search-box").prepend(icon("search"));
  $("monitor-trigger").textContent="미니 창";
  $("monitor-trigger").prepend(icon("mini"));
  shell.append(rail,actions);
  actions.prepend($("save-state"),$("restore-page"));
  actions.append($("start"),$("pause"),$("stop"));
  document.querySelector(".heading").hidden=true;
  $("check-title").prepend(icon("check"));
  $("log-title").prepend(icon("log"));
  $("queue-title").replaceChildren(icon("queue"),"채집 순서");
  $("goals").before($("gather"));
  $("live-info").insertAdjacentHTML("beforebegin",'<h2 id="session-heading">채집 현황</h2>');
  $("session-heading").prepend(icon("honey"));
  $("add").textContent="＋ 밭 추가";
}

// Only check in the background. A user click and an idle engine are required for installation.
function setupUpdates(rpc,canInstall){
  const check=$("update-check"),apply=$("update-install"),badge=$("update-badge");
  const message=$("update-status"),version=$("update-version");
  document.querySelector(".actions").insertBefore(badge,$("restore-page"));
  const reasons={
    checking:"업데이트 확인 중",current:"최신 버전입니다",available:"새 버전이 있습니다",
    retry:"이전 설치 실패 · 다시 시도해 주세요",modified:"로컬 변경 사항이 있어 설치를 보류했습니다",
    branch:"main 브랜치에서만 업데이트할 수 있습니다",diverged:"저장소와 로컬 변경 이력이 갈라져 설치를 보류했습니다",
    ahead:"로컬 버전이 저장소보다 앞서 있습니다",wrongRepo:"Swarm Macro 공식 저장소를 확인해 주세요",
    noGit:"개발용 저장소를 업데이트하려면 Git이 필요합니다",
    offline:"GitHub에 연결하지 못했습니다. 인터넷 연결을 확인하세요.",
    invalid:"설치 파일 검증 실패",changed:"버전이 변경됐습니다. 다시 확인해 주세요.",failed:"업데이트를 확인하지 못했습니다"
  };
  let state={},pending=false,installing=false,nextCheck=0,error="";
  function draw(){
    const ready=state.status==="available"||state.status==="retry";
    const short=ref=>ref?.slice(0,8)||"";
    version.textContent=state.current?"main · "+short(state.current)+(ready?" → "+short(state.latest):""):"";
    check.disabled=pending || installing || state.status==="checking";
    apply.hidden=!ready;
    badge.hidden=!ready||page==="settings";
    apply.disabled=badge.disabled=pending||installing||!canInstall();
    const status=installing?"업데이트 설치 중 · 앱이 다시 열립니다":error||
      (ready&&!canInstall()?"매크로 정지 후 업데이트할 수 있습니다":reasons[state.status]||reasons.checking);
    if(message.dataset.status!==status)message.textContent=message.dataset.status=status;
    badge.title=status;
  }
  async function refresh(manual=false){
    if(pending||installing)return;
    pending=true;error="";draw();
    try{state=await rpc("update",manual?{action:"check"}:undefined)}
    catch{state={...state,status:"failed"}}
    finally{pending=false;nextCheck=Date.now()+(state.status==="checking"?1600:60000);draw()}
  }
  async function install(){
    if(pending||installing||!canInstall()||editorDirty||document.querySelector("dialog[open]"))return;
    const expected=state.latest;
    if(!expected || !await askSwarm("업데이트를 설치할까요?",expected.slice(0,8)+" · 개인 설정을 유지하고 앱을 다시 시작합니다.","업데이트"))return;
    if(pending||state.latest!==expected||!canInstall()||editorDirty)return;
    installing=true;draw();
    document.querySelector(".shell").inert=true;
    try{
      await rpc("update",{action:"install",latest:expected});
      window.chrome?.webview?.postMessage("close");
    }catch{
      document.querySelector(".shell").inert=false;
      installing=false;error="설치 보류 · 변경 사항을 확인한 뒤 다시 시도하세요";
      toast(error);nextCheck=Date.now()+5000;draw();
    }
  }
  check.onclick=()=>refresh(true);
  apply.onclick=badge.onclick=install;
  setInterval(()=>{
    if(installing)return;
    if(Date.now()>=nextCheck&&!document.querySelector("dialog[open]"))refresh();
    else if(!pending&&(state.status==="available"||state.status==="retry"))draw();
  },1000);
  refresh();
}

// Goal settings do not change the user's field order or any spending option.
function setupGatherGoals(schema,values,saveOption){
  const root=$("goals");
  if(!schema.GatherGoal)return;
  const list=root.querySelector("select"),amount=root.querySelector("[name=GoalAmount]"),auto=root.querySelector("[name=OptimizeGather]");
  const names={Off:"끄기",Honey:"꿀","Sunflower Seed":"해바라기씨",Strawberry:"딸기",Blueberry:"블루베리",Pineapple:"파인애플",
    "Red Extract":"빨간 추출물","Blue Extract":"파란 추출물",Oil:"오일",Enzymes:"효소",Glue:"글루",Gumdrops:"검드롭",
    "Honey Mask":"허니 마스크","Bubble Mask":"버블 마스크","Fire Mask":"파이어 마스크","Gummy Mask":"구미 마스크",
    "Diamond Mask":"다이아몬드 마스크","Demon Mask":"데몬 마스크","Cobalt Guard":"코발트 가드","Crimson Guard":"크림슨 가드",
    "Honeycomb Belt":"허니콤 벨트","Petal Wand":"페탈 완드","Petal Belt":"페탈 벨트","Golden Gushers":"골든 거셔","Diamond Drenchers":"다이아몬드 드렌처"};
  for(const id of schema.GatherGoal.options)list.add(new Option(names[id]||id,id));
  list.value=values.GatherGoal||"Off";
  amount.value=values.GoalAmount||100000000;
  auto.checked=values.OptimizeGather==="1";
  function describe(){
    const item=list.value;
    const gear=/Mask|Guard|Belt|Wand|Gushers|Drenchers/.test(item);
    amount.closest("label").hidden=gear||item==="Off";
    $("goal-label").textContent=item==="Off"?auto.checked?"수익 자동 최적화":"사용 안 함":names[item]+(gear?"":" · "+Number(amount.value).toLocaleString());
    $("goal-note").textContent=(item==="Off"?"":gear?"장비에 필요한 과일과 꿀을 모읍니다. 제작과 구매는 직접 진행하세요.":"보유량은 채집 전후에 확인합니다. 목표를 채우면 정지합니다.")+
      (auto.checked?" 후보별로 두 번씩 측정한 뒤 시간당 순증가량을 비교합니다.":"");
    $("goal-note").hidden=!$("goal-note").textContent;
    $("goal-progress").hidden=true;
  }
  root.addEventListener("change",async e=>{
    if(e.target===list && !/Mask|Guard|Belt|Wand|Gushers|Drenchers/.test(list.value) && list.value!=="Off"){
      amount.value=list.value==="Honey"?"100000000":"1";
      await saveOption({target:amount});
    }
    await saveOption(e);describe();
  });
  describe();
  root.hidden=page!=="gather";
  root.updateGoal=(runtime)=>{
    const g=runtime.goal, out=$("goal-progress");
    out.hidden=!g || runtime.phase==="ready";
    if(out.hidden)return;
    const info=[names[g.item]||g.item,g.amount?Number(g.owned).toLocaleString()+" / "+Number(g.amount).toLocaleString():"",eventText(g.field),g.pattern,
      g.trials?"측정 "+g.trials+"회 · "+Number(g.rate).toLocaleString()+"/h":"",g.detail].filter(Boolean).join(" · ");
    if(out.dataset.last!==info)out.textContent=out.dataset.last=info;
  };
}
