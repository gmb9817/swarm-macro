"use strict";
if (location.hostname === "127.0.0.1") {
  window.swarm = (() => {
    const fragment = new URLSearchParams(location.hash.slice(1));
    const key = fragment.get("key") || sessionStorage.getItem("swarmDesktopKey");
    if (key) sessionStorage.setItem("swarmDesktopKey", key);
    if (location.hash) window.history.replaceState(null, "", location.pathname);
    const nativeFields = {
      dandelion:"Dandelion", sunflower:"Sunflower", mushroom:"Mushroom", blueflower:"Blue Flower", clover:"Clover",
      spider:"Spider", bamboo:"Bamboo", strawberry:"Strawberry",
      pineapple:"Pineapple", stump:"Stump",
      cactus:"Cactus", pumpkin:"Pumpkin", rose:"Rose", pine:"Pine Tree",
      mountain:"Mountain Top", coconut:"Coconut", pepper:"Pepper"
    };
    const nativePatterns = {snake:"CornerXSnake",token:"Token",roam:"Roam",hunt:"Hunt",stationary:"Stationary"};
    const nativeSize = {small:"S",medium:"M",large:"L",extraSmall:"XS",extraLarge:"XL"};
    const nativeSpot = {center:"Center",upperLeft:"Upper Left",upperRight:"Upper Right",lowerLeft:"Lower Left",lowerRight:"Lower Right",upper:"Upper",lower:"Lower",left:"Left",right:"Right"};
    const questKeys = {story:"StoryQuestCheck",polar:"PolarQuestCheck",brown:"BrownQuestCheck",black:"BlackQuestCheck",bucko:"BuckoQuestCheck",riley:"RileyQuestCheck",honey:"HoneyQuestCheck"};
    const pageSections = {combat:["Collect"],boost:["Boost","Shrine"],quest:["Quests"],planter:["Planters","General","Slot 1","Slot 2","Slot 3"],settings:["Settings"]};
    const planterNames = new Map(Object.entries({
      PlasticPlanterCheck: "Plastic Planter",
      CandyPlanterCheck: "Candy Planter",
      BlueClayPlanterCheck: "Blue Clay Planter",
      RedClayPlanterCheck: "Red Clay Planter",
      TackyPlanterCheck: "Tacky Planter",
      PesticidePlanterCheck: "Pesticide Planter",
      HeatTreatedPlanterCheck: "Heat-Treated Planter",
      HydroponicPlanterCheck: "Hydroponic Planter",
      PetalPlanterCheck: "Petal Planter",
      PaperPlanterCheck: "Paper Planter",
      TicketPlanterCheck: "Ticket Planter",
      PlanterOfPlentyCheck: "The Planter Of Plenty"
    }));
    const sectionNames = {Gather:"밭별 이동과 복귀",Collect:"수집·전투",Blender:"블렌더",Boost:"부스터와 핫바",Quests:"퀘스트 동작",Planters:"화분과 넥타르",Settings:"캐릭터와 변환",General:"수동 화분 주기","Slot 1":"수동 화분 슬롯 1","Slot 2":"수동 화분 슬롯 2","Slot 3":"수동 화분 슬롯 3"};
    const translated = {None:"사용 안 함",Never:"사용 안 함",Walk:"걸어서",Reset:"리셋",Cannon:"대포",Center:"중앙",Gather:"채집 후",Every:"지정 간격마다",Always:"항상",Comforting:"편안한 넥타르",Motivating:"의욕의 넥타르",Satisfying:"만족의 넥타르",Refreshing:"상쾌한 넥타르",Invigorating:"활력의 넥타르"};
    Object.assign(translated, dashboardTranslations);
    let mapLimits = {}, schema = {}, values = {}, calibrated = [], baseline = {}, synced = false, saving = Promise.resolve(), busy = false;
    let fieldDefaults = {}, engineDefaults = {};
    let runtime = {phase:"loading", seconds:0};
    let starting = false;
    let lastLog = "", previousPhase = "";
    const back = (table, value, fallback) => Object.keys(table).find(key => table[key] === value) ?? fallback;
    const flag = v => String(v) === "1";
    const num = (v, fallback) => v === "" || v == null ? fallback : Number(v);
    const fieldOptionDefaults = {
      FieldRotateDirection:"None", FieldReturnType:"Walk", FieldPatternReps:"3",
      FieldSprinklerDist:"10",FieldRotateTimes:"1",FieldPatternShift:"0",FieldPatternInvertFB:"0",
      FieldPatternInvertLR:"0",FieldDriftCheck:"1"
    };
    const fieldDefaultKeys = {
      FieldRotateDirection:"camera", FieldReturnType:"convert", FieldPatternReps:"width",
      FieldSprinklerDist:"distance", FieldRotateTimes:"turns", FieldPatternShift:"shiftlock",
      FieldPatternInvertFB:"invertFB", FieldPatternInvertLR:"invertLR", FieldDriftCheck:"drift"
    };

    function defaultFieldRow(field) {
      const name = nativeFields[field];
      const data = fieldDefaults[name] ?? {};
      return {...defaults, field, calibrated:calibrated.includes(name),
        pattern:back(nativePatterns,data.pattern,defaults.pattern), size:back(nativeSize,data.size,defaults.size),
        spot:back(nativeSpot,data.sprinkler,defaults.spot), minutes:num(data.gathertime,defaults.minutes),
        capacity:num(data.percent,defaults.capacity),
        engine:Object.fromEntries(Object.entries(fieldDefaultKeys).map(([key,setting]) => [key,data[setting] ?? fieldOptionDefaults[key]]))
      };
    }

    async function rpc(path, body) {
      const response = await fetch("/api/" + path, {method: body === undefined ? "GET" : "POST",
        headers: {"X-Swarm-Key":key, ...(body === undefined ? {} : {"Content-Type":"application/json"})},
        body: body === undefined ? undefined : JSON.stringify(body), cache:"no-store"});
      const data = await response.json();
      if (!response.ok) throw new Error(data.error || "엔진에 연결할 수 없어요.");
      return data;
    }

    function hydrate() {
      config.queue = [];
      for (let i = 1; i <= 3; i++) {
        const rawField = values["FieldName"+i], field = back(nativeFields,rawField);
        if (!field) continue;
        config.queue.push({
          field, pattern:back(nativePatterns,values["FieldPattern"+i],"snake"),
          minutes:num(values["FieldUntilMins"+i],10), capacity:num(values["FieldUntilPack"+i],95),
          spot:back(nativeSpot,values["FieldSprinklerLoc"+i],"center"), size:back(nativeSize,values["FieldPatternSize"+i],"medium"),
          calibrated:calibrated.includes(rawField),
          engine:Object.fromEntries(Object.entries(fieldOptionDefaults).map(([key,initial]) => [key, values[key+i] ?? initial]))
        });
      }
      config.settings.hive = num(values.HiveSlot,6);
      config.settings.speed = num(values.MoveSpeedNum,28);
      config.settings.speedCorrection = flag(values.NewWalk);
      for (const [name, key] of Object.entries(questKeys)) config.preferences[name] = flag(values[key]);
      for (const group of Object.values(collectGroups))
        for (const [name] of group.items) config.collect.enabled[name] = flag(values[name]);
      for (const name of Object.keys(defaultCollectOptions)) {
        const type = typeof defaultCollectOptions[name];
        if (values[name] !== undefined) config.collect.options[name] = type === "boolean" ? flag(values[name]) : type === "number" ? Number(values[name]) : values[name];
      }
      for (const [name] of matchItems) config.collect.matchIgnore[name] = num(values[name+"MatchIgnore"],0);
      config.collect.blender.enabled = flag(values.BlenderCheck);
      config.collect.blender.slots = [1,2,3].map(i => ({
        item: values["BlenderItem"+i] ?? "None", amount:Math.max(1,num(values["BlenderAmount"+i],1)),
        infinite:values["BlenderIndex"+i] === "Infinite",
        repeat:num(values["BlenderIndex"+i] === "Infinite" ? 1 : values["BlenderIndex"+i],1)
      }));
    }

    function projected() {
      const result = {HiveSlot:config.settings.hive, MoveSpeedNum:config.settings.speed, NewWalk:+config.settings.speedCorrection};
      for (let i = 1; i <= 3; i++) {
        const row = config.queue[i-1];
        result["FieldName"+i] = row ? nativeFields[row.field] : "None";
        if (!row) continue;
        Object.assign(result, {
          ["FieldPattern"+i]:nativePatterns[row.pattern], ["FieldPatternSize"+i]:nativeSize[row.size],
          ["FieldUntilMins"+i]:row.minutes, ["FieldUntilPack"+i]:row.capacity, ["FieldSprinklerLoc"+i]:nativeSpot[row.spot]
        });
        for (const [key,value] of Object.entries(row.engine ?? {}))
          if (Object.hasOwn(fieldOptionDefaults,key)) result[key+i] = value;
        if (trackingPatterns.has(row.pattern)) {
          result["FieldRotateDirection"+i] = "None";
          result["FieldPatternShift"+i] = 0;
        }
      }
      for (const [name,k] of Object.entries(questKeys)) result[k] = +Boolean(config.preferences[name]);
      for (const [name,v] of Object.entries(config.collect.enabled)) result[name] = +Boolean(v);
      for (const [name,v] of Object.entries(config.collect.options)) result[name] = typeof v === "boolean" ? +v : v;
      for (const [name,v] of Object.entries(config.collect.matchIgnore)) result[name+"MatchIgnore"] = v;
      result.BlenderCheck = +config.collect.blender.enabled;
      config.collect.blender.slots.forEach((slot,index) => {
        const i = index+1;
        result["BlenderItem"+i] = slot.item;
        result["BlenderAmount"+i] = slot.item === "None" ? 0 : slot.amount;
        result["BlenderIndex"+i] = slot.infinite ? "Infinite" : slot.repeat;
      });
      return Object.fromEntries(Object.entries(result).filter(([k,v]) => Object.hasOwn(schema,k) && v !== undefined).map(([k,v]) => [k,String(v)]));
    }

    const drafts = new Map();
    let revision = 0;
    function save() {
      if (!synced) return Promise.resolve(false);
      const id = ++revision;
      const next = projected();
      const changes = new Map(drafts);
      $("save-state").dataset.save="pending"; $("save-state").textContent = "저장 중…";
      saving = saving.then(async () => {
        const updates = Object.fromEntries(Object.entries(next).filter(([k,v]) => v !== baseline[k]));
        for (const [name,value] of changes) updates[name] = value;
        try {
          if (Object.keys(updates).length) await rpc("settings",updates);
          for (const [name,value] of changes) {
            if (drafts.get(name) === value) drafts.delete(name);
            if (schema[name].type === "secret") updates[name] = "";
          }
          Object.assign(values,updates);
          if (id === revision) {
            $("save-state").dataset.save="ok"; $("save-state").textContent = "저장됨";
            $("notice").hidden = true;
          }
          baseline = next;
          return true;
        } catch (error) { $("save-state").dataset.save="error"; $("save-state").textContent = "저장 실패"; showError(error); return false; }
      });
      return saving;
    }

    function showError(error) {
      $("notice").hidden = false;
      $("notice").textContent = "Swarm Macro · " + error.message;
    }

    async function restorePage() {
      if (busy || runtime.phase !== "ready" || !synced) return;
      const names = new Set();
      if (pageSections[page]) {
        for (const input of $("engine-options-form").elements)
          if (input.name && pageSections[page].includes(schema[input.name].section)) names.add(input.name);
      }
      if (page === "quest") Object.values(questKeys).forEach(name=>names.add(name));
      if (page === "settings") ["HiveSlot","MoveSpeedNum","NewWalk"].forEach(name=>names.add(name));
      if (page === "collect") {
        for (const input of $("collect-grid").querySelectorAll("input,select")) {
          if (input.dataset.collect || input.dataset.option) names.add(input.dataset.collect || input.dataset.option);
          if (input.dataset.matchIgnore) names.add(input.dataset.matchIgnore+"MatchIgnore");
        }
        for (const [key,item] of Object.entries(schema))
          if (item.section==="Blender" || key.endsWith("MatchIgnore")) names.add(key);
      }
      const updates = {};
      for (const name of names) {
        if (Object.hasOwn(engineDefaults,name) && values[name] !== undefined && schema[name].type !== "secret")
          updates[name] = engineDefaults[name];
      }
      if (!Object.keys(updates).length) return toast("등록된 기본값이 없어요.");
      const targetPage=page;
      if (!await askSwarm(pages[page][0]+" 설정을 초기화할까요?", "이 탭의 설정을 기본값으로 되돌립니다. 서버 링크와 수동 화분 순서는 유지됩니다.", "기본값 복원")) return;
      if (page!==targetPage || busy || !synced || runtime.phase!=="ready") return;
      busy = true;
      lock();
      try {
        await saving;
        await rpc("settings",updates);
        Object.assign(values,updates);
        for (const key of Object.keys(updates)) drafts.delete(key);
        hydrate();
        baseline = projected();
        renderCollect();
        window.openPage(page);
        renderChecks();
        toast("기본값으로 복원했어요.");
      } catch (error) { showError(error); }
      finally { busy=false; render(); lock(); }
    }

    function controls(name) {
      const container = $("engine-options-fields");
      container.replaceChildren();
      const projectedKeys = projected();
      for (const section of pageSections[name] ?? []) {
        const groups = new Map();
        const groupFor = key => {
          if (section !== "Planters") return dashboardGroup(section,key,sectionNames[section]);
          if (key.endsWith("FieldCheck")) return ["화분을 놓을 밭","engine-group"];
          if (/^n[1-5](priority|minPercent)$/.test(key)) return ["넥타르 우선순위","engine-group engine-nectar"];
          if (planterNames.has(key)) return ["사용할 화분","engine-group engine-planter-toggles"];
          return ["자동 관리와 수확","engine-group"];
        };
        for (const [key,entry] of Object.entries(schema)) {
          if (entry.section !== section || values[key] === undefined) continue;
          if (Object.hasOwn(projectedKeys,key)) continue;
          const [title,className] = groupFor(key);
          if (!groups.has(title)) {
            const group = document.createElement("fieldset");
            group.className = className;
            const legend = document.createElement("legend");
            legend.textContent = title;
            group.append(legend);
            groups.set(title,group);
          }
          const fieldsInSection = groups.get(title);
          const label = document.createElement("label");
          const caption = document.createElement("span");
          caption.textContent = section === "Planters" ? planterNames.get(key) ?? entry.label : entry.label;
          label.append(caption);
          const value = drafts.get(key) ?? values[key];
          const input = document.createElement(entry.type === "choice" ? "select" : "input");
          input.name = key;
          if (entry.type === "choice") {
            for (const option of new Set([...entry.options,value])) {
              const caption = ["SnailTime","ChickTime"].includes(key) ? (option==="Kill"?"처치할 때까지":option+"분") : section === "Planters" && key === "PlanterMode" ? {0:"끄기",1:"수동 슬롯",2:"넥타르 자동 관리"}[option] : translated[option] || recipeItems[option] || fields[back(nativeFields,option)] || planterNames.get(option+"Check") || option;
              input.add(new Option(caption,option,option===value,option===value));
            }
          } else if (entry.type === "bool") {
            input.type = "checkbox";
            input.checked = flag(value);
            label.classList.add("engine-toggle");
            label.prepend(input);
            fieldsInSection.append(label);
            continue;
          } else if (entry.type === "secret") {
            input.type = "password";
            input.placeholder = "새 Roblox 링크 입력";
            input.autocomplete = "off";
            const clear = document.createElement("button");
            clear.type = "button";
            clear.className = "button text";
            clear.textContent = "저장값 지우기";
            clear.addEventListener("click", () => {
              input.value = "";
              input.dataset.clear = "1";
              input.placeholder = "링크 삭제 요청";
              input.dispatchEvent(new Event("change",{bubbles:true}));
            });
            input.addEventListener("input", () => delete input.dataset.clear);
            label.append(input,clear);
            fieldsInSection.append(label);
            continue;
          } else {
            input.value = value;
            if (entry.type === "repeat") {
              input.pattern = "Infinite|[0-9]{1,3}";
              input.required = true;
              input.title = "남은 횟수 0~999 또는 Infinite(무한 반복)";
            }
            if (entry.type !== "repeat") {
              input.type = "number";
              input.min = entry.options[0];
              input.max = entry.options[1];
              input.step = key === "AFBHoursLimit" ? "0.01" : key === "MoveSpeedNum" ? "0.1" : "1";
              input.required = true;
            }
          }
          label.append(input);
          if (key === "PlanterMode") {
            // Keep the switch above the sections it expands, regardless of schema order.
            label.classList.add("planter-mode");
            container.prepend(label);
          } else fieldsInSection.append(label);
        }
        if (section.startsWith("Slot ")) {
          const fold = document.createElement("details");
          fold.className = "engine-fold";
          const summary = document.createElement("summary");
          summary.textContent = sectionNames[section];
          fold.append(summary,...groups.values());
          container.append(fold);
        } else container.append(...groups.values());
      }
    }

    function openPage(name) {
      $("engine-options").hidden = !synced || !pageSections[name];
      $("engine-status").hidden = name !== "status";
      if (!$("engine-options").hidden) controls(name);
      dashboardPage(name);
      lock();
    }

    function lockFieldOptions() {
      const tracking = trackingPatterns.has(editor.elements.pattern.value);
      if(tracking)editor.elements.spot.value="center";
      editor.elements.spot.disabled=tracking || phase !== "ready";
      for (const input of $("field-engine-options").querySelectorAll("input,select")) {
        const fixed = tracking && ["FieldRotateDirection","FieldPatternShift"].includes(input.dataset.fieldOption);
        if (fixed) {
          if (input.type === "checkbox") input.checked = false;
          else input.value = "None";
        }
        input.disabled = fixed || phase !== "ready";
      }
    }

    let beforeKettle;
    function changePattern() {
      const e=editor.elements;
      if (e.pattern.value==="Kettle") {
        beforeKettle={spot:e.spot.value,size:e.size.value,engine:readFieldOptions()};
        e.size.value="medium";
        e.spot.value="upperLeft";
        loadFieldOptions({field:e.field.value,engine:{
          FieldPatternReps:"1", FieldPatternShift:"1", FieldDriftCheck:"0",
          FieldPatternInvertFB:"0", FieldPatternInvertLR:"0", FieldSprinklerDist:"7",
          FieldRotateDirection:"Right", FieldRotateTimes:"4", FieldReturnType:"Walk"
        }});
      } else if (editor.dataset.kettle==="1") {
        const prior=beforeKettle || defaultFieldRow(e.field.value);
        e.size.value=prior.size;
        e.spot.value=prior.spot;
        loadFieldOptions({...prior,field:e.field.value});
      }
      $("editor-title").textContent=fields[e.field.value]+" · "+e.pattern.selectedOptions[0].textContent;
      lockFieldOptions();
    }

    function loadFieldOptions(row) {
      editor.dataset.kettle=editor.elements.pattern.value==="Kettle" ? "1" : "0";
      if (row.pattern) beforeKettle=null;
      editor.dataset.sprinkler=values.SprinklerType || "None";
      editor.dataset.limits=JSON.stringify(mapLimits[nativeFields[row.field]] || null);
      const container = $("field-engine-options");
      container.replaceChildren();
      delete container.dataset.arranged;
      for (const [key,initial] of Object.entries(fieldOptionDefaults)) {
        const entry = schema[key+"1"];
        if (!entry) continue;
        const label = document.createElement("label");
        label.append(entry.label.replace(/^1번 밭 · /,""));
        const input = document.createElement(entry.type === "choice" ? "select" : "input");
        input.dataset.fieldOption = key;
        const value = row.engine?.[key] ?? initial;
        if (entry.type === "choice") {
          for (const option of entry.options) input.add(new Option(({Left:"왼쪽", Right:"오른쪽"})[option] || translated[option] || option,option));
          input.value = value;
        } else if (entry.type === "bool") {
          input.type = "checkbox";
          input.checked = flag(value);
        } else {
          input.type = "number";
          input.min = entry.options[0];
          input.max = entry.options[1];
          input.required = true;
          input.value = value;
        }
        label.append(input);
        container.append(label);
      }
      lockFieldOptions();
      layoutFieldEditor();
    }

    function readFieldOptions() {
      return Object.fromEntries([...$("field-engine-options").querySelectorAll("input,select")].map(input =>
        [input.dataset.fieldOption, input.type === "checkbox" ? String(+input.checked) : input.value]));
    }

    function lock() {
      const locked = !synced || busy || runtime.phase !== "ready";
      if ($("restore-page")) $("restore-page").disabled = locked;
      document.querySelectorAll("#settings-form input,#settings-form select,#settings-form button,#preference-list input,#collect-grid input,#collect-grid select,#engine-options-form input,#engine-options-form select,#engine-options-form button,#bugrun input,#goals input,#goals select").forEach(input => {
        if (locked && !input.disabled) {
          input.dataset.engineLocked = "1";
          input.disabled = true;
        } else if (!locked && input.dataset.engineLocked) {
          delete input.dataset.engineLocked;
          input.disabled = false;
        }
      });
      if (!synced || busy || runtime.phase === "loading") {
        $("start").disabled = $("pause").disabled = $("stop").disabled = true;
      }
      lockFieldOptions();
      updateBugrun(runtime,values.HiveBees,locked);
    }

    async function poll() {
      try {
        const previouslyReady = runtime.phase === "ready";
        runtime = await rpc("state");
        $("goals").updateGoal?.(runtime);
        const profilesChanged = Array.isArray(runtime.trackingFields) &&
          JSON.stringify(runtime.trackingFields) !== JSON.stringify(calibrated);
        if (profilesChanged) {
          calibrated = runtime.trackingFields;
          for (const row of config.queue) row.calibrated = calibrated.includes(nativeFields[row.field]);
          if (editing !== null) {
            editor.elements.calibrated.checked = calibrated.includes(nativeFields[editor.elements.field.value]);
            layoutFieldEditor();
          }
        }
        const visiblePhase = runtime.phase === "loading" ? "ready" : runtime.phase;
        const changed = visiblePhase !== phase;
        phase = visiblePhase;
        const index = config.queue.findIndex(row => nativeFields[row.field] === runtime.field);
        const previousIndex = active;
        if (phase === "ready") active = 0;
        else if (index >= 0) active = index;
        if (previousPhase && previousPhase !== phase && phase === "ready") lastRunSeconds = elapsed;
        previousPhase = phase;
        elapsed = runtime.seconds || 0;
        renderRun();
        if (profilesChanged || changed || previousIndex !== active || previouslyReady !== (runtime.phase === "ready")) render();
        lock();
        const status = dashboardStatus(runtime);
        updateDashboard(runtime,rpc);
        if (runtime.phase === "loading" && !starting) $("phase").textContent = "엔진 준비 중";
        if (phase !== "ready") {
          $("run-step").textContent = status;
          $("monitor-task").textContent = status;
        }
        if (status && status !== lastLog && !dashboardHasEvents()) {
          lastLog = status;
          log(status);
          renderLogList("engine-history",20);
        }
      } catch (error) {
        $("phase").textContent = "연결 끊김";
        $("start").disabled = $("pause").disabled = $("stop").disabled = true;
      }
    }

    async function command(action) {
      if (!synced || busy) return;
      busy = true;
      starting = action === "start" || action === "bugrun";
      renderRun();
      lock();
      try {
        if (starting && !await save()) return;
        await rpc("action",{action});
        if (starting || action === "stop") {
          const before = runtime.pid;
          for (let i=0;i<20;i++) {
            await new Promise(resolve => setTimeout(resolve,250));
            await poll();
            if (starting ? phase === "running" : runtime.phase === "ready" && runtime.pid !== before) break;
          }
        } else await poll();
      } catch (error) { showError(error); }
      finally { starting = busy = false; render(); lock(); }
    }

    async function boot() {
      lock();
      config.queue = [];
      renderQueue();
      document.title = "Swarm Macro";
      document.querySelectorAll("[data-desktop]").forEach(el => el.hidden = false);
      pages.boost = ["부스트","필드 부스터와 자동 부스트를 설정해요."];
      pages.combat = ["전투","몬스터와 보스"];
      pages.status = ["통계","실행 중인 작업과 최근 기록을 확인해요."];
      preferences.quest.push(["bucko","벅코 벌","파란 꽃가루와 관련 임무 · 번역기 필요"],["riley","라일리 벌","빨간 꽃가루와 관련 임무 · 번역기 필요"],["honey","꿀벌","꿀 토큰 수집 임무"]);
      try {
        let info;
        for (let i=0;i<30;i++) {
          info = await rpc("settings");
          if (info.values.HiveSlot !== undefined) break;
          await new Promise(resolve => setTimeout(resolve,250));
        }
        if (!info?.values.HiveSlot) throw new Error("엔진 설정을 불러오지 못했어요.");
        ({schema,values,calibrated,fieldDefaults = {},mapLimits = {}} = info);
        for (const name of schema.FieldPattern1.options.filter(x => x !== "None")) {
          if (Object.values(nativePatterns).includes(name)) continue;
          nativePatterns[name] = name;
          patterns[name] = name;
          editor.elements.pattern.add(new Option(name,name));
        }
        editor.elements.size.add(new Option("아주 작게","extraSmall"),0);
        editor.elements.size.add(new Option("아주 넓게","extraLarge"));
        sizes.extraSmall = "아주 작게"; sizes.extraLarge = "아주 넓게";
        const moreSpots = {upperRight:"오른쪽 위",lowerLeft:"왼쪽 아래",lowerRight:"오른쪽 아래",upper:"위쪽",lower:"아래쪽",left:"왼쪽",right:"오른쪽"};
        for (const [key,label] of Object.entries(moreSpots)) editor.elements.spot.add(new Option(label,key));
        Object.assign(spots,moreSpots);
        editor.elements.calibrated.disabled = true;
        editor.elements.pattern.addEventListener("change",changePattern);
        hydrate();
        baseline = projected();
        synced = true;
        editorDirty = false;
        engineDefaults = info.defaults || {};
        initDashboard(schema,defaultFieldRow,rpc);
        Appearance.init(info,rpc);
        setupUpdates(rpc,()=>synced && !busy && runtime.phase==="ready" && !drafts.size && $("save-state").dataset.save!=="pending" && $("save-state").dataset.save!=="error");
        $("restore-page").onclick = restorePage;
        openPage(page);
        const form = $("engine-options-form");
        $("run-bugs").onclick = () => command("bugrun");
        $("all-bugs").onclick = () => {
          const checks = [...document.querySelectorAll("#bugrun-list [name$=Check]")];
          const select = checks.some(input => !input.checked);
          for (const input of checks) {
            input.checked = select;
            drafts.set(input.name, String(+select));
          }
          updateBugrun(runtime,values.HiveBees,false);
          save();
        };
        form.addEventListener("submit",event => event.preventDefault());
        async function saveOption(event) {
          const input = event.target;
          if (!input.name || busy || phase !== "ready") return;
          if (!input.reportValidity()) {
            input.value = drafts.get(input.name) ?? values[input.name];
            return;
          }
          const value = input.type === "checkbox" ? String(+input.checked) : input.value;
          if (input.type === "password" && !value && !input.dataset.clear) return;
          drafts.set(input.name,value);
          if (input.checked && ["AutomaticHarvestInterval","HarvestFullGrown"].includes(input.name)) {
            const other = input.name === "AutomaticHarvestInterval" ? "HarvestFullGrown" : "AutomaticHarvestInterval";
            form.elements[other].checked = false;
            drafts.set(other,"0");
          }
          updateDependencies();
          updateBugrun(runtime,values.HiveBees,false);
          if (await save() && input.type === "password" && input.value === value) {
            input.value = "";
            input.placeholder = value ? "링크 저장됨" : "새 Roblox 링크 입력";
            delete input.dataset.clear;
          }
        }
        setupGatherGoals(schema,values,saveOption);
        form.addEventListener("change",saveOption);
        $("bugrun-list").addEventListener("change",saveOption);
        await poll();
        render();
        lock();
        setInterval(poll,850);
      } catch (error) { showError(error); lock(); }
    }
    return {boot,save,openPage,command,monitor:() => rpc("monitor",{}).catch(showError),defaultFieldRow,loadFieldOptions,readFieldOptions,editable:() => synced && !busy && runtime.phase === "ready",
      starting:() => starting && runtime.phase !== "running",
      seconds:() => phase === "ready" ? 0 : runtime.seconds || 0,
      task:() => dashboardStatus(runtime)};
  })();
}
