"use strict";
// Localize rendered labels only. Option values and OCR strings stay in the engine's vocabulary.
const Appearance=(()=>{
  let language="ko",theme="dark",words={},ja={},pattern,observer;
  const originals=new WeakMap(),attrs=["aria-label","title","placeholder","alt"];
  function english(text){
    if(!pattern || !/[가-힣]/.test(text))return text;
    const line=text.trim();
    if(Object.hasOwn(words,line))return text.replace(line,words[line]);
    return text
      .replace(/^(.+)을 뺄까요\?$/, "Remove $1?")
      .replace(/^(.+) 설정을 초기화할까요\?$/, "Reset $1 settings?")
      .replace(/^(.+)의 선택한 채집 방식에 중앙 스프링클러, 이동속도 보정, 밭 보정이 필요해요\.$/,"$1 requires a center sprinkler, speed correction and field calibration.")
      .replace(/(\d+)번째 채집 순서에서 제외합니다\./,"Remove field $1 from the rotation.")
      .replace(/(.+)을 (\d+)번째로 옮겼어요\./,"Moved $1 to position $2.")
      .replace(/‘계속’을 선택한 품목은 순서에 계속 남아요\./g,"Infinite recipes stay in the rotation.")
      .replace(/(\d+)종 선택 · 지금 출발 가능 (\d+)종/g,"$1 selected · $2 ready")
      .replace(/벌 (\d+)마리 필요/g,"Requires $1 bees")
      .replace(/(\d+)번 벌집/g,"Hive $1")
      .replace(/(\d+)번 밭/g,"Field $1")
      .replace(/(\d+)번 제작 (재료|수량|반복 설정|반복 횟수)/g,(_,n,k)=>"Recipe "+n+" "+({"재료":"item","수량":"amount","반복 설정":"repeat mode","반복 횟수":"repeats"})[k])
      .replace(/(\d+)번/g,"#$1")
      .replace(/(\d+)차 /g,"Cycle $1 · ")
      .replace(/화분 슬롯 (\d+) 밭 채집/g,"Gather in slot $1 field")
      .replace(/(\d+)시간(?: 주기)?/g,"$1 h")
      .replace(/약 (\d+)분 남음/g,"~$1 min left")
      .replace(/(\d+)분 후 재시도/g,"retry in $1 min")
      .replace(/(\d+)분/g,"$1 min")
      .replace(/(\d+)시/g,"$1:00")
      .replace(/(\d+)초 대기/g,"Wait $1 s")
      .replace(/(\d+)회/g,"×$1")
      .replace(/(\d+)마리/g,"$1")
      .replace(/(\d+)개 사용/g,"×$1")
      .replace(/(\d+)개/g,"×$1")
      .replace(/([\d.]+)칸/g,"$1 tiles")
      .replace(/연속 (\d+)바퀴/g,"$1 passes")
      .replace(/(\d+)번째 바퀴/g,"Pass $1")
      .replace(/(\d+)차/g,"Cycle $1")
      .replace(pattern,key=>words[key]);
  }
  function japanese(text){
    if(!pattern || !/[가-힣]/.test(text))return text;
    const line=text.trim();
    if(Object.hasOwn(ja,line))return text.replace(line,ja[line]);
    return text
      .replace(/^(.+)을 뺄까요\?$/, "$1を外しますか？")
      .replace(/^(.+) 설정을 초기화할까요\?$/, "$1の設定を初期化しますか？")
      .replace(/^(.+)의 선택한 채집 방식에 중앙 스프링클러, 이동속도 보정, 밭 보정이 필요해요\.$/,"$1ではスプリンクラーを中央に設定し、移動速度と畑の位置を調整してください。")
      .replace(/(\d+)번째 채집 순서에서 제외합니다\./,"採集順の$1番目から外します。")
      .replace(/(.+)을 (\d+)번째로 옮겼어요\./,"$1を$2番目に移動しました。")
      .replace(/‘계속’을 선택한 품목은 순서에 계속 남아요\./g,"「無限」を選んだレシピは繰り返し作成されます。")
      .replace(/(\d+)종 선택 · 지금 출발 가능 (\d+)종/g,"$1種選択 · 出発可能 $2種")
      .replace(/벌 (\d+)마리 필요/g,"蜂が$1匹必要")
      .replace(/(\d+)번 벌집/g,"$1番の巣")
      .replace(/(\d+)번 밭/g,"畑 $1")
      .replace(/(\d+)번 제작 (재료|수량|반복 설정|반복 횟수)/g,(_,n,k)=>"レシピ"+n+" "+({"재료":"材料","수량":"数量","반복 설정":"繰り返し設定","반복 횟수":"繰り返し回数"})[k])
      .replace(/(\d+)번/g,"$1番")
      .replace(/화분 슬롯 (\d+) 밭 채집/g,"スロット$1の畑で採集")
      .replace(/(\d+)시간(?: 주기)?/g,"$1時間")
      .replace(/약 (\d+)분 남음/g,"残り約$1分")
      .replace(/(\d+)분 후 재시도/g,"$1分後に再試行")
      .replace(/(\d+)분/g,"$1分")
      .replace(/(\d+)시/g,"$1時")
      .replace(/(\d+)초 대기/g,"$1秒待機")
      .replace(/(\d+)회/g,"$1回")
      .replace(/(\d+)마리/g,"$1匹")
      .replace(/(\d+)개/g,"$1個")
      .replace(/([\d.]+)칸/g,"$1マス")
      .replace(/연속 (\d+)바퀴/g,"連続$1周")
      .replace(/(\d+)번째 바퀴/g,"$1周目")
      .replace(/(\d+)차/g,"第$1回")
      .replace(pattern,key=>ja[key]??key)
      .replace(/([ぁ-ヿ一-龯])\.(?=\s|$)/g,"$1。");
  }
  const label=value=>language==="ja"?japanese(value):language==="en"?english(value):value;
  function renderLabel(node,key,raw){
    if(!raw)return;
    let saved=originals.get(node);
    const before=saved?.[key];
    const source=before && before.shown===raw?before.source:raw;
    if(!before && !/[가-힣]/.test(source))return;
    const shown=label(source);
    if(!saved){saved={};originals.set(node,saved)}
    saved[key]={source,shown};
    if(shown===raw)return;
    if(key==="text")node.data=shown;
    else node.setAttribute(key,shown);
  }
  function translate(node){
    if(node.nodeType===3){renderLabel(node,"text",node.data);return}
    if(node.nodeType!==1 || /^(SCRIPT|STYLE|TEXTAREA|SVG)$/.test(node.tagName))return;
    for(const key of attrs)if(node.hasAttribute(key))renderLabel(node,key,node.getAttribute(key));
    for(const child of node.childNodes)translate(child);
  }
  function apply(lang,mode){
    language=["en","ja"].includes(lang)?lang:"ko";
    theme=mode==="light"?"light":"dark";
    document.documentElement.lang=language;
    document.documentElement.dataset.theme=theme;
    $("ui-language").value=language;
    $("ui-theme").value=theme;
    translate(document.body);
    $("search").placeholder=language==="en"?"Search":language==="ja"?"設定を検索":"설정 검색";
    window.chrome?.webview?.postMessage("theme-"+theme);
    if(fieldDialog.open)layoutFieldEditor();
  }
  function init(info,rpc){
    words=info.english||{};
    ja=info.japanese||{};
    const keys=Object.keys(words).sort((a,b)=>b.length-a.length);
    pattern=keys.length?new RegExp(keys.map(k=>k.replace(/[.*+?^\${}()|[\]\\]/g,"\\$&")).join("|"),"g"):null;
    const [lang,mode]=(info.appearance||"ko dark").split(" ");
    apply(lang,mode);
    observer=new MutationObserver(changes=>{
      if(language==="ko")return;
      for(const change of changes){
        if(change.type==="childList"){
          for(const el of change.addedNodes)if(el.isConnected)translate(el);
        }else if(change.type==="attributes"){
          const k=change.attributeName;
          renderLabel(change.target,k,change.target.getAttribute(k));
        }else translate(change.target);
      }
    });
    observer.observe(document.body,{childList:true,subtree:true,characterData:true,attributes:true,attributeFilter:attrs});
    const inputs=[$("ui-language"),$("ui-theme")];
    async function change(){
      const previous=[language,theme];
      inputs.forEach(el=>el.disabled=true);
      apply(inputs[0].value,inputs[1].value);
      try{await rpc("appearance",{language,theme})}
      catch{apply(...previous);toast("앱 설정을 저장하지 못했어요.")}
      finally{inputs.forEach(el=>el.disabled=false)}
    }
    inputs.forEach(el=>el.addEventListener("change",change));
  }
  return {init,label,english,japanese,get language(){return language}};
})();
