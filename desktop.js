"use strict";
if (location.hostname === "127.0.0.1") {
  window.swarm = (() => {
    const fragment = new URLSearchParams(location.hash.slice(1));
    const key = fragment.get("key") || sessionStorage.getItem("swarmDesktopKey");
    if (key) sessionStorage.setItem("swarmDesktopKey", key);
    if (location.hash) window.history.replaceState(null, "", location.pathname);
    const nativeFields = {pine:"Pine Tree",stump:"Stump",dandelion:"Dandelion",rose:"Rose",pumpkin:"Pumpkin",spider:"Spider",pepper:"Pepper",mountain:"Mountain Top",blueflower:"Blue Flower",sunflower:"Sunflower",mushroom:"Mushroom",clover:"Clover",strawberry:"Strawberry",bamboo:"Bamboo",pineapple:"Pineapple",cactus:"Cactus",coconut:"Coconut"};
    const moreFields = {sunflower:"해바라기밭",mushroom:"버섯밭",clover:"클로버밭",strawberry:"딸기밭",bamboo:"대나무밭",pineapple:"파인애플밭",cactus:"선인장밭",coconut:"코코넛밭"};
    const nativePatterns = {snake:"CornerXSnake",token:"Token",roam:"Roam",hunt:"Hunt",stationary:"Stationary"};
    const nativeSize = {small:"S",medium:"M",large:"L",extraSmall:"XS",extraLarge:"XL"};
    const nativeSpot = {center:"Center",upperLeft:"Upper Left",upperRight:"Upper Right",lowerLeft:"Lower Left",lowerRight:"Lower Right",upper:"Upper",lower:"Lower",left:"Left",right:"Right"};
    const questKeys = {story:"StoryQuestCheck",polar:"PolarQuestCheck",brown:"BrownQuestCheck",black:"BlackQuestCheck",bucko:"BuckoQuestCheck",riley:"RileyQuestCheck",honey:"HoneyQuestCheck"};
    const pageSections = {collect:["Collect","Blender"],boost:["Boost"],quest:["Quests"],planter:["Planters","General","Slot 1","Slot 2","Slot 3"],settings:["Settings"]};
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
    let schema = {}, values = {}, calibrated = [], baseline = {}, synced = false, saving = Promise.resolve(), busy = false;
    let runtime = {phase:"loading", seconds:0};
    let lastLog = "", previousPhase = "";
    const back = (table, value, fallback) => Object.keys(table).find(key => table[key] === value) ?? fallback;
    const flag = v => String(v) === "1";
    const num = (v, fallback) => v === "" || v == null ? fallback : Number(v);
    const fieldOptionDefaults = {
      FieldRotateDirection:"None", FieldReturnType:"Walk", FieldPatternReps:"3",
      FieldSprinklerDist:"10",FieldRotateTimes:"1",FieldPatternShift:"0",FieldPatternInvertFB:"0",
      FieldPatternInvertLR:"0",FieldDriftCheck:"1"
    };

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

    function save() {
      if (!synced) return Promise.resolve(false);
      saving = saving.then(async () => {
        const next = projected();
        const updates = Object.fromEntries(Object.entries(next).filter(([k,v]) => v !== baseline[k]));
        if (!Object.keys(updates).length) return true;
        try {
          await rpc("settings",updates);
          Object.assign(values,updates);
          baseline = next;
          return true;
        } catch (error) { showError(error); return false; }
      });
      return saving;
    }

    function showError(error) {
      $("notice").hidden = false;
      $("notice").textContent = "Swarm Macro · " + error.message;
    }

    function controls(name) {
      const container = $("engine-options-fields");
      container.replaceChildren();
      for (const section of pageSections[name] ?? []) {
        const groups = new Map();
        const groupFor = key => {
          if (section !== "Planters") return [sectionNames[section],"engine-group"];
          if (/^n[1-5](priority|minPercent)$/.test(key)) return ["넥타르 우선순위","engine-group engine-nectar"];
          if (planterNames.has(key)) return ["사용할 화분","engine-group engine-planter-toggles"];
          return ["자동 관리와 수확","engine-group"];
        };
        for (const [key,entry] of Object.entries(schema)) {
          if (entry.section !== section || values[key] === undefined) continue;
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
          const value = values[key];
          const input = document.createElement(entry.type === "choice" ? "select" : "input");
          input.name = key;
          if (entry.type === "choice") {
            for (const option of new Set([...entry.options,value])) {
              const caption = section === "Planters" && key === "PlanterMode" ? {0:"끄기",1:"수동 슬롯",2:"넥타르 자동 관리"}[option] : translated[option] || fields[back(nativeFields,option)] || option;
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
              input.placeholder = "저장하면 링크를 지워요";
            });
            input.addEventListener("input", () => delete input.dataset.clear);
            label.append(input,clear);
            fieldsInSection.append(label);
            continue;
          } else {
            input.value = value;
            if (entry.type !== "repeat") {
              input.type = "number";
              input.min = entry.options[0];
              input.max = entry.options[1];
              input.step = key === "MoveSpeedNum" ? "0.1" : "1";
              input.required = true;
            }
          }
          label.append(input);
          fieldsInSection.append(label);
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
      lock();
    }

    function lockFieldOptions() {
      const tracking = trackingPatterns.has(editor.elements.pattern.value);
      for (const input of $("field-engine-options").querySelectorAll("input,select")) {
        const fixed = tracking && ["FieldRotateDirection","FieldPatternShift"].includes(input.dataset.fieldOption);
        if (fixed) {
          if (input.type === "checkbox") input.checked = false;
          else input.value = "None";
        }
        input.disabled = fixed || phase !== "ready";
      }
    }

    function loadFieldOptions(row) {
      const container = $("field-engine-options");
      container.replaceChildren();
      for (const [key,initial] of Object.entries(fieldOptionDefaults)) {
        const entry = schema[key+"1"];
        if (!entry) continue;
        const label = document.createElement("label");
        label.append(entry.label.replace(/^1번 밭 · /,""));
        const input = document.createElement(entry.type === "choice" ? "select" : "input");
        input.dataset.fieldOption = key;
        const value = row.engine?.[key] ?? initial;
        if (entry.type === "choice") {
          for (const option of entry.options) input.add(new Option(translated[option] || option,option));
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
    }

    function readFieldOptions() {
      return Object.fromEntries([...$("field-engine-options").querySelectorAll("input,select")].map(input =>
        [input.dataset.fieldOption, input.type === "checkbox" ? String(+input.checked) : input.value]));
    }

    function lock() {
      const locked = !synced || busy || runtime.phase !== "ready";
      document.querySelectorAll("#settings-form input,#settings-form select,#settings-form button,#preference-list input,#collect-grid input,#collect-grid select,#engine-options-form input,#engine-options-form select,#engine-options-form button").forEach(input => {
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
    }

    async function poll() {
      try {
        const previouslyReady = runtime.phase === "ready";
        runtime = await rpc("state");
        const visiblePhase = runtime.phase === "loading" ? "ready" : runtime.phase;
        const changed = visiblePhase !== phase;
        phase = visiblePhase;
        const index = config.queue.findIndex(row => nativeFields[row.field] === runtime.field);
        if (index >= 0) active = index;
        if (previousPhase && previousPhase !== phase && phase === "ready") lastRunSeconds = elapsed;
        previousPhase = phase;
        elapsed = runtime.seconds || 0;
        renderRun();
        if (changed || previouslyReady !== (runtime.phase === "ready")) render();
        lock();
        const status = [runtime.state,runtime.objective].filter(Boolean).join(" · ");
        if (runtime.phase === "loading") $("phase").textContent = "엔진 준비 중";
        if (phase !== "ready") {
          $("run-step").textContent = status;
          $("monitor-task").textContent = status;
        }
        if (status && status !== lastLog) {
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
      lock();
      try {
        if (action === "start" && !await save()) return;
        await rpc("action",{action});
        if (action === "start" || action === "stop") {
          const before = runtime.pid;
          for (let i=0;i<20;i++) {
            await new Promise(resolve => setTimeout(resolve,250));
            await poll();
            if (runtime.phase !== "loading" && (runtime.pid !== before || action === "start" && phase === "running")) break;
          }
        } else await poll();
      } catch (error) { showError(error); }
      finally { busy = false; renderRun(); lock(); }
    }

    async function boot() {
      lock();
      config.queue = [];
      renderQueue();
      document.title = "Swarm Macro";
      document.querySelectorAll("[data-desktop]").forEach(el => el.hidden = false);
      pages.boost = ["부스트","필드 부스터와 자동 부스트를 설정해요."];
      pages.status = ["상태","실행 중인 작업과 최근 기록을 확인해요."];
      Object.assign(fields,moreFields);
      delete fields.blueberry;
      editor.elements.field.replaceChildren(...Object.entries(fields).map(([k,v]) => new Option(v,k)));
      preferences.quest.push(["bucko","벅코 벌",""],["riley","라일리 벌",""],["honey","꿀벌",""]);
      try {
        let info;
        for (let i=0;i<30;i++) {
          info = await rpc("settings");
          if (info.values.HiveSlot !== undefined) break;
          await new Promise(resolve => setTimeout(resolve,250));
        }
        if (!info?.values.HiveSlot) throw new Error("엔진 설정을 불러오지 못했어요.");
        ({schema,values,calibrated} = info);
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
        editor.elements.field.addEventListener("change",() => {editor.elements.calibrated.checked = calibrated.includes(nativeFields[editor.elements.field.value]);});
        editor.elements.pattern.addEventListener("change",lockFieldOptions);
        hydrate();
        baseline = projected();
        synced = true;
        editorDirty = false;
        openPage(page);
        $("engine-options-form").addEventListener("submit",async event => {
          event.preventDefault();
          if (phase !== "ready" || busy) return;
          const updates = {};
          for (const input of event.currentTarget.elements) {
            if (!input.name) continue;
            const value = input.type === "checkbox" ? String(+input.checked) : input.value;
            if (schema[input.name].type === "secret") {
              if (value || input.dataset.clear) updates[input.name] = value;
              continue;
            }
            if (value !== values[input.name]) updates[input.name] = value;
          }
          if (!Object.keys(updates).length) return;
          try {
            await saving;
            await rpc("settings",updates);
            for (const k of Object.keys(updates)) if (schema[k].type === "secret") updates[k] = "";
            Object.assign(values,updates);
            hydrate(); baseline = projected();
            if (page === "collect") renderCollect();
            if (page === "quest") renderPreferences();
            if (page === "settings") fillSettings();
            render();
            openPage(page);
            toast("엔진 설정을 저장했어요.");
          } catch (error) { showError(error); }
        });
        await poll();
        render();
        lock();
        setInterval(poll,850);
      } catch (error) { showError(error); lock(); }
    }
    return {boot,save,openPage,command,loadFieldOptions,readFieldOptions,editable:() => synced && !busy && runtime.phase === "ready",
      seconds:() => phase === "ready" ? 0 : runtime.seconds || 0,
      task:() => [runtime.state,runtime.objective].filter(Boolean).join(" · ")};
  })();
}
