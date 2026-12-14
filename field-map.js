// Movement legs in field tiles, in the same key order as patterns/*.ahk.
// U/D and L/R follow the two inversion switches. F is the absolute forward key.
function patternLegs(shape,size,reps,facingcorner,move) {
  const sqrt=Math.sqrt;
  switch(shape) {
    case "Auryn": {
      const AurynDelay=175;
      for(let i=1;i<=reps;i++){
        move("U",AurynDelay*9/2000*size*i*1.1);
        move("LU",AurynDelay*9/2000*size*i*1.1*1.4);
        move("L",AurynDelay*9/2000*size*i*1.1);
        move("DL",AurynDelay*9/2000*size*i*1.1*3*1.4);
        move("L",AurynDelay*9/2000*size*i*1.1);
        move("LU",AurynDelay*9/2000*size*i*1.1*1.4);
        move("U",AurynDelay*9/2000*size*i*1.1);
        move("RU",AurynDelay*9/2000*size*i*1.1*1.4);
        move("R",AurynDelay*9/2000*size*i*1.1);
        move("DR",AurynDelay*9/2000*size*i*1.1*3*1.4);
        move("R",AurynDelay*9/2000*size*i*1.1);
        move("RU",AurynDelay*9/2000*size*i*1.1*1.4);
        move("U",AurynDelay*9/2000*size*i*1.1*2);
        move("LU",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("L",AurynDelay*9/2000*size*i*1.1*2);
        move("DL",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("D",AurynDelay*9/2000*size*i*1.1*2);
        move("DR",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("R",AurynDelay*9/2000*size*i*1.1*2);
        move("RU",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("U",AurynDelay*9/2000*size*i*1.1*2);
        move("LU",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("L",AurynDelay*9/2000*size*i*1.1*2);
        move("DL",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("D",AurynDelay*9/2000*size*i*1.1);
        move("DR",AurynDelay*9/2000*size*i*1.1*1.4);
        move("R",AurynDelay*9/2000*size*i*1.1);
        move("RU",AurynDelay*9/2000*size*i*1.1*3*1.4);
        move("R",AurynDelay*9/2000*size*i*1.1);
        move("DR",AurynDelay*9/2000*size*i*1.1*1.4);
        move("D",AurynDelay*9/2000*size*i*1.1);
        move("DL",AurynDelay*9/2000*size*i*1.1*1.4);
        move("L",AurynDelay*9/2000*size*i*1.1);
        move("LU",AurynDelay*9/2000*size*i*1.1*1.4);
        move("L",AurynDelay*9/2000*size*i*1.1);
        move("DL",AurynDelay*9/2000*size*i*1.1*1.4);
        move("D",AurynDelay*9/2000*size*i*1.1*2);
        move("DR",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("R",AurynDelay*9/2000*size*i*1.1*2);
        move("RU",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("U",AurynDelay*9/2000*size*i*1.1*2);
        move("LU",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("L",AurynDelay*9/2000*size*i*1.1*2);
        move("DL",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("D",AurynDelay*9/2000*size*i*1.1*2);
        move("DR",AurynDelay*9/2000*size*i*1.1*2*1.4);
        move("R",AurynDelay*9/2000*size*i*1.1*2);
        move("RU",AurynDelay*9/2000*size*i*1.1*2*1.4);
      }
      break;
    }
    case "Kettle": {
      // Fixed Pine Tree pattern. Relative yaw is measured in 45-degree steps.
      let yaw=0;
      const step=(keys,length)=>move(keys,length,yaw);
      for(let pass=0;pass<2;pass++){
        step("L",3.125);step("U",1.5625);step("R",6.25);step("U",1.5625);step("L",6.25);
        yaw-=1;
        step("DL",6.25);step("DL",3.5);step("UR",1.5);step("DR",1.5625);step("UR",6.25);step("DR",1.5625);step("DL",3.125);
        yaw+=1;
        step("D",3.125);step("R",1.5625);step("U",6.25);step("R",1.5625);step("R",3.5);step("L",1.5);step("D",6.25);
        yaw-=2;
        step("U",6.25);step("R",1.5625);step("D",6.25);step("R",1.5625);step("U",3.125);
        yaw+=2;
        step("UL",3.125);step("UR",1.5625);step("DR",6.25);step("UR",1.5625);step("UL",6.25);
        yaw-=1;
        step("L",6.25);step("D",1.8625);step("R",6.25);step("D",1.8625);step("L",3.125);
        yaw+=1;
        step("DL",3.125);step("DR",1.5625);step("UR",6.25);step("DR",1.5625);step("DL",6.25);
        yaw-=2;
        step("UR",6.25);step("DR",1.5625);step("DL",6.25);step("DR",1.5625);step("UR",3.125);
        yaw+=2;
      }
      break;
    }
    case "snake": {
      move("L",4*size);
      move("U",2*size);
      move("R",8*size);
      move("U",2*size);
      move("L",8*size);
      move("DR",8*size*Math.SQRT2);
      move("L",8*size);
      move("U",2*size);
      move("R",8*size);
      move("U",6.7*size+10);
      move("R",6+reps);
      move("RU",3);
      move("L",2+reps);
      move("D",5);
      move("L",8*size);
      move("D",2*size);
      move("R",8*size);
      move("D",2*size);
      move("L",8*size);
      move("D",2*size);
      move("R",8*size);
      move("D",3*size);
      move("L",8*size);
      move("RU",4*size*Math.SQRT2);
      break;
    }
    case "Diamonds": {
      for(let i=1;i<=reps;i++){
        move("LU",5*size+i);
        move("RU",5*size+i);
        move("DR",5*size+i);
        move("DL",5*size+i);
      }
      break;
    }
    case "e_lol": {
      const spacingDelay=274;
      move("L",spacingDelay*9/2000*(reps*2+1));
      move("D",5*size);
      for(let i=1;i<=reps;i++){
        move("R",spacingDelay*9/2000);
        move("U",5*size);
        move("R",spacingDelay*9/2000);
        move("D",(1094+25*facingcorner)*9/2000*size);
      }
      move("L",spacingDelay*9/2000*(reps*2+0.5));
      move("U",5*size);
      for(let i=1;i<=reps;i++){
        move("R",spacingDelay*9/2000);
        move("D",(1094+25*facingcorner)*9/2000*size);
        move("R",spacingDelay*9/2000*1.5);
        move("U",5*size);
      }
      break;
    }
    case "Fork": {
      const CForkGap=0.75;
      const CForkDiagonal = CForkGap*sqrt(2);
      const CForkLength = (40-CForkGap*16-CForkDiagonal*4)/6;
      if(facingcorner){
        move("F",1.5);
      }
      move("DL",CForkDiagonal*2);
      move("L",((reps-1)*4+2)*CForkGap);
      move("LU",CForkDiagonal*2);
      for(let i=1;i<=reps;i++){
        move("U",CForkLength*size);
        move("R",CForkGap*2);
        move("D",CForkLength*size);
        move("R",CForkGap*2);
      }
      move("U",CForkLength*size);
      move("R",CForkGap*2);
      move("D",CForkLength*size);
      break;
    }
    case "Lines": {
      for(let i=1;i<=reps;i++){
        move("U",11*size);
        move("L",1);
        move("D",11*size);
        move("L",1);
      }
      for(let i=1;i<=reps;i++){
        move("U",11*size);
        move("R",1);
        move("D",11*size);
        move("R",1);
      }
      break;
    }
    case "Slimline": {
      move("L",(4*size)+(reps*0.1)-0.1);
      move("R",8*size);
      move("L",4*size);
      break;
    }
    case "Snake": {
      for(let i=1;i<=reps;i++){
        move("L",11*size);
        move("U",1);
        move("R",11*size);
        move("U",1);
      }
      for(let i=1;i<=reps;i++){
        move("L",11*size);
        move("D",1);
        move("R",11*size);
        move("D",1);
      }
      break;
    }
    case "Squares": {
      for(let i=1;i<=reps;i++){
        move("U",5*size+i);
        move("L",5*size+i);
        move("D",5*size+i);
        move("R",5*size+i);
      }
      break;
    }
    case "stationary": {
      break;
    }
    case "SuperCat": {
      for(let i=1;i<=reps;i++){
        move("L",1.25*size);
        move("U",7*size);
        move("L",1.25*size);
        move("D",6.66*size);
        move("L",1.25*size);
        move("U",7*size);
        move("L",2*size);
        move("D",6.5*size);
      }
      for(let i=1;i<=reps;i++){
        move("R",1.25*size);
        move("U",7*size);
        move("R",1*size);
        move("D",6.66*size);
        move("R",1.25*size);
        move("U",7*size);
        move("R",1.25*size);
        move("D",6.5*size);
      }
      break;
    }
    case "XSnake": {
      for(let i=1;i<=reps;i++){
        move("L",4*size);
        move("U",2*size);
        move("R",8*size);
        move("U",2*size);
        move("L",8*size);
        move("DR",8*size*Math.SQRT2);
        move("L",8*size);
        move("U",2*size);
        move("R",8*size);
        move("U",6.7*size);
        move("L",8*size);
        move("D",2*size);
        move("R",8*size);
        move("D",2*size);
        move("L",8*size);
        move("D",2*size);
        move("R",8*size);
        move("D",3*size);
        move("L",8*size);
        move("RU",4*size*Math.SQRT2);
      }
      break;
    }
  }
}

// Coordinates are in tiles in the original camera view. The sprinkler
// routine uses timed travel at 18 studs/s, with four studs per tile.
const mapExtents = {
  sunflower:[2000,1250],dandelion:[1000,2500],mushroom:[1750,1250],
  blueflower:[750,2750],clover:[1500,2000],spider:[2000,2000],
  strawberry:[2000,1500],bamboo:[1250,3000],pineapple:[3000,1750],
  stump:[1500,1500],cactus:[2500,1500],pumpkin:[2500,1500],
  pine:[1750,2500],rose:[1500,2500],mountain:[1500,2250],
  pepper:[2250,1500],coconut:[2250,1500]
};
function fieldPlan({field,shape,spot,dist,size,reps,rotate,turns,flipX,flipY,type,limits}) {
  const [travelX,travelY]=(mapExtents[field]||[2000,2000]).map(ms=>ms*0.0045);
  // The entry camera looks along the long axis of Bamboo (18 by 39).
  // The timed placement offsets are not the actual field dimensions.
  const [w,h]=field==="bamboo"?[9,19.5]:[travelX,travelY];
  const cycles=[];
  const count=({None:0,Basic:1,Silver:2,Golden:3,Diamond:4,Supreme:1})[type]??0;
  const side=spot.toLowerCase(), upper=side.includes("upper"), left=side.includes("left");
  const dx=left?-1:side.includes("right")?1:0, dy=upper?-1:side.includes("lower")?1:0;
  const x=count?dx*travelX*dist/10:0, y=count?dy*travelY*dist/10:0;
  const sx=left?4.5:-4.5, sy=upper?4.5:-4.5;
  const sprinklers=[[x,y],[x,y+sy],[x+sx,y+sy],[x+sx,y]].slice(0,count);
  const route=[[x,y]], angle=(rotate==="Left"?-1:rotate==="Right"?1:0)*turns*Math.PI/4;
  const corner=rotate==="Left" && turns===1 && upper && (left||!dx) &&
    (field==="pine"||field==="spider"||field==="pineapple"&&left);
  let aligned=false;
  const walk=(keys,length,yaw=0)=>{
    const heading=angle+yaw*Math.PI/4;
    const px=(keys.includes("L")?-1:keys.includes("R")?1:0)*(shape!=="Kettle" && flipX?-1:1);
    const py=keys==="F"?-1:(keys.includes("U")?-1:keys.includes("D")?1:0)*(shape!=="Kettle" && flipY?-1:1);
    const [a,b]=route.at(-1), d=length/Math.hypot(px,py);
    let tx=a+d*(px*Math.cos(heading)-py*Math.sin(heading)),ty=b+d*(px*Math.sin(heading)+py*Math.cos(heading));
    // CornerXSnake and Kettle deliberately walk into the corner walls.
    // Simulate contact for the diagram only, never for macro input.
    if(shape==="snake" || shape==="Kettle"){
      const cx=Math.min(w,Math.max(-w,tx)),cy=Math.min(h,Math.max(-h,ty));
      if(Math.abs(tx-cx)+Math.abs(ty-cy)>.01)aligned=true;
      tx=cx;ty=cy;
    }
    if(Math.hypot(tx-a,ty-b)>.001)route.push([tx,ty]);
  };
  const dynamic=["token","roam","hunt"].includes(shape);
  let radius=0;
  if(shape==="token"){
    radius=Math.min(size*2.75,3.75,field==="stump"?Math.min(2.5,size*2.25+.2):Infinity);
  } else if(dynamic){
    // Same first lane and reversal as FieldCoverageStep, without live detours.
    const [l,r,b,f]=limits||[-w,w,-h,h], wide=r-l>=f-b;
    const low=(wide?b:l)+1.1, high=(wide?f:r)-1.1;
    const lanes=Math.max(1,Math.ceil((high-low)/(shape==="hunt"?1.55:1.35)));
    const first=Math.max(0,Math.min(lanes,Math.round(-low*lanes/(high-low))));
    let dir=1;
    for(let i=first;i>=0;i+=dir){
      const cross=low+(high-low)*i/lanes, last=route.at(-1);
      const along=route.length%4===1?(wide?r:f)-1.1:(wide?l:b)+1.1;
      route.push(wide?[last[0],-cross]:[cross,last[1]],wide?[along,-cross]:[cross,-along]);
      if(i===lanes)dir=-1;
    }
  } else {
    // F13 restarts the movement program at the previous endpoint. The
    // sprinkler is placed only once. Stop after a closed cycle or six passes.
    for(let pass=0;pass<(shape==="snake"?6:1);pass++){
      const from=route.length-1, [a,b]=route[from];
      patternLegs(shape,size,reps,+corner,walk);
      const [endX,endY]=route.at(-1);
      const closed=Math.hypot(endX-a,endY-b)<.01;
      cycles.push({from,to:route.length-1,closed});
      if(closed)break;
    }
  }
  return {w,h,route,sprinklers,dynamic,radius,angle,aligned,cycles};
}

function renderFieldMap(option) {
  const box=$("field-map");
  if(!box)return;
  box.stop?.();
  const e=editor.elements,shape=e.pattern.value, field=e.field.value;
  const num=(name,min,max)=>Math.min(max,Math.max(min,Math.round(Number(option(name).value)||0)));
  const type=editor.dataset.sprinkler || "None", limits=JSON.parse(editor.dataset.limits||"null");
  const size={extraSmall:.25,small:.5,medium:1,large:1.5,extraLarge:2}[e.size.value]||1;
  const plan=fieldPlan({field,shape,spot:e.spot.value,dist:num("FieldSprinklerDist",0,10),size,
    reps:num("FieldPatternReps",1,20),rotate:option("FieldRotateDirection").value,turns:num("FieldRotateTimes",0,8),
    flipX:option("FieldPatternInvertLR").checked,flipY:option("FieldPatternInvertFB").checked,type,limits});
  // Quarter turns keep the board axis-aligned. Show the same orientation
  // as the camera after setup, while retaining the original placement view.
  const view=$("plan-view"), quarter=Math.round(plan.angle/(Math.PI/2));
  view.hidden=quarter%4===0 || Math.abs(plan.angle-quarter*Math.PI/2)>.001;
  const camera=!view.hidden && (box.dataset.view||"camera")==="camera";
  view.textContent=camera?"채집 시점 ⇄":"설치 시점 ⇄";
  view.title=camera?"설치 시점으로 전환":"채집 시점으로 전환";
  view.onclick=()=>{box.dataset.view=camera?"setup":"camera"; renderFieldMap(option)};
  if(camera){
    const cos=Math.round(Math.cos(plan.angle)),sin=Math.round(Math.sin(plan.angle));
    const orient=([x,y])=>[x*cos+y*sin,y*cos-x*sin];
    plan.route=plan.route.map(orient);
    plan.sprinklers=plan.sprinklers.map(orient);
    if(!cos)[plan.w,plan.h]=[plan.h,plan.w];
    plan.angle=0;
  }
  const {sprinklers,w,h,angle,radius,dynamic,cycles}=plan;
  const multiple=cycles.length>1;
  const chooser=$("plan-cycle");
  chooser.hidden=!multiple;
  const selected=multiple?box.dataset.cycle||"all":"all";
  for(const button of chooser.children){
    button.setAttribute("aria-pressed",String(button.value===selected));
    if(button.value==="last")button.textContent=cycles.at(-1)?.closed?"반복 경로":"마지막";
    button.onclick=()=>{box.dataset.cycle=button.value;renderFieldMap(option)};
  }
  const first=cycles[0],last=cycles.at(-1);
  const route=selected==="first"?plan.route.slice(0,first.to+1):selected==="last"?plan.route.slice(last.from):plan.route;
  const canvas=$("field-plan"), ctx=canvas.getContext("2d");
  if(canvas.dataset.field!==field){
    canvas.dataset.field=field;
    const photo=new Image();
    canvas.photo=photo;
    photo.onload=()=>box.redraw?.();
    photo.src="ui/fields/"+field+".webp";
  }
  const tools=$("plan-tools"), steps=route.length-1;
  tools.hidden=!steps;
  const start=plan.route[0], slot=spots[e.spot.value];
  const location=[start[0]<0?"왼쪽":start[0]>0?"오른쪽":"",start[1]<0?"위":start[1]>0?"아래":""].filter(Boolean).join(" ");
  $("plan-start").textContent=camera?(location||"중앙"):(start[0]||start[1])?slot:"중앙";
  $("plan-start").title="설치 시점 기준 "+(sprinklers.length?slot:"중앙");
  const title={None:"없음",Basic:"기본",Silver:"실버",Golden:"골든",Diamond:"다이아몬드",Supreme:"슈프림"}[type];
  $("plan-water").textContent=title+(sprinklers.length?" "+sprinklers.length+"개":"");
  $("plan-route").textContent=radius?"최대 반경 "+Math.round((radius+Number.EPSILON)*100)/100+"칸":dynamic?"예상 순회 경로":steps?"한 주기 이동 경로":"제자리 채집";
  $("plan-note").textContent=radius?(field==="stump"?"토큰을 따라간 뒤 시작점으로 돌아옵니다.":"범위 안의 토큰에 따라 이동합니다."):
    dynamic?(limits?"보정한 범위 기준입니다.":"보정 전 예시입니다.")+(shape==="hunt"?" 토큰에 따라 경로가 바뀝니다.":""):
    plan.aligned?"모서리에서 벽에 닿는다고 가정한 경로입니다.":!sprinklers.length?"스프링클러를 끄면 중앙에서 시작합니다.":"설치 순서대로 번호를 표시합니다.";
  if(multiple){
    $("plan-route").textContent=selected==="first"?"첫 바퀴":selected==="last"?cycles.length+"번째 바퀴":"연속 "+cycles.length+"바퀴";
    $("plan-note").textContent=selected==="all"?"점선은 초반, 실선은 마지막 바퀴":selected==="last"?"주황색 점은 이번 바퀴의 출발점":"설치 직후 이동 경로";
  }
  canvas.setAttribute("aria-label",[fields[field],$("plan-start").textContent+" 시작",patterns[shape],$("plan-water").textContent].join(", "));
  const pts=route.concat(sprinklers,[[w,h],[-w,-h]]);
  const xs=pts.map(p=>p[0]),ys=pts.map(p=>p[1]);
  const xmin=Math.min(...xs), xmax=Math.max(...xs), ymin=Math.min(...ys), ymax=Math.max(...ys);
  function draw(index,progress=1){
    const W=canvas.clientWidth||370,H=canvas.clientHeight||170,dpr=Math.min(3,window.devicePixelRatio||1.5)*1.25;
    canvas.width=Math.round(W*dpr);canvas.height=Math.round(H*dpr);
    ctx.setTransform(canvas.width/W,0,0,canvas.height/H,0,0);
    const k=Math.min((W-36)/(xmax-xmin),(H-32)/(ymax-ymin));
    const X=x=>W/2+(x-(xmin+xmax)/2)*k,Y=y=>H/2+(y-(ymin+ymax)/2)*k;
    const circle=(x,y,r,color,stroke,line=1.5)=>{
      ctx.beginPath();ctx.arc(x,y,r,0,Math.PI*2);ctx.fillStyle=color;ctx.fill();
      if(stroke){ctx.strokeStyle=stroke;ctx.lineWidth=line;ctx.stroke()}
    };
    ctx.lineJoin="round";ctx.lineCap="round";
    const light=document.documentElement.dataset.theme==="light";
    ctx.fillStyle=light?"#e8efe9":"#16191c";ctx.fillRect(0,0,W,H);
    ctx.beginPath();
    if(field==="stump")ctx.ellipse(X(0),Y(0),w*k,h*k,0,0,2*Math.PI);
    else ctx.roundRect(X(-w),Y(-h),2*w*k,2*h*k,Math.min(5,w*k,h*k));
    ctx.fillStyle="#c7e2b8";ctx.fill();ctx.strokeStyle="#84ae79";ctx.stroke();
    ctx.save();ctx.clip();
    if(canvas.photo.naturalWidth){
      const photo=canvas.photo,scale=Math.max(2*w*k/photo.naturalWidth,2*h*k/photo.naturalHeight);
      const dw=photo.naturalWidth*scale,dh=photo.naturalHeight*scale;
      ctx.globalAlpha=.53;
      ctx.drawImage(photo,X(0)-dw/2,Y(0)-dh/2,dw,dh);
      ctx.globalAlpha=1;
    }
    const grid=Math.max(8,k);
    for(let i=0;i<2*w*k/grid;i++)for(let j=0;j<2*h*k/grid;j++){
      const x=X(-w)+i*grid,y=Y(-h)+j*grid;
      if((i+j)%2===0){ctx.fillStyle="#ffffff27";ctx.fillRect(x,y,grid,grid)}
      if((i*5+j*3)%7===0)circle(x+grid/2,y+grid/2,1.6,"#ffffffe0");
    }
    ctx.restore();
    const line=(points,color,width,dash=[])=>{
      ctx.beginPath();ctx.setLineDash(dash);
      for(const [x,y] of points)ctx.lineTo(X(x),Y(y));
      ctx.strokeStyle=color;ctx.lineWidth=width;ctx.stroke();ctx.setLineDash([]);
    };
    if(sprinklers.length>1)line([...sprinklers,start],"#3084af",1.5,[2,4]);
    if(radius){
      ctx.setLineDash([4,3]);circle(X(0),Y(0),radius*k,"#ffcf424d","#926306",2);ctx.setLineDash([]);
    }
    if(steps){
      if(multiple && selected==="all"){
        line(route.slice(0,last.from+1),"#587e87",1.5,[3,3]);
        line(route.slice(last.from),"#fffdf3",4.5);
        line(route.slice(last.from),"#223b4e",2.25);
      } else {
        line(route,"#fffdf3",4.5);
        line(route,"#223b4e",2.25,dynamic?[5,4]:[]);
      }
      if(index){
        const path=route.slice(0,index);
        path.push(cursor(index,progress));
        line(path,"#dc7917",3);
      }
      const a=route[index?index-1:0],b=route[index||1];
      const direction=Math.atan2(b[1]-a[1],b[0]-a[0]);
      ctx.save();ctx.translate(X(b[0]),Y(b[1]));ctx.rotate(direction);
      ctx.beginPath();ctx.moveTo(5,0);ctx.lineTo(-6,-5);ctx.lineTo(-6,5);ctx.closePath();
      ctx.fillStyle="#bc4f08";ctx.strokeStyle="white";ctx.lineWidth=2;ctx.stroke();ctx.fill();ctx.restore();
    }
    ctx.textAlign="center";ctx.textBaseline="middle";ctx.font="bold 10px system-ui";
    const ax=X(start[0]),ay=Y(start[1]);
    const labelX=ax+(ax<W/2?-1:1)*29;
    if(labelX>16 && labelX<W-16){
      ctx.strokeStyle="#1b1916";ctx.lineWidth=3;ctx.strokeText(Appearance.label("시작"),labelX,ay-12);ctx.fillStyle="#ffde80";ctx.fillText(Appearance.label("시작"),labelX,ay-12);
    }
    circle(ax,ay,11,"#ffcf39","#5b4210",1.5);
    if(!sprinklers.length)circle(ax,ay,3,"#523b0a");
    sprinklers.forEach(([x,y],i)=>{
      circle(X(x),Y(y),7.5,"#14679b","#fff",1);
      ctx.fillStyle="white";ctx.fillText(i+1,X(x),Y(y)+.4);
    });
    if(selected==="last" && !index)circle(X(route[0][0]),Y(route[0][1]),4,"#d45407","white");
    if(index){
      const [x,y]=cursor(index,progress);
      circle(X(x),Y(y),5,"#d45407","white",2);
    }
    ctx.save();ctx.translate(19,20);ctx.rotate(angle);
    ctx.beginPath();ctx.moveTo(0,-9);ctx.lineTo(6,7);ctx.lineTo(0,4);ctx.lineTo(-6,7);ctx.closePath();
    ctx.fillStyle=light?"#384659":"#dddde5";ctx.fill();ctx.restore();
    ctx.fillStyle=light?"#384659":"#dddde5";ctx.fillText(Appearance.label("시점"),19,40);
    $("plan-counter").textContent=index?index+" / "+steps:"전체";
  }
  $("plan-zoom").onclick=()=>{
    const large=box.classList.toggle("expanded");
    $("plan-zoom").textContent=large?"축소":"확대";
    $("plan-zoom").setAttribute("aria-pressed",String(large));
  };
  let step=0, animation=0;
  function cursor(i,t){
    const [a,b]=route[i-1], [x,y]=route[i];
    return [a+(x-a)*t,b+(y-b)*t];
  }
  function playState(playing){
    const button=$("plan-play");
    button.textContent=playing?"Ⅱ":"▶";
    button.title=playing?"재생 멈춤":"경로 재생";
    button.setAttribute("aria-label",button.title);
  }
  function stop(){
    cancelAnimationFrame(animation);
    animation=0;
    playState(false);
  }
  function select(i){stop();draw(step=i)}
  box.stop=stop;
  $("plan-back").onclick=()=>select((step+steps)%(steps+1));
  $("plan-next").onclick=()=>select((step+1)%(steps+1));
  $("plan-counter").onclick=()=>select(0);
  $("plan-play").onclick=()=>{
    if(animation){stop();draw(step);return}
    if(step===steps)step=0;
    let start=performance.now();
    playState(true);
    step++;
    const next=now=>{
      if(!fieldDialog.open){stop();return}
      const [x,y]=route[step], [a,b]=route[step-1];
      const duration=Math.min(850,Math.max(160,70*Math.hypot(x-a,y-b)));
      const t=Math.min(1,Math.max(0,(now-start)/duration));
      draw(step,t);
      if(t>=1){
        if(step===steps){stop();return}
        step++;start=now;
      }
      animation=requestAnimationFrame(next);
    };
    animation=requestAnimationFrame(next);
  };
  box.redraw=()=>draw(step);
  draw(0);
}
