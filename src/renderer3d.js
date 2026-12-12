/* Local WebGL renderer. Simulation remains in the existing game scripts.
 * Original vehicle/building/infantry meshes; selected scenery GLBs by Kenney (CC0).
 * Build: npm run build:3d. No CDN, network imports or runtime asset downloads. */
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
import { TANK_VISUALS, LIGHTING } from './visual-profiles.js';
import paintNormalURL from '../assets/materials/paint-normal.jpg';
import paintRoughnessURL from '../assets/materials/paint-roughness.jpg';
import concreteNormalURL from '../assets/materials/concrete-normal.jpg';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import rockBytes from '../assets/models/rock.glb';
import barrelBytes from '../assets/models/barrel.glb';
import tentBytes from '../assets/models/tent.glb';
import mbtHullBytes from '../assets/models/mbt-hull.glb';
import paletteURL from '../assets/models/colormap.png';

const PI = Math.PI, TAU3 = Math.PI * 2;
const zAxis = new THREE.Vector3(0, 0, 1);
const tmp = new THREE.Vector3();
const groundPlane = new THREE.Plane(zAxis, 0);
const ray = new THREE.Raycaster();
const pointer = new THREE.Vector2();
const materials = new Map(), geometries = new Map(), prototypes = new Map();
let renderer, scene, camera, sunlight, terrain, terrainTexture, terrainSource, terrainVersion, sessionRef;
let decalMesh, decalTexture, decalCanvas, decalContext, decalSource, decalTime = -1;
let scenery, fogMesh, fogTexture, fogCanvas, fogContext, fogMask, fogMaskContext, fogPixels, fogTime = -1;
let effects, effectGeometry, effectMaterial, sparkMaterial, dummy, selectionGeo;
let wanted = true, failed = false, profile = 'high';
let lossMessage = false, hemisphere, environmentTarget, environmentDirty = false, lightingKey = 'day';
const surfaceMaps = {};
const records = new Map();
const wrecks = [];
const visualParticles = [];
let debrisGeometry, debrisConcrete, debrisMetal, visualFxTime = 0;
const imported = {};
const metrics = { draws: 0, triangles: 0, models: 0 };
const api = {
  active: false, available: false, assetsReady: false, metrics,
  angle: 58,
  get lighting() { return lightingKey; },
  setLighting(key) {
    lightingKey = LIGHTING[key] ? key : 'day';
    applyLighting();
    const select = document.getElementById('lightingMode'); if (select) select.value = lightingKey;
    const button = document.getElementById('btnLighting'); if (button) button.textContent = LIGHTING[lightingKey].label;
  },
  inspectSelection() {
    if (!this.active) return false;
    const e = playerSelection()[0];
    if (!e) { notify('Выберите машину или бойца для осмотра', 'warn'); return false; }
    G.cam.zoom = e.kind === 'building' ? 2 : 3.2;
    this.angle = 42; centerOn(entCX(e), entCY(e));
    const slider = document.getElementById('cameraAngle'); if (slider) slider.value = this.angle;
    const value = document.getElementById('cameraAngleValue'); if (value) value.textContent = this.angle + '°';
    return true;
  },
  get enabled() { return wanted && !failed; },
  get yScale() { return Math.sin(this.angle * PI / 180); },
  get altitudeShift() { return 1 / Math.tan(this.angle * PI / 180); },
  get mode() { return wanted ? profile : 'classic'; },
  setMode(mode) {
    wanted = mode !== 'classic'; profile = mode === 'balanced' ? 'balanced' : 'high';
    failed = !!this.contextLost;
    if (!wanted) this.active = false;
    if (renderer) renderer.domElement.style.display = wanted && !failed ? 'block' : 'none';
    if (renderer) { renderer.shadowMap.enabled = profile === 'high'; renderer.shadowMap.needsUpdate = true; }
    updateStatus();
  },
  screenToWorld(x, y) {
    syncCamera();
    pointer.set(x / G.view.w * 2 - 1, 1 - y / G.view.h * 2);
    ray.setFromCamera(pointer, camera);
    ray.ray.intersectPlane(groundPlane, tmp);
    return { x: tmp.x, y: -tmp.y };
  },
  project(x, y, z = 0) {
    tmp.set(x, -y, z).project(camera);
    return { x: (tmp.x + 1) * G.view.w / 2, y: (1 - tmp.y) * G.view.h / 2 };
  },
  selectionY(e) { return e.y - ((e.def.alt || 0) + (e.def.cat === 'inf' ? 15 : 17)) * this.altitudeShift; },
  entityAt(wx, wy, filter) {
    syncCamera();
    const p = this.project(wx, wy);
    pointer.set(p.x / G.view.w * 2 - 1, 1 - p.y / G.view.h * 2);
    ray.setFromCamera(pointer, camera);
    const candidates = [];
    for (const item of records.values()) if (item.root.visible && (!filter || filter(item.entity))) candidates.push(item.root);
    scene.updateMatrixWorld(true);
    const hits = ray.intersectObjects(candidates, true);
    for (const hit of hits) {
      let node = hit.object;
      while (node && node.userData.entityId === undefined) node = node.parent;
      if (node) return records.get(node.userData.entityId)?.entity || null;
    }
    return null;
  },
  render
};
window.RTS3D = api;

function mat(key, color, metalness = 0, roughness = 0.8, extra = {}) {
  if (!materials.has(key)) { const material = new THREE.MeshStandardMaterial({ color, metalness, roughness, ...extra }); configureSurface(material, key); materials.set(key, material); }
  return materials.get(key);
}
const steel = () => mat('steel', '#434b4c', 0.78, 0.45);
const rubber = () => mat('rubber', '#181d1c', 0.05, 0.95);
const black = () => mat('black', '#151b1c', 0.35, 0.64);
const glass = () => mat('glass', '#244b58', 0.65, 0.16);
const sand = () => mat('sand', '#b4a184', 0, 0.94);
const sideColor = side => side === 'player' ? '#68d8e8' : '#ed865d';
const trim = side => mat('trim-' + side, sideColor(side), 0.35, 0.45);
function texture(seed, kind) {
  const c = document.createElement('canvas'); c.width = c.height = 256;
  const ctx = c.getContext('2d'); const random = mulberry32(seed);
  if (kind === 'camo') {
    ctx.fillStyle = '#8e9275'; ctx.fillRect(0, 0, 256, 256);
    for (let i = 0; i < 90; i++) {
      ctx.fillStyle = ['#5b6353', '#6b725b', '#aaa78a', '#474e46'][i % 4];
      const x = random() * 256, y = random() * 256;
      ctx.beginPath(); ctx.moveTo(x, y);
      for (let j = 0; j < 7; j++) ctx.lineTo(x + (random() - .5) * 100, y + (random() - .5) * 70);
      ctx.fill();
    }
  } else {
    const image = ctx.createImageData(256, 256);
    for (let i = 0; i < image.data.length; i += 4) {
      const n = random() * 65 + Math.sin(i / 16) * 8;
      image.data[i] = 148 + n; image.data[i + 1] = 136 + n; image.data[i + 2] = 112 + n; image.data[i + 3] = 255;
    }
    ctx.putImageData(image, 0, 0);
  }
  const t = new THREE.CanvasTexture(c); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.colorSpace = THREE.SRGBColorSpace;
  t.anisotropy = 4; return t;
}
function armor(side) {
  const key = 'armor-' + side;
  if (!materials.has(key)) {
    const camo = texture(743, 'camo');
    const m = new THREE.MeshStandardMaterial({ color: side === 'player' ? '#bdc4b6' : '#d6b592', map: camo, metalness: 0.36, roughness: .74 });
    configureSurface(m, key); materials.set(key, m);
  }
  return materials.get(key);
}
function configureSurface(material, key) {
  if ((key.startsWith('armor-') || key === 'steel') && surfaceMaps.paintNormal) {
    material.normalMap = surfaceMaps.paintNormal; material.normalScale.set(.28, .28);
    material.roughnessMap = surfaceMaps.paintRoughness; material.roughness = .95; material.needsUpdate = true;
  }
  if (['concrete','foundation','ruin'].includes(key) && surfaceMaps.concreteNormal) {
    material.normalMap = surfaceMaps.concreteNormal; material.normalScale.set(.8,.8); material.needsUpdate = true;
  }
}
async function loadSurfaceMaps() {
  const loader = new THREE.TextureLoader();
  const entries = await Promise.all([['paintNormal',paintNormalURL],['paintRoughness',paintRoughnessURL],['concreteNormal',concreteNormalURL]].map(async ([key,url]) => {
    const t = await loader.loadAsync(url); t.wrapS = t.wrapT = THREE.RepeatWrapping; t.repeat.set(2,2); t.anisotropy = 4; return [key,t];
  }));
  for (const [key,t] of entries) surfaceMaps[key] = t;
  for (const [key,material] of materials) configureSurface(material,key);
  api.materialMapsReady = true;
}
function applyLighting() {
  if (!renderer || !scene || !sunlight || !hemisphere) return;
  const p = LIGHTING[lightingKey];
  sunlight.color.set(p.sun); sunlight.intensity = p.intensity;
  hemisphere.color.set(p.sky); hemisphere.groundColor.set(p.ground); hemisphere.intensity = p.ambient;
  scene.environmentIntensity = p.environment; renderer.toneMappingExposure = p.exposure;
}
function createEnvironment() {
  // Original LDR sky/ground reflection environment, not a downloaded HDR photograph.
  const c = document.createElement('canvas'); c.width = 512; c.height = 256;
  const ctx = c.getContext('2d'), g = ctx.createLinearGradient(0,0,0,256);
  g.addColorStop(0,'#789dbb'); g.addColorStop(.45,'#d3e0df'); g.addColorStop(.51,'#dfcda9'); g.addColorStop(1,'#685c45');
  ctx.fillStyle = g; ctx.fillRect(0,0,512,256);
  ctx.fillStyle = '#fff3d4'; ctx.beginPath(); ctx.arc(145,65,9,0,TAU3); ctx.fill();
  const texture = new THREE.CanvasTexture(c); texture.colorSpace = THREE.SRGBColorSpace; texture.mapping = THREE.EquirectangularReflectionMapping;
  const generator = new THREE.PMREMGenerator(renderer), next = generator.fromEquirectangular(texture);
  if (environmentTarget) environmentTarget.dispose(); environmentTarget = next;
  scene.environment = next.texture; texture.dispose(); generator.dispose(); environmentDirty = false;
  api.environmentReady = true; applyLighting();
}
function geo(key, make) { if (!geometries.has(key)) geometries.set(key, make()); return geometries.get(key); }
function mesh(parent, geometry, material, x = 0, y = 0, z = 0) {
  const m = new THREE.Mesh(geometry, material); m.position.set(x, y, z); m.castShadow = m.receiveShadow = true; parent.add(m); return m;
}
function box(parent, sx, sy, sz, x, y, z, material) {
  return mesh(parent, geo(`b:${sx}:${sy}:${sz}`, () => new THREE.BoxGeometry(sx, sy, sz)), material, x, y, z);
}
function bevel(parent, sx, sy, sz, x, y, z, material, radius = .7) {
  return mesh(parent, geo(`bevel:${sx}:${sy}:${sz}:${radius}`, () => new RoundedBoxGeometry(sx,sy,sz,2,Math.min(radius,sx/4,sy/4,sz/4))), material, x,y,z);
}
function armorPrism(parent, length, width, height, x,y,z, material) {
  const cut = Math.min(length*.18,width*.26), shape = new THREE.Shape();
  shape.moveTo(-length/2+3,-width/2); shape.lineTo(length/2-cut,-width/2); shape.lineTo(length/2,-width/2+cut);
  shape.lineTo(length/2,width/2-cut);shape.lineTo(length/2-cut,width/2);shape.lineTo(-length/2+3,width/2);shape.lineTo(-length/2,width/2-3);shape.lineTo(-length/2,-width/2+3);shape.closePath();
  const geometry = geo(`prism:${length}:${width}:${height}`, () => { const g = new THREE.ExtrudeGeometry(shape,{depth:height,bevelEnabled:true,bevelSegments:1,steps:1,bevelSize:.65,bevelThickness:.5});g.translate(0,0,-height/2);return g; });
  return mesh(parent,geometry,material,x,y,z);
}
function cyl(parent, r, length, x, y, z, material, axis = 'z', sides = 12, rt = r) {
  const m = mesh(parent, geo(`c:${r}:${rt}:${length}:${sides}`, () => new THREE.CylinderGeometry(rt, r, length, sides)), material, x, y, z);
  if (axis === 'z') m.rotation.x = PI / 2;
  if (axis === 'x') m.rotation.z = PI / 2;
  return m;
}
function sphere(parent, r, x, y, z, material, sx = 1, sy = 1, sz = 1) {
  const m = mesh(parent, geo('s:' + r, () => new THREE.SphereGeometry(r, 12, 8)), material, x, y, z); m.scale.set(sx, sy, sz); return m;
}
function group(parent, name, x = 0, y = 0, z = 0) {
  const g = new THREE.Group(); g.name = name; g.position.set(x, y, z); parent.add(g); return g;
}
// Batch rigid parts by material. Pivots remain separate for turret/limb/rotor animation.
function batch(g) {
  for (const child of [...g.children]) if (child.isGroup) batch(child);
  const batches = new Map();
  for (const child of [...g.children]) {
    if (!child.isMesh || child.isInstancedMesh) continue;
    child.updateMatrix();
    const key = child.material.uuid;
    if (!batches.has(key)) batches.set(key, { material: child.material, parts: [] });
    const part = child.geometry.index ? child.geometry.toNonIndexed() : child.geometry.clone();
    batches.get(key).parts.push(part.applyMatrix4(child.matrix));
    g.remove(child);
  }
  for (const b of batches.values()) {
    const merged = mergeGeometries(b.parts, false);
    for (const p of b.parts) p.dispose();
    if (merged) mesh(g, merged, b.material);
  }
}
function cable(parent, points, material, radius = .8) {
  const curve = new THREE.CatmullRomCurve3(points.map(p => new THREE.Vector3(...p)));
  return mesh(parent, new THREE.TubeGeometry(curve, 12, radius, 5, false), material);
}
const chainDummy = new THREE.Object3D();
function updateChain(chain,phase,grousers){
  const {length,width,pads}=chain.userData,r=6.6,straight=length-10,perimeter=straight*2+TAU3*r;
  for(let side=0;side<2;side++)for(let i=0;i<pads;i++){
    let d=(i/pads*perimeter+phase)%perimeter;if(d<0)d+=perimeter;
    let x,z,angle;
    if(d<straight){x=-straight/2+d;z=14;angle=0;}
    else if(d<straight+PI*r){const a=(d-straight)/r;x=straight/2+Math.sin(a)*r;z=7.4+Math.cos(a)*r;angle=a;}
    else if(d<straight*2+PI*r){x=straight/2-(d-straight-PI*r);z=.8;angle=PI;}
    else{const a=(d-straight*2-PI*r)/r;x=-straight/2-Math.sin(a)*r;z=7.4-Math.cos(a)*r;angle=PI+a;}
    chainDummy.position.set(x,(side?1:-1)*width/2,z);chainDummy.rotation.set(0,angle,0);chainDummy.scale.setScalar(1);chainDummy.updateMatrix();chain.setMatrixAt(side*pads+i,chainDummy.matrix);
  }
  chain.instanceMatrix.needsUpdate=true;
  if(grousers){for(let i=0;i<chain.count;i++){chain.getMatrixAt(i,chainDummy.matrix);chainDummy.matrix.decompose(chainDummy.position,chainDummy.quaternion,chainDummy.scale);chainDummy.position.z+=.92;chainDummy.updateMatrix();grousers.setMatrixAt(i,chainDummy.matrix);}grousers.instanceMatrix.needsUpdate=true;}
}

function emitVisualBurst(x,y,z,scale=1,smokeOnly=false){
  const count=smokeOnly?9:34;
  for(let i=0;i<count;i++){
    const a=Math.random()*TAU3,speed=(smokeOnly?8:18+Math.random()*72)*scale;
    const life=smokeOnly?1.8+Math.random()*1.5:0.55+Math.random()*2.1;
    visualParticles.push({x:x+(Math.random()-.5)*8,y:y+(Math.random()-.5)*8,z:z+Math.random()*8,vx:Math.cos(a)*speed,vy:Math.sin(a)*speed,vz:(smokeOnly?18:24+Math.random()*75)*scale,life,maxLife:life,size:(smokeOnly?5:2+Math.random()*5)*scale,type:smokeOnly||i>count*.48?'smoke':'fire'});
  }
  if(visualParticles.length>600)visualParticles.splice(0,visualParticles.length-600);
}
function spawnBuildingWreck(item){
  if(item.wrecked)return;item.wrecked=true;
  const e=item.entity,x=e.cx??e.x,y=e.cy??e.y,w=e.w||96,h=e.h||96;
  emitVisualBurst(x,y,12,1.25,false);
  if(!debrisGeometry)debrisGeometry=new THREE.BoxGeometry(1,1,1);
  if(!debrisConcrete)debrisConcrete=mat('wreck-concrete','#77766e',.04,.96);
  if(!debrisMetal)debrisMetal=mat('wreck-metal','#4d514d',.72,.58);
  for(let i=0;i<24;i++){
    const sx=5+Math.random()*13,sy=4+Math.random()*12,sz=4+Math.random()*13;
    const part=new THREE.Mesh(debrisGeometry,i%5===0?debrisMetal:debrisConcrete);
    part.scale.set(sx,sy,sz);part.position.set(x+(Math.random()-.5)*w*.82,-y+(Math.random()-.5)*h*.82,10+Math.random()*55);
    part.rotation.set(Math.random()*TAU3,Math.random()*TAU3,Math.random()*TAU3);part.castShadow=profile==='high';part.receiveShadow=true;scene.add(part);
    const a=Math.random()*TAU3,speed=18+Math.random()*86;
    wrecks.push({mesh:part,vx:Math.cos(a)*speed,vy:Math.sin(a)*speed,vz:28+Math.random()*100,rx:(Math.random()-.5)*8,ry:(Math.random()-.5)*8,rz:(Math.random()-.5)*8,life:5.5+Math.random()*2.5,maxLife:8});
  }
  item.root.visible=false;
}
function updateVisualPhysics(){
  const dt=Math.min(.05,Math.max(0,G.time-visualFxTime));visualFxTime=G.time;
  if(dt>0){
    for(let i=visualParticles.length-1;i>=0;i--){const p=visualParticles[i];p.life-=dt;if(p.life<=0){visualParticles.splice(i,1);continue;}p.x+=p.vx*dt;p.y+=p.vy*dt;p.z=Math.max(1,p.z+p.vz*dt);p.vx*=Math.max(0,1-dt*.7);p.vy*=Math.max(0,1-dt*.7);p.vz-=p.type==='smoke'?7*dt:46*dt;p.size*=p.type==='smoke'?1+dt*.32:Math.max(.45,1-dt*.5);}
    for(let i=wrecks.length-1;i>=0;i--){const w=wrecks[i],m=w.mesh;w.life-=dt;if(w.life<=0){scene.remove(m);wrecks.splice(i,1);continue;}w.vz-=150*dt;m.position.x+=w.vx*dt;m.position.y-=w.vy*dt;m.position.z+=w.vz*dt;m.rotation.x+=w.rx*dt;m.rotation.y+=w.ry*dt;m.rotation.z+=w.rz*dt;if(m.position.z<2){m.position.z=2;w.vz=Math.abs(w.vz)*.2;w.vx*=.72;w.vy*=.72;w.rx*=.65;w.ry*=.65;w.rz*=.65;}if(w.life<1)m.scale.multiplyScalar(Math.max(.94,1-dt*.8));}
  }
  metrics.activeWrecks=wrecks.length;metrics.activeVisualParticles=visualParticles.length;
}
function addRunningGear(root,length,width){
  const assembly=new THREE.Group();assembly.name='running-gear';root.add(assembly);
  const wheels=[],sideYs=[-width/2,width/2];
  for(const sideY of sideYs)for(let i=0;i<7;i++)wheels.push({x:-length/2+4+i*(length-8)/6,y:sideY,z:7.5,side:Math.sign(sideY)||1,phase:i*.12});
  const wheelGeo=new THREE.CylinderGeometry(4.65,4.65,5.8,20),hubGeo=new THREE.CylinderGeometry(2.45,2.45,.9,16),boltGeo=new THREE.SphereGeometry(.48,6,5),armGeo=new THREE.BoxGeometry(8,1.3,1.4);
  const wheelMesh=new THREE.InstancedMesh(wheelGeo,rubber(),wheels.length),hubMesh=new THREE.InstancedMesh(hubGeo,steel(),wheels.length*2),boltMesh=new THREE.InstancedMesh(boltGeo,mat('wheel-bolts','#a4a69b',.78,.42),wheels.length*6),armMesh=new THREE.InstancedMesh(armGeo,mat('suspension-steel','#505853',.72,.56),wheels.length);
  wheelMesh.castShadow=wheelMesh.receiveShadow=true;hubMesh.castShadow=true;boltMesh.castShadow=true;armMesh.castShadow=true;
  wheelMesh.name='road-wheels';hubMesh.name='wheel-hubs';boltMesh.name='wheel-bolts';armMesh.name='suspension-arms';assembly.add(wheelMesh,hubMesh,boltMesh,armMesh);
  const idlerGeo=new THREE.CylinderGeometry(6.1,6.1,7,24),idlerHubGeo=new THREE.CylinderGeometry(3.1,3.1,1,16),toothGeo=new THREE.BoxGeometry(2.6,7.5,1.3);
  const idlerMesh=new THREE.InstancedMesh(idlerGeo,steel(),4),idlerHub=new THREE.InstancedMesh(idlerHubGeo,mat('drive-hub','#68716a',.82,.4),4),toothMesh=new THREE.InstancedMesh(toothGeo,mat('sprocket-teeth','#555e59',.8,.48),48);
  idlerMesh.castShadow=idlerMesh.receiveShadow=true;root.add(idlerMesh,idlerHub,toothMesh);
  const dummy=new THREE.Object3D(),meta=[];
  for(let i=0;i<wheels.length;i++){const w=wheels[i];meta.push(w);dummy.position.set(w.x,w.y,w.z);dummy.rotation.set(0,0,0);dummy.scale.setScalar(1);dummy.updateMatrix();wheelMesh.setMatrixAt(i,dummy.matrix);}
  let hi=0,ti=0;
  for(const y of sideYs)for(const x of [-length/2+1,length/2-1]){dummy.position.set(x,y,7.5);dummy.rotation.set(0,0,0);dummy.updateMatrix();idlerMesh.setMatrixAt(hi,dummy.matrix);dummy.position.y=y+Math.sign(y)*3.6;dummy.updateMatrix();idlerHub.setMatrixAt(hi,dummy.matrix);hi++;}
  for(const y of sideYs)for(const x of [-length/2+1,length/2-1])for(let k=0;k<12;k++){const a=k*Math.PI/6;dummy.position.set(x+Math.sin(a)*5.8,y,7.5+Math.cos(a)*5.8);dummy.rotation.set(0,a,0);dummy.updateMatrix();toothMesh.setMatrixAt(ti++,dummy.matrix);}
  wheelMesh.instanceMatrix.needsUpdate=hubMesh.instanceMatrix.needsUpdate=boltMesh.instanceMatrix.needsUpdate=armMesh.instanceMatrix.needsUpdate=true;idlerMesh.instanceMatrix.needsUpdate=idlerHub.instanceMatrix.needsUpdate=toothMesh.instanceMatrix.needsUpdate=true;
  assembly.userData.wheels=wheels;
  return {wheels,wheelMesh,hubMesh,boltMesh,armMesh,dummy};
}
function getRunningGear(root){const a=root.getObjectByName('running-gear');if(!a)return null;return {wheels:a.userData.wheels,wheelMesh:a.getObjectByName('road-wheels'),hubMesh:a.getObjectByName('wheel-hubs'),boltMesh:a.getObjectByName('wheel-bolts'),armMesh:a.getObjectByName('suspension-arms'),dummy:new THREE.Object3D()};}
function updateRunningGear(gear,e){
  if(!gear)return;const d=gear.dummy,spin=e.moving?(e.walk||0)*2.3:0;let bi=0,hi=0;
  for(let i=0;i<gear.wheels.length;i++){const w=gear.wheels[i],a=spin+w.phase;d.position.set(w.x,w.y,w.z);d.rotation.set(0,a,0);d.scale.setScalar(1);d.updateMatrix();gear.wheelMesh.setMatrixAt(i,d.matrix);
    for(const face of [-1,1]){d.position.set(w.x,w.y+face*3.05,w.z);d.rotation.set(0,a,0);d.updateMatrix();gear.hubMesh.setMatrixAt(hi++,d.matrix);}
    for(let k=0;k<6;k++){const a2=a+k*Math.PI/3,ox=Math.cos(a2)*3.25,oz=Math.sin(a2)*3.25;d.position.set(w.x+ox,w.y+w.side*3.18,w.z+oz);d.rotation.set(0,a,0);d.scale.setScalar(1);d.updateMatrix();gear.boltMesh.setMatrixAt(bi++,d.matrix);}
    d.position.set(w.x,w.y,w.z+4.5);d.rotation.set(0,Math.sin(a)*.035,0);d.scale.setScalar(1);d.updateMatrix();gear.armMesh.setMatrixAt(i,d.matrix);
  }
  gear.wheelMesh.instanceMatrix.needsUpdate=gear.hubMesh.instanceMatrix.needsUpdate=gear.boltMesh.instanceMatrix.needsUpdate=gear.armMesh.instanceMatrix.needsUpdate=true;
}

function tank(type, side) {
  const root = new THREE.Group(), body = group(root, 'body'), a = armor(side);
  const light = type === 'light_tank', spec = TANK_VISUALS[type] || TANK_VISUALS.tank;
  const { length, width } = spec;
  if(imported.mbtHull){const hullModel=imported.mbtHull.clone(true);hullModel.scale.set(length,width/.58,29/.42);hullModel.name='imported-mbt-hull';body.add(hullModel);}
  else {const hull=armorPrism(body,length,width-9,11,0,0,14,a);hull.rotation.y=-.025;const glacis=bevel(body,19,width-8,4,length/2-6,0,19,a);glacis.rotation.y=.38;bevel(body,16,width-10,4,-length/2+5,0,20,a);}
  const tracks = group(root, 'tracks');
  const chain = new THREE.InstancedMesh(geo('track-pad', () => new THREE.BoxGeometry(2.2,8,1.3)),steel(),104);
  chain.name='track-chain';chain.userData={length,width,pads:52};chain.castShadow=chain.receiveShadow=true;tracks.add(chain);
  const grousers=new THREE.InstancedMesh(geo('track-grouser',()=>new THREE.BoxGeometry(1.1,5.8,.65)),steel(),104);grousers.name='track-grousers';tracks.add(grousers);updateChain(chain,0,grousers);
  for (const y of [-width / 2, width / 2]) {
    box(body, length + 3, 7, 13, 0, y, 7.5, rubber());
    for (let i = 0; i < 7; i++) {
      const x = -length / 2 + 4 + i * (length - 8) / 6;
    }
    for (let i = 0; i < 5; i++) box(body, 9, 2.5, 8, -23 + i * 11, y * 1.12, 16.5, a);
    box(body, length + 5, 9, 2, 0, y, 22, a);
  }
  // Engine deck, grilles, fuel drums, tow points, spare links and lights.
  for (let i = 0; i < 7; i++) box(body, 12, .7, .6, -length / 2 + 9, -7 + i * 2.2, 22.8, black());
  for (const y of [-10, 10]) {
    cyl(body, 3, 11, -length / 2 - 1, y, 17, a, 'y');
    cyl(body, 1.7, 2, length / 2 + 2, y, 13, mat('headlamp', '#f4d7a7', .1, .25));
    box(body, 4, 3, 2, length / 2 + 1, y, 7, steel());
    box(body, 13, 1.8, 2, -length / 2 + 3, y, 24, black());
  }
  cable(body, [[-28,-12,21],[-34,-7,16],[-34,7,16],[-28,12,21]], steel(), .7);
  box(body, 8, width - 3, .6, 10, 0, 21.4, trim(side));
  const turret = group(root, 'turret', -3, 0, 23);
  const turretHull = armorPrism(turret,spec.turretLength,spec.turretWidth,9,0,0,4,a); turretHull.rotation.y = -.10;
  for (const y of [-12, 12]) {
    for (let x = -6; x <= 8; x += 6) { const plate = box(turret, 5, 4, 3, x, y, 6, a); plate.rotation.x = y > 0 ? .2 : -.2; }
    box(turret, 10, 2, 5, -16, y * .75, 3, steel());
    for (let i = 0; i < 3; i++) cyl(turret, 1.2, 4, 4 + i * 3, y, 9, black(), 'x', 6);
  }
  // Twin smoke-grenade banks: separate named pivots keep the launchers independently addressable.
  const smokeBanks = group(turret, 'smoke-launchers', -13, 0, 9);
  for (const sideY of [-1, 1]) {
    const bank = group(smokeBanks, 'smoke-bank-' + sideY, 0, sideY * 15, 0);
    bank.rotation.z = sideY * .18;
    box(bank, 7, 2.4, 8, 0, 0, 0, steel());
    for (let i = 0; i < 4; i++) {
      const z = -2.7 + i * 1.8;
      cyl(bank, 1.55, 6, 1, sideY * 1.2, z, black(), 'x', 10);
      cyl(bank, 1.82, .8, 4.1, sideY * 1.2, z, steel(), 'x', 10);
    }
  }
  cyl(turret, 5, 1.4, -5, 4, 10, steel());
  cyl(turret, 4.2, 1.8, -5, 4, 11, a);
  box(turret, 4, 4, 3, 2, -5, 10, glass());
  cyl(turret, .35, 27, -10, -9, 20, black(), 'z', 5);
  const gun = group(turret, 'gun', 8, 0, 5);
  const barrel = group(gun, 'recoil');
  const n = UNIT_DEFS[type].barrel || 30;
  if (type === 'rocket_tank') {
    for (const y of [-7, 7]) {
      const pod = box(turret, 24, 10, 10, 5, y, 12, a); pod.rotation.y = -.12;
      for (let k = 0; k < 4; k++) cyl(turret, 1.2, 3, 18, y - 3 + k * 2, 12, black(), 'x', 6);
    }
  } else if (type === 'aa_tank') {
    for (const y of [-5, 5]) cyl(barrel, 1, n, n / 2, y, 1, steel(), 'x');
    const radar = box(turret, 2, 13, 8, -11, 0, 17, mat('radar', '#566e62', .6, .6)); radar.rotation.y = -.2;
  } else if (type === 'shock_tank') {
    for (const y of [-5, 5]) {
      cyl(barrel, 2, 22, 11, y, 0, steel(), 'x');
      for (let x = 3; x < 22; x += 4) cyl(barrel, 3, 1, x, y, 0, mat('electrode', '#7bced2', .6, .2, { emissive: '#206f84', emissiveIntensity: .4 }), 'x');
    }
  } else {
    cyl(barrel, 2.6, 7, 2, 0, 0, a, 'x');
    cyl(barrel, light ? .95 : 1.35, n, n / 2 + 4, 0, 0, steel(), 'x');
    cyl(barrel, 1.8, 7, n * .58, 0, 0, a, 'x');
    box(barrel, 4, 3.8, 3.8, n + 3, 0, 0, black());
    for (let i = 0; i < 3; i++) box(barrel, .6, 4, .5, n + 2 + i, 0, 2, steel());
    if (type === 'rail_tank') for (const y of [-3, 3]) box(barrel, n, 1.3, 2, n / 2, y, 0, trim(side));
  }
  // Serial panels, fasteners, rear baskets and stowage break up broad flat surfaces.
  for (const sideY of [-1,1]) {
    for (let i=0;i<6;i++) cyl(body,.45,.7,-length*.35+i*length*.13,sideY*(width/2-3),23,steel(),'z',6);
    bevel(body,10,5,5,-length*.32,sideY*(width/2-4),26,mat('stowage','#706e54',0,.96));
    for (let i=0;i<4;i++) box(turret,1,1,6,-spec.turretLength*.6,sideY*(5+i*2),5,steel());
  }
  if (type === 'flame_tank') {
    for (const y of [-9,9]) { cyl(body,5,18,-length/2+2,y,27,armor(side),'x'); cyl(body,5.3,1,-length/2+9,y,27,steel(),'x'); }
    cyl(barrel,1,15,12,4,0,steel(),'x');
  }
  const turretFailure = group(turret, 'turret-failure-indicator', -spec.turretLength*.18, -spec.turretWidth*.5-1.8, 11);
  sphere(turretFailure, 1.9, 0, 0, 0, mat('turret-failure-red', '#ff5549', .12, .22, { emissive:'#ff2018', emissiveIntensity:2.2 }), .85, .85, .85);
  cyl(turretFailure, 2.6, 1.1, 0, 0, -1.3, black(), 'z', 10);
  turretFailure.visible = false;
  const cupola = group(turret, 'cupola', -4, 6, 12);
  const commanderGun = group(cupola, 'commander-gun', -1, 0, 5);
  const mgShield = box(commanderGun, 8, 1.4, 6, 1, 0, 1, steel()); mgShield.rotation.y = -.12;
  const mgBarrel = group(commanderGun, 'commander-gun-barrel', 4, 0, 2);
  cyl(mgBarrel, 1.05, 15, 7.5, 0, 0, steel(), 'x', 10);
  cyl(mgBarrel, 1.5, 2.2, 13.5, 0, 0, black(), 'x', 10);
  box(commanderGun, 4, 3, 5, -2, 0, -1, mat('mg-ammo-box', '#4b5547', .28, .86));
  for (const sideY of [-1, 1]) cyl(commanderGun, .7, 3.5, 1, sideY * 2.6, 3.2, steel(), 'x', 8);
  box(cupola, 8, 1.1, 1.5, 4, 0, 3, black()); box(cupola, 2, 3, 4, 0, 0, 1, steel());
  // Additional field-service details: hatch handles, periscopes, exhaust guards and ID plates.
  const hatch = mat('hatch-steel', '#68716b', .68, .52);
  for (const hx of [-13, 11]) {
    cyl(body, 6.5, 1.3, hx, 0, 22.8, hatch, 'z', 12);
    for (const hy of [-2.8,2.8]) box(body, 3.5, .8, 1.2, hx, hy, 24, steel());
    for (const hy of [-4,4]) box(body, 1.1, 1.1, 2.5, hx+3, hy, 25, black());
  }
  for (const py of [-5,5]) {
    const optic = box(turret, 3.2, 2.4, 3.8, -spec.turretLength*.28, py, 10, hatch);
    optic.rotation.y = py*.012;
    box(turret, 2, 1.2, 1.4, -spec.turretLength*.28-1, py, 12, glass());
  }
  // Rear engine exhausts and protective louvres.
  for (const ey of [-width*.29,width*.29]) {
    cyl(body, 3.1, 8, -length/2+5, ey, 25, steel(), 'x', 10);
    cyl(body, 2.1, 1.5, -length/2+1, ey, 25, black(), 'x', 10);
    for(let k=0;k<4;k++) box(body, 10, 1, 1, -length/2+10, ey-3+k*2, 27, steel());
  }
  // Tow shackles and spare track links at the rear corners.
  for(const ty of [-width*.4,width*.4]) {
    const shackle = group(body,'tow-shackle',-length/2-4,ty,11);
    cable(shackle, [[0,-3,0],[-3,-3,-3],[-3,3,-3],[0,3,0]], steel(), 1.1);
    for(let k=0;k<3;k++) box(body,5,2,3,-length/2+8+k*4,ty,27,steel());
  }
  const idPlate = box(body,12,.7,5,length*.18,-width/2-4,20,trim(side));
  idPlate.userData.detail='unit-identification-panel';
  batch(root);
  addRunningGear(root,length,width);
  // Layered, non-destructive damage decals: separate zones can be revealed as HP falls.
  const damageMat = (name, color, opacity) => new THREE.MeshStandardMaterial({name,color,roughness:.98,metalness:.02,transparent:true,opacity,depthWrite:false,polygonOffset:true,polygonOffsetFactor:-2});
  const soot = damageMat('battle-damage-soot','#171b19',.82);
  const scorchedMetal = damageMat('battle-damage-metal','#343a36',.9);
  const damageHull = group(root,'damage-hull');
  for (const [x,y,z,sx,sy,sz] of [[length*.22,-width*.5-0.8,22,7,1.1,3.2],[-length*.28,width*.5+0.8,19,5,1.1,2.5],[length*.02,width*.5+0.9,26,4,1.1,2.1],[-length*.39,-width*.5-0.8,15,5,1.1,2.4]]) {
    const mark = new THREE.Mesh(new THREE.SphereGeometry(1,10,7),soot);
    mark.position.set(x,y,z);mark.scale.set(sx,sy,sz);damageHull.add(mark);
  }
  damageHull.visible=false;
  const damageTurret = group(turret,'damage-turret');
  for (const [x,y,z,sx,sy,sz] of [[-spec.turretLength*.2,-spec.turretWidth*.5-0.9,5,4,1.1,2.2],[spec.turretLength*.24,spec.turretWidth*.5+0.8,7,5,1.1,2.6]]) {
    const mark = new THREE.Mesh(new THREE.SphereGeometry(1,10,7),scorchedMetal);
    mark.position.set(x,y,z);mark.scale.set(sx,sy,sz);damageTurret.add(mark);
  }
  damageTurret.visible=false;
  const damageTracks = group(root,'damage-tracks');
  for (const sideY of [-1,1]) {
    const mark = new THREE.Mesh(new THREE.TorusGeometry(5.2,1.15,5,12),scorchedMetal);
    mark.rotation.x=Math.PI/2;mark.position.set(-length*.18,sideY*(width*.5+1.5),7.5);damageTracks.add(mark);
    const gouge = new THREE.Mesh(new THREE.BoxGeometry(13,2.2,2.4),soot);
    gouge.position.set(length*.18,sideY*(width*.5+1.2),7.5);damageTracks.add(gouge);
  }
  damageTracks.visible=false;
  // Muzzle flash is an animated pivot rather than a merged rigid part.
  const flashPivot = group(gun, 'flash');
  const f = mesh(flashPivot, geo('muzzle3', () => new THREE.SphereGeometry(1, 7, 5)), mat('muzzle3', '#fff3ba', 0, 1, { emissive: '#ffab35', emissiveIntensity: 3 }), n + 5, 0, 0);
  f.scale.set(9, 3, 3); flashPivot.visible = false;
  return root;
}

function infantry(type, side) {
  const root = new THREE.Group(), uniform = armor(side);
  const body = group(root, 'body', 0, 0, 12);
  bevel(body,6.5,7.5,9,0,0,6,uniform,.9);
  box(body, 3.5, 8.5, 6, 3, 0, 6, mat('vest', '#3c4539', .1, .93));
  box(body, 4, 6, 7, -4.7, 0, 7, black());
  for (const y of [-2.5, 2.5]) box(body, 1.8, 2, 3, 5, y, 5, uniform);
  sphere(body, 3.2, 0, 0, 14, mat('skin', '#b89a7a', 0, .84), .85, .95, 1.2);
  sphere(body, 3.6, -.3, 0, 15.6, uniform, 1.1, 1.1, .7);
  // Field helmet details, goggles, plate carrier, magazine pouches and backpack.
  const kit = mat('field-kit', '#394238', .04, .94);
  const lens = mat('goggle-lens', '#182d32', .48, .18);
  box(body,5.5,7.8,2,-.3,0,18.2,uniform);
  box(body,3.6,1.1,1.2,1.2,-2.1,15.8,lens);
  box(body,3.6,1.1,1.2,1.2,2.1,15.8,lens);
  box(body,7,5,8,-5.8,0,5,kit);
  for(const py of [-3.5,0,3.5]) box(body,2.2,2.4,3,1.2,py,7,mat('pouch','#555746',0,.98));
  box(body,4,8,10,-7.5,0,10,kit);
  box(body,1,8,2,-5,0,11,steel());
  box(body, 1, 5, 1.4, 2.9, 0, 14, black());
  const gun = group(body, 'gun', 3, -2, 4);
  box(gun, type === 'sniper' ? 17 : 11, 1.1, 1.5, 5, 0, 0, black());
  cyl(gun, .4, type === 'sniper' ? 10 : 5, 12, 0, 0, steel(), 'x', 6);
  box(gun, 2, 1.4, 3, 3, 0, -2, black());
  if (type === 'rpg') { cyl(gun,1.5,15,5,0,2,uniform,'x',8);const warhead=mesh(gun,geo('rpg-cone',()=>new THREE.ConeGeometry(2.2,5,10)),uniform,15,0,2);warhead.rotation.z=-PI/2; }
  if (type === 'sniper') { cyl(gun,.8,5,5,0,2,steel(),'x');cyl(gun,.6,.4,8,0,2,glass(),'x'); }
  if (type === 'mg') bevel(gun,3,3,4,2,2,-2,mat('ammo-box','#62694d',.25,.8),.3);
  for (const y of [-2,2]) bevel(body,1,2,3,5,y,7,uniform,.2);
  if (type === 'hacker') { box(body, 1, 8, 5, 8, 0, 1, black()); box(body, .3, 6.5, 4, 8.7, 0, 1, trim(side)); }
  for (const sideY of [-1, 1]) {
    const arm = group(body, 'arm' + sideY, 0, sideY * 4.3, 8);
    cyl(arm, 1.4, 6, 2.8, 0, -1, uniform, 'x', 7);
    sphere(arm, 1.3, 6, 0, -1, mat('gloves', '#303b35', 0, .9));
    const leg = group(root, 'leg' + sideY, 0, sideY * 2.2, 12);
    cyl(leg,1.7,6,0,0,-3,uniform,'z',9);
    const shin = group(leg,'knee'+sideY,0,0,-6);
    cyl(shin,1.5,5,0,0,-2.5,uniform,'z',9);
    bevel(shin,5,3,2,1,0,-5,black(),.4);
  }
  batch(root); return root;
}
function aircraft(type, side) {
  const root = new THREE.Group(), a = armor(side), body = group(root, 'body');
  if (type === 'heli') {
    sphere(body, 17, 0, 0, 0, a, 1.5, .65, .65);
    sphere(body, 12, 14, 0, 2, glass(), .9, .78, .7);
    box(body, 45, 4, 4, -32, 0, 2, a);
    const tail = box(body, 10, 1.5, 13, -52, 0, 7, a); tail.rotation.y = -.3;
    for (const y of [-12, 12]) {
      box(body, 35, 1.8, 2, 0, y, -15, black());
      for (const x of [-10, 9]) cyl(body, .9, 10, x, y * .7, -10, steel());
      box(body, 18, 10, 2, -4, y, 0, a);
      cyl(body, 3.5, 15, 1, y * 1.3, -5, steel(), 'x');
      for (let i = 0; i < 3; i++) cyl(body, 1, 4, 10, y * 1.3 - 2 + i * 2, -5, black(), 'x', 6);
    }
    cyl(body, 2, 12, -3, 0, 14, steel());
    const rotor = group(root, 'rotor', -3, 0, 22);
    for (let i = 0; i < 4; i++) { const blade = box(rotor, 48, 3, .7, 23, 0, 0, black()); blade.position.set(Math.cos(i * PI / 2) * 23, Math.sin(i * PI / 2) * 23, 0); blade.rotation.z = i * PI / 2; }
    const tailRotor = group(root, 'tailRotor', -53, -3, 7);
    box(tailRotor, 16, 1, 1, 0, 0, 0, black()); box(tailRotor, 1, 1, 16, 0, 0, 0, black());
  } else {
    sphere(body, 20, 0, 0, 0, a, 2.2, .44, .28);
    sphere(body, 9, 20, 0, 4, glass(), 1.6, .5, .6);
    // Swept delta wings, extruded into genuine solid meshes.
    for (const s of [-1, 1]) {
      const shape = new THREE.Shape(); shape.moveTo(15, s * 5); shape.lineTo(-22, s * 46); shape.lineTo(-30, s * 42); shape.lineTo(-20, s * 4); shape.closePath();
      mesh(body, new THREE.ExtrudeGeometry(shape, { depth: 1.7, bevelEnabled: false }), a);
      box(body, 16, 17, 1.2, -30, s * 12, 2, a);
      cyl(body, 4.4, 25, -18, s * 7, -2, steel(), 'x');
      cyl(body, 2.8, 3, -32, s * 7, -2, black(), 'x');
      for (const y of [s * 18, s * 29]) cyl(body, 1.3, 16, -9, y, -3, mat('missile', '#b9bbb1', .6, .48), 'x');
      box(body, 8, 2, .5, -12, s * 35, 2, trim(side));
    }
    const fin = box(body, 16, 1.5, 16, -28, 0, 9, a); fin.rotation.y = -.3;
  }
  batch(root); return root;
}
function vehicle(type, side) {
  if (UNIT_DEFS[type].tankClass || type === 'artillery') return tank(type === 'artillery' ? 'siege_tank' : type, side);
  if (UNIT_DEFS[type].cat === 'inf') return infantry(type, side);
  if (UNIT_DEFS[type].flying) return aircraft(type, side);
  const root = new THREE.Group(), a = armor(side), body = group(root, 'body');
  const big = type === 'harvester';
  box(body, big ? 48 : 32, big ? 27 : 21, 11, 0, 0, 12, a);
  box(body, 17, big ? 26 : 19, 10, 11, 0, 22, a);
  box(body, 1, big ? 22 : 16, 6, 20, 0, 23, glass());
  for (const y of [-1, 1]) for (const x of [-15, 13]) cyl(body, big ? 7 : 6, 5, x, y * (big ? 16 : 13), 7, rubber(), 'y');
  if (big) { box(body, 23, 25, 15, -12, 0, 22, mat('cargo', '#726c52', .3, .8)); for (let i=0;i<4;i++) box(body, 2, 27, 2, -23 + i * 7, 0, 31, steel()); }
  else { const turret = group(root, 'turret', 0, 0, 25); cyl(turret, 1, 18, 9, 0, 1, black(), 'x'); box(turret, 8, 8, 4, 0, 0, 0, a); }
  box(body, 8, 28, .5, 2, 0, 18, trim(side)); batch(root); return root;
}

function building(type, side) {
  const root = new THREE.Group(), a = armor(side), size = BUILD_DEFS[type].size * TILE;
  const wall = mat('concrete', '#8b8c81', .05, .97), roof = mat('roof', '#646f6a', .45, .7);
  box(root, size - 6, size - 6, 7, 0, 0, 3.5, mat('foundation', '#727268', 0, .96));
  if (BUILD_DEFS[type].weapon) {
    cyl(root, size * .29, 15, 0, 0, 14, wall, 'z', 12);
    cyl(root, size * .19, 9, 0, 0, 26, a, 'z', 12);
    const turret = group(root, 'turret', 0, 0, 32);
    box(turret, 43, 30, 13, 0, 0, 4, a);
    if (type === 'shock_tower') {
      for (const y of [-10, 10]) {
        cyl(turret, 3, 35, 8, y, 22, steel());
        for (let z = 10; z < 42; z += 6) cyl(turret, 7, 2, 8, y, z, mat('tesla-ceramic', '#9ac8c3', .3, .24));
        sphere(turret, 6, 8, y, 43, steel());
      }
    } else if (type === 'rocket_tower') {
      for (const y of [-11, 11]) { box(turret, 36, 17, 18, 7, y, 11, a); for (let i=0;i<3;i++) cyl(turret, 2.2, 2, 26, y - 5 + i * 5, 11, black(), 'x'); }
    } else {
      for (const y of type === 'gun_tower' ? [-5, 5] : [0]) cyl(turret, type === 'gun_tower' ? 1.5 : 3, 43, 34, y, 6, steel(), 'x');
      box(turret, 2, 30, 20, 15, 0, 7, a);
    }
    for (const y of [-size*.34,size*.34]) for(let x=-40;x<=40;x+=20) box(root,18,9,8,x,y,10,sand());
  } else {
    const height = type === 'command' ? 67 : type === 'factory' ? 53 : 38;
    bevel(root,size*.78,size*.73,height,0,0,height/2+8,wall,1.6);
    box(root, size * .83, size * .78, 6, 0, 0, height + 9, roof);
    for (const x of [-1, 1]) {
      box(root, 3, size * .76, height, x * size * .37, 0, height / 2 + 7, steel());
      for (let y=-size*.26;y<size*.3;y+=22) box(root,3,13,7,x*size*.395,y,height*.6,glass());
    }
    box(root,size*.81,3,4,0,-size*.38,height-2,trim(side));
    const front = size*.37 + 1;
    // Recessed windows, lintels, sills and balconies add believable street-scale architecture.
    const windowGlass = mat('window-glass', '#263b43', .42, .24, { emissive:'#101b20', emissiveIntensity:.12 });
    const windowFrame = mat('window-frame', '#aaa18d', .12, .78);
    const windowRows = Math.max(2, Math.floor((height-16)/17));
    const windowCols = Math.max(2, Math.floor(size/42));
    for(let row=0;row<windowRows;row++) for(let col=0;col<windowCols;col++) {
      const x=-size*.29+col*(size*.58/Math.max(1,windowCols-1)), z=13+row*17;
      box(root,13,2.2,10,x,-front-1,z,black());
      box(root,10,.8,7,x,-front-2.2,z,windowGlass);
      box(root,11,1.4,1.4,x,-front-2.8,z-5.3,windowFrame);
      box(root,11,1.4,1.4,x,-front-2.8,z+5.3,windowFrame);
      box(root,1,1.1,9,x,-front-2.9,z,windowFrame);
      if((row+col)%4===0) {
        box(root,18,8,2,x,-front-7,z-6,wall);
        box(root,18,1.1,5,x,-front-10,z-2,steel());
        for(let k=-1;k<=1;k++) box(root,1,1,5,x+k*7,-front-10,z-2,steel());
      }
    }
    // Side elevations with inset glazing, compressor boxes and rainwater pipes.
    for(const sx of [-1,1]) {
      for(let row=0;row<windowRows;row++) for(let col=0;col<3;col++) {
        const y=-size*.25+col*size*.25, z=13+row*17;
        box(root,2,12,10,sx*(size*.39+1),y,z,black());
        box(root,1.1,9,7,sx*(size*.405+1),y,z,windowGlass);
        box(root,1.5,13,1.2,sx*(size*.415+1),y,z-5.2,windowFrame);
        box(root,1.5,13,1.2,sx*(size*.415+1),y,z+5.2,windowFrame);
      }
      for(let i=0;i<2;i++) {
        const y=-size*.22+i*size*.44;
        box(root,8,10,7,sx*(size*.405+4),y,20+i*17,steel());
        box(root,5,1,4,sx*(size*.415+4),y,20+i*17,black());
        cyl(root,.8,height,sx*(size*.405+7),size*.31,height/2+7,steel(),'z',6);
      }
    }
    // Entrance canopy, recessed doorway, steps, parapet and rooftop utility equipment.
    box(root,size*.38,12,3,0,-front-7,10,roof);
    box(root,size*.27,3,17,0,-front-2,13,black());
    for(let step=0;step<3;step++) box(root,size*.32-step*5,7,2,0,-front-10-step*5,step*2+1,wall);
    box(root,size*.84,3,7,0,-size*.39,height+10,wall);
    box(root,3,size*.78,7,-size*.405,0,height+10,wall);
    box(root,3,size*.78,7,size*.405,0,height+10,wall);
    for(let i=0;i<2;i++) {
      const tx=-size*.2+i*size*.4;
      cyl(root,8,13,tx,size*.12,height+18,steel(),'z',12);
      cyl(root,8.5,2,tx,size*.12,height+25,roof,'z',12);
      for(let k=0;k<3;k++) box(root,2,2,8,tx-5+k*5,size*.12,height+30,steel());
    }
    box(root,16,12,8,size*.22,size*.18,height+13,steel());
    for(let k=0;k<4;k++) box(root,17,1,1,size*.22,size*.18-5+k*3,height+17,black());
    if(type==='factory') {
      for(let i=-1;i<=1;i++) {
        const ridge=box(root,size*.8,5,4,0,i*size*.2,height+13,roof); ridge.rotation.y=.12;
        for(let x=-size*.32;x<size*.33;x+=18) box(root,2,3,8,x,i*size*.2,height+18,steel());
      }
    } else if(type==='barracks') {
      for(let i=-1;i<=1;i++) {
        box(root,20,18,4,i*size*.22,-front-10,18,trim(side));
        box(root,22,2,2,i*size*.22,-front-10,20,steel());
      }
    }
    for(let i=0;i<3;i++) { box(root, 21, 25, 9, -size*.27+i*28, 12, height+16, steel()); for(let k=0;k<4;k++)box(root,17,1,1,-size*.27+i*28,5+k*4,height+21,black()); }
    if (type === 'power') {
      for(const x of [-35,35]) { cyl(root,20,58,x,15,55,steel(),'z',16); cyl(root,22,6,x,15,86,black(),'z',16); for(let z=30;z<80;z+=12)cyl(root,21,2,x,15,z,roof,'z',16); }
    }
    if (type === 'command' || type === 'armory') {
      cyl(root,2,54,25,12,height+35,steel(),'z',8);
      const radar=group(root,'radar',25,12,height+58);
      const dish=mesh(radar,geo('dish',()=>new THREE.SphereGeometry(17,16,8,0,TAU3,0,PI*.45)),mat('dish', '#c1c2ae',.55,.58)); dish.rotation.x=PI/2; dish.scale.set(1,.35,1);
      cyl(radar,.8,27,0,0,8,black(),'z',8);
    }
    if(type==='nuke') {cyl(root,48,10,0,-5,height+17,steel(),'z',24);box(root,3,95,1,0,-5,height+23,black());}
    if(type==='repair') for(const s of [-1,1])box(root,5,60,9,s*size*.34,-size*.43,12,trim(side));
    // Catwalk, safety rail, roof access hatch, drain pipes, identification stripe.
    for (const x of [-size*.32, size*.32]) cyl(root,1.4,height, x, size*.39,height/2+7,steel(),'z',6);
    box(root,18,22,3,size*.24,-size*.2,height+14,black());
    for(let x=-size*.34;x<size*.35;x+=18)cyl(root,.6,9,x,-size*.36,height+16,steel(),'z',5);
    box(root,size*.72,1,1,0,-size*.36,height+21,steel());
  }
  batch(root);return root;
}

function createRecord(e) {
  const key = e.kind + ':' + e.type + ':' + e.side;
  if (!prototypes.has(key)) prototypes.set(key, e.kind === 'building' ? building(e.type, e.side) : vehicle(e.type, e.side));
  const root = prototypes.get(key).clone(true); root.userData.entityId = e.id;
  root.traverse(o => { if(o.isMesh) o.frustumCulled = true; });
  const ring = new THREE.Mesh(selectionGeo, mat('selection', '#8de8d6', .1, .8, { emissive:'#3e9e92', emissiveIntensity: .5, transparent:true, opacity:.8, depthWrite:false }));
  const radius = e.kind === 'building' ? e.w*.57 : Math.max(13, e.r+6);
  ring.scale.setScalar(radius); ring.position.z = .7; root.add(ring);
  scene.add(root);
  const record = { entity: e, root, ring, chain:root.getObjectByName('track-chain'), grousers:root.getObjectByName('track-grousers'), runningGear:getRunningGear(root), gun:root.getObjectByName('gun'), turret:root.getObjectByName('turret'), recoil:root.getObjectByName('recoil'), flash:root.getObjectByName('flash'), rotor:root.getObjectByName('rotor'), tailRotor:root.getObjectByName('tailRotor'), radar:root.getObjectByName('radar'), commanderGun:root.getObjectByName('commander-gun'), turretFailure:root.getObjectByName('turret-failure-indicator'), damageHull:root.getObjectByName('damage-hull'), damageTurret:root.getObjectByName('damage-turret'), damageTracks:root.getObjectByName('damage-tracks'), legA:root.getObjectByName('leg-1'),legB:root.getObjectByName('leg1'),kneeA:root.getObjectByName('knee-1'),kneeB:root.getObjectByName('knee1'),armA:root.getObjectByName('arm-1'),armB:root.getObjectByName('arm1'),body:root.getObjectByName('body') };
  records.set(e.id,record);return record;
}
function init() {
  try {
    const canvas = document.createElement('canvas'); canvas.id = 'world3d'; canvas.setAttribute('aria-hidden','true');
    renderer = new THREE.WebGLRenderer({canvas,antialias:true,alpha:false,powerPreference:'high-performance'});
    renderer.setClearColor('#a49f8c');renderer.outputColorSpace=THREE.SRGBColorSpace;
    renderer.toneMapping=THREE.ACESFilmicToneMapping;renderer.toneMappingExposure=1.18;
    renderer.shadowMap.enabled=profile==='high';renderer.shadowMap.type=THREE.PCFShadowMap;
    G.canvas.parentNode.insertBefore(canvas,G.canvas);
    canvas.addEventListener('webglcontextlost',e=>{e.preventDefault();failed=true;api.contextLost=true;api.active=false;canvas.style.display='none';updateStatus();if(!lossMessage){notify('3D-контекст потерян. Включён совместимый 2D-режим.','warn');lossMessage=true;}});
    canvas.addEventListener('webglcontextrestored',()=>{api.contextLost=false;failed=false;lossMessage=false;environmentDirty=true;updateStatus();});
    scene=new THREE.Scene();scene.background=new THREE.Color('#a3a391');scene.fog=new THREE.Fog('#b8b19a',2800,6200);
    camera=new THREE.OrthographicCamera(-500,500,400,-400,1,7000);camera.up.set(0,0,1);
    hemisphere=new THREE.HemisphereLight('#d2e6fa','#5d5545',2.2);scene.add(hemisphere);
    sunlight=new THREE.DirectionalLight('#ffe4bb',3.3);sunlight.castShadow=true;
    sunlight.shadow.mapSize.set(2048,2048);sunlight.shadow.bias=-.00015;sunlight.shadow.normalBias=.9;
    sunlight.shadow.camera.near=10;sunlight.shadow.camera.far=4000;sunlight.shadow.camera.left=-1100;sunlight.shadow.camera.right=1100;sunlight.shadow.camera.top=1100;sunlight.shadow.camera.bottom=-1100;
    scene.add(sunlight,sunlight.target);
    const rim = new THREE.DirectionalLight('#a8cced',.7);rim.position.set(800,600,900);scene.add(rim);
    selectionGeo=new THREE.RingGeometry(.96,1,48);
    effects=new THREE.Group();scene.add(effects);
    effectGeometry=geo('effect',()=>new THREE.SphereGeometry(1,6,4));
    effectMaterial=new THREE.MeshBasicMaterial({color:'#ae9d80',transparent:true,opacity:.34,depthWrite:false});
    sparkMaterial=new THREE.MeshBasicMaterial({color:'#ffd27a',transparent:true,opacity:.9,depthWrite:false});
    dummy=new THREE.Object3D();
    api.available=api.active=true;api.failedReason='';createEnvironment();loadAssets();
    updateStatus();return true;
  } catch(error) {
    failed=true;api.active=false;api.failedReason=String(error.message||error);
    if(renderer)renderer.domElement.style.display='none';
    updateStatus();notify('WebGL недоступен — игра работает в 2D.','warn');return false;
  }
}
function syncCamera() {
  if(!camera)return;
  const {w,h}=G.view,zoom=G.cam.zoom;
  const cx=G.cam.x+w/(2*zoom),cy=G.cam.y+h/(2*zoom),alpha=api.angle*PI/180;
  camera.left=-w/(2*zoom);camera.right=w/(2*zoom);camera.top=h/(2*zoom);camera.bottom=-h/(2*zoom);
  camera.position.set(cx,-cy-Math.cos(alpha)*1800,Math.sin(alpha)*1800);
  camera.lookAt(cx,-cy,0);camera.updateProjectionMatrix();camera.updateMatrixWorld(true);
  sunlight.position.set(cx-700,-cy-500,LIGHTING[lightingKey].elevation);sunlight.target.position.set(cx,-cy,0);sunlight.target.updateMatrixWorld();
}
function normalizeAsset(model, material) {
  const g=new THREE.Group();g.add(model); model.rotation.x=PI/2;
  g.updateMatrixWorld(true);const bounds=new THREE.Box3().setFromObject(g),size=bounds.getSize(new THREE.Vector3()),center=bounds.getCenter(new THREE.Vector3());
  const scale=1/Math.max(size.x,size.y,size.z);g.scale.setScalar(scale);
  model.position.x-=center.x;model.position.y-=center.y; // imported asset roots normally centred, ground is corrected below
  g.updateMatrixWorld(true);const b=new THREE.Box3().setFromObject(g);g.position.z-=b.min.z;
  g.traverse(o=>{if(o.isMesh){o.castShadow=o.receiveShadow=true;if(material)o.material=material;}});
  return g;
}
async function loadAssets() {
  const manager=new THREE.LoadingManager();manager.setURLModifier(url=>url.endsWith('Textures/colormap.png')?paletteURL:url);
  const loader=new GLTFLoader(manager);
  try {
    const surfacesReady = loadSurfaceMaps();
    const entries=await Promise.all([['rock',rockBytes],['barrel',barrelBytes],['tent',tentBytes],['mbtHull',mbtHullBytes]].map(async([key,bytes])=>{
      const gltf=await loader.parseAsync(bytes.buffer.slice(bytes.byteOffset,bytes.byteOffset+bytes.byteLength),'');
      return [key,normalizeAsset(gltf.scene,key==='rock'?mat('rock-pbr','#9e937c',.05,.94):null)];
    }));
    for(const [key,model]of entries)imported[key]=model;
    await surfacesReady;
    prototypes.clear();for(const item of records.values())scene.remove(item.root);records.clear();
    api.assetsReady=true;terrainSource=null;updateStatus();
  } catch(error){api.assetError=String(error);updateStatus();console.warn('Optional scenery assets unavailable; original geometry remains.',error);}
}
function disposeScenery() {
  if(scenery)scene.remove(scenery);
  if(terrain)scene.remove(terrain);
  if(terrainTexture)terrainTexture.dispose();
  if(decalTexture)decalTexture.dispose();
  if(decalMesh){scene.remove(decalMesh);decalMesh.material.dispose();decalMesh=null;}
}
function buildWorld() {
  disposeScenery();terrainSource=G.terrain;terrainVersion=G.map;
  terrainTexture=new THREE.CanvasTexture(G.terrain);terrainTexture.colorSpace=THREE.SRGBColorSpace;terrainTexture.anisotropy=Math.min(8,renderer.capabilities.getMaxAnisotropy());
  const bumps=texture(97,'sand');bumps.repeat.set(75,60);
  if(api.groundBump)api.groundBump.dispose();api.groundBump=bumps;
  if(api.groundMaterial)api.groundMaterial.dispose();
  api.groundMaterial=new THREE.MeshStandardMaterial({map:terrainTexture,bumpMap:bumps,bumpScale:1.7,roughness:.98,color:'#d8ceb6'});
  if(!api.groundGeometry)api.groundGeometry=new THREE.PlaneGeometry(WORLD_W,WORLD_H);
  terrain=new THREE.Mesh(api.groundGeometry,api.groundMaterial);terrain.position.set(WORLD_W/2,-WORLD_H/2,-.3);terrain.receiveShadow=true;scene.add(terrain);
  if(!decalCanvas){decalCanvas=document.createElement('canvas');decalCanvas.width=1024;decalCanvas.height=820;decalContext=decalCanvas.getContext('2d');}
  decalTexture=new THREE.CanvasTexture(decalCanvas);decalTexture.colorSpace=THREE.SRGBColorSpace;
  decalMesh=new THREE.Mesh(api.groundGeometry,new THREE.MeshBasicMaterial({map:decalTexture,transparent:true,depthWrite:false}));decalMesh.position.set(WORLD_W/2,-WORLD_H/2,.1);scene.add(decalMesh);decalSource=null;decalTime=-1;
  scenery=new THREE.Group();scene.add(scenery);
  const r=mulberry32(MAPS[G.map].seed);
  for(const spot of G.rocks3d||[]) {
    let rock;
    if(imported.rock){rock=imported.rock.clone(true);rock.scale.multiplyScalar(spot.rad*2.3);}
    else {rock=new THREE.Mesh(geo('rockFallback',()=>new THREE.DodecahedronGeometry(1,0)),mat('rockFallback','#9a8b71',0,.95));rock.scale.set(spot.rad,spot.rad*.8,spot.rad*.8);}
    rock.position.set(spot.x,-spot.y,spot.rad*.15);rock.rotation.z=r()*TAU3;rock.castShadow=rock.receiveShadow=true;scenery.add(rock);
  }
  // Scenery sits within already-blocked neutral ruins, never creates invisible new collision.
  for(const ruin of RUINS) for(const wall of ruin.walls) {
    const h=18+r()*22;
    box(scenery,wall.w,wall.h,h,ruin.x+wall.x+wall.w/2,-(ruin.y+wall.y+wall.h/2),h/2,mat('ruin','#9b9381',0,.98));
  }
  // Local CC0 props by the command centres, outside production exits.
  for(const [bx,by]of [[512,1728],[2432,448]]) {
    for(let i=0;i<4;i++){
      if(imported.barrel){const b=imported.barrel.clone(true);b.scale.multiplyScalar(11);b.position.set(bx-35-i*10,-by-16,0);scenery.add(b);}
    }
  }
  if(imported.tent){const t=imported.tent.clone(true);t.scale.multiplyScalar(44);t.position.set(735,-1680,0);scenery.add(t);}
  if(!fogCanvas){fogMask=document.createElement('canvas');fogMask.width=COLS;fogMask.height=ROWS;fogMaskContext=fogMask.getContext('2d');fogPixels=fogMaskContext.createImageData(COLS,ROWS);fogCanvas=document.createElement('canvas');fogCanvas.width=COLS*4;fogCanvas.height=ROWS*4;fogContext=fogCanvas.getContext('2d');fogTexture=new THREE.CanvasTexture(fogCanvas);fogTexture.magFilter=THREE.LinearFilter;fogTexture.minFilter=THREE.LinearFilter;fogTexture.generateMipmaps=false;const m=new THREE.MeshBasicMaterial({map:fogTexture,transparent:true,depthWrite:false});fogMesh=new THREE.Mesh(api.groundGeometry,m);fogMesh.position.set(WORLD_W/2,-WORLD_H/2,.4);fogMesh.renderOrder=10;scene.add(fogMesh);}
  fogTime=-1;
}
function explored(x,y){return !!G.fogSeen[cellIdx(cellCol(x),cellRow(y))];}
function updateEntities() {
  const alive=new Set();
  for(const e of G.entities){
    if(e.dead||e.kind==='pile')continue;
    alive.add(e.id);let item=records.get(e.id);
    if(item&&(item.entity!==e||item.entity.side!==e.side||item.root.userData.side!==e.side)){scene.remove(item.root);records.delete(e.id);item=null;}
    if(!item){item=createRecord(e);item.root.userData.side=e.side;}
    item.entity=e;const b=e.kind==='building',root=item.root;
    const x=b?e.cx:e.x,y=b?e.cy:e.y;
    tmp.set(x,-y,(e.def.alt||0)+30).project(camera);
    const margin=220*G.cam.zoom;
    root.visible=(e.side==='player'||explored(x,y)) && Math.abs(tmp.x)<1+margin/G.view.w*2 && Math.abs(tmp.y)<1+margin/G.view.h*2;
    if(!root.visible)continue;
    const alt=e.def.flying?(e.def.alt||60):0;
    root.position.set(x,-y,alt+(e.moving?Math.sin(e.walk*2)*.45:0));
    root.rotation.z=b?0:-e.facing;
    if(b&&e.constructing)root.scale.z=Math.max(.06,e.progress);else root.scale.setScalar(1);
    if(item.turret)item.turret.rotation.z=b?-e.turret:-(e.turret-e.facing);
    if(item.recoil)item.recoil.position.x=-(e.recoil||0)*22;
    if(item.chain && e.moving && (profile==='high'||!item.chainTime||G.time-item.chainTime>=.06)){updateChain(item.chain,e.walk*2.3,item.grousers);item.chainTime=G.time;}
    if(item.runningGear)updateRunningGear(item.runningGear,e);
    if(b){const hp=e.hp/Math.max(1,e.maxHp);if(hp<.42&&hp>0&&G.time-(item.lastDamageFx||0)>1.35){emitVisualBurst(e.cx,e.cy,24,.62,true);item.lastDamageFx=G.time;}if(hp<.22&&hp>0&&G.time-(item.lastFireFx||0)>2.1){emitVisualBurst(e.cx,e.cy,18,.38,false);item.lastFireFx=G.time;}}
    const target=byId(e.targetId||e.aimId);
    if(item.gun && target && !target.dead && e.def.tankClass && !e.turretDisabled){const targetZ=target.def.flying?(target.def.alt||0):12;item.gun.rotation.y=-clamp(Math.atan2(targetZ-29,Math.max(10,rangeTo(e,target))),-.1,.55);}
    if(item.flash)item.flash.visible=!!(e.muzzle>0) && !(e.def.weapon||e.def).shock;
    if(item.radar)item.radar.rotation.z=G.time*.6;
    if(item.commanderGun)item.commanderGun.rotation.z=Math.sin(G.time*.42+(e.id||0))*.035;
    // Damage zones are driven by the simulation's real HP, not a cosmetic timer.
    if(e.def.tankClass){
      const hp=clamp(e.hp/Math.max(1,e.maxHp),0,1);
      if(item.damageHull)item.damageHull.visible=hp<.68;
      const zones=e.damageZones||{};
      const trackRatio=zones.tracks==null?hp:clamp(zones.tracks/Math.max(1,e.maxHp*.28),0,1);
      const turretRatio=zones.turret==null?hp:clamp(zones.turret/Math.max(1,e.maxHp*.3),0,1);
      if(item.damageTurret)item.damageTurret.visible=turretRatio<.82;
      if(item.damageTracks)item.damageTracks.visible=trackRatio<.82;
      if(hp<.22&&hp>0&&G.time-(item.lastTankSmoke||0)>.72){emitVisualBurst(e.x,e.y,7,.28,true);item.lastTankSmoke=G.time;}
      if(hp<.12&&hp>0&&G.time-(item.lastTankFire||0)>1.8){emitVisualBurst(e.x,e.y,5,.2,false);item.lastTankFire=G.time;}
      if(e.tracksDisabled&&hp>0&&G.time-(item.lastTrackFx||0)>1.15){emitVisualBurst(e.x,e.y+18,5,.16,true);item.lastTrackFx=G.time;}
      if(item.turretFailure){item.turretFailure.visible=!!e.turretDisabled;const lamp=item.turretFailure.children[0];if(lamp&&lamp.material)lamp.material.emissiveIntensity=1.1+Math.sin(G.time*8)*1.2;}
      if(item.gun&&e.turretDisabled)item.gun.rotation.y=-.22;
    }
    if(item.rotor)item.rotor.rotation.z=G.time*34;
    if(item.tailRotor)item.tailRotor.rotation.y=G.time*43;
    if(item.legA){
      const phase = e.walk*1.8, stride = e.moving?Math.sin(phase):0;
      item.legA.rotation.y=stride*.55;item.legB.rotation.y=-stride*.55;
      if(item.kneeA)item.kneeA.rotation.y=Math.max(0,-stride)*.75;
      if(item.kneeB)item.kneeB.rotation.y=Math.max(0,stride)*.75;
      if(item.body){item.body.position.z=12+(e.moving?Math.abs(Math.sin(phase))*.4:0);item.body.rotation.y=e.moving?-.08:0;}
      if(item.armA)item.armA.rotation.y=stride*.06;
      if(item.armB)item.armB.rotation.y=-stride*.06;
    }
    if(item.body&&e.def.flying){item.body.rotation.x=e.moving?Math.sin(G.time*1.8+e.id)*.04:0;item.body.rotation.y=e.moving?-.06:0;}
    item.ring.visible=!!e.selected;
    // Ring belongs on ground, not above the aircraft.
    item.ring.position.z=-alt+.6;
  }
  for(const[id,item]of records)if(!alive.has(id)){if(item.entity?.dead){if(item.entity.kind==='building')spawnBuildingWreck(item);else if(item.entity.def?.tankClass)emitVisualBurst(item.entity.x,item.entity.y,18,.82,false);else emitVisualBurst(item.entity.x,item.entity.y,10,.42,true);}scene.remove(item.root);records.delete(id);}
  if(scenery)for(const child of scenery.children)child.visible=explored(child.position.x,-child.position.y);
  metrics.models=records.size;
}

let smokeInstances, fireInstances, resourceInstances, ghost, ghostType;
const projectilePools = {}, beamPools = {};
const maxFX=400;
function instance(geometry,material,count){const m=new THREE.InstancedMesh(geometry,material,count);m.instanceMatrix.setUsage(THREE.DynamicDrawUsage);m.frustumCulled=false;scene.add(m);return m;}
function put(inst,index,x,y,z,sx,sy=sx,sz=sx){dummy.position.set(x,-y,z);dummy.rotation.set(0,0,0);dummy.scale.set(sx,sy,sz);dummy.updateMatrix();inst.setMatrixAt(index,dummy.matrix);}
function updateEffects() {
  updateVisualPhysics();
  if(!smokeInstances){smokeInstances=instance(effectGeometry,effectMaterial,maxFX);fireInstances=instance(effectGeometry,sparkMaterial,maxFX);resourceInstances=instance(geo('resource',()=>new THREE.BoxGeometry(1,1,1)),mat('resource','#88774b',.7,.6),100);}
  let smoke=0,fire=0;
  for(const p of G.particles){
    if(!explored(p.x,p.y))continue;
    const spark=p.type==='spark'||p.type==='fire'||p.type==='casing';
    if(spark&&fire<maxFX)put(fireInstances,fire++,p.x,p.y,Math.max(3,(1-p.life/(p.maxLife||1))*12),Math.max(.6,p.size*.45));
    else if(smoke<maxFX)put(smokeInstances,smoke++,p.x,p.y,Math.max(3,(1-p.life/(p.maxLife||1))*22),Math.max(1,p.size*.85));
  }
  for(const p of visualParticles){if(!explored(p.x,p.y))continue;const t=1-p.life/p.maxLife;if(p.type==='fire'&&fire<maxFX)put(fireInstances,fire++,p.x,p.y,p.z,Math.max(.8,p.size*(1-t*.55)),Math.max(.8,p.size*.55),Math.max(.8,p.size*.55));else if(p.type==='smoke'&&smoke<maxFX)put(smokeInstances,smoke++,p.x,p.y,p.z,Math.max(1,p.size*(.7+t)),Math.max(1,p.size*.75),Math.max(1,p.size*.85));}
  for(const item of records.values()){const e=item.entity;if(!item.root.visible||!(e.muzzle>0)||(e.def.weapon||e.def).shock||fire>=maxFX)continue;const b=e.kind==='building',a=e.turret||e.facing||0,x=b?e.cx:e.x,y=b?e.cy:e.y;put(fireInstances,fire++,x+Math.cos(a)*(b?45:35),y+Math.sin(a)*(b?45:35),(e.def.alt||0)+(b?38:22),5,2,2);}
  smokeInstances.count=smoke;fireInstances.count=fire;smokeInstances.instanceMatrix.needsUpdate=fireInstances.instanceMatrix.needsUpdate=true;
  if(!projectilePools.bullet){
    const make=(key,geometry,color)=>{projectilePools[key]=instance(geometry,new THREE.MeshBasicMaterial({color}),192);};
    make('bullet',new THREE.BoxGeometry(1,1,1),'#fff2b5');
    make('shell',new THREE.CapsuleGeometry(.9,4,2,6).rotateZ(-PI/2),'#f1b65a');
    make('rocket',new THREE.CapsuleGeometry(1.3,8,2,6).rotateZ(-PI/2),'#d8e3e7');
    make('bomb',new THREE.CapsuleGeometry(2.2,7,2,6).rotateZ(-PI/2),'#717e68');
    make('flame',effectGeometry,'#ff7b23');make('exhaust',effectGeometry,'#ffe18b');
  }
  const counts={bullet:0,shell:0,rocket:0,bomb:0,flame:0,exhaust:0};
  const oriented=(key,x,y,z,sx,sy,sz,angle,pitch=0)=>{
    const pool=projectilePools[key],i=counts[key];if(i>=192)return;
    dummy.position.set(x,-y,z);dummy.rotation.set(0,-pitch,-angle);dummy.scale.set(sx,sy,sz);dummy.updateMatrix();pool.setMatrixAt(i,dummy.matrix);counts[key]++;
  };
  for(const p of G.projectiles){
    const target=byId(p.targetId),o=p.origin3d||{x:p.px,y:p.py,z:12};
    const progress=clamp(1-dist(p.x,p.y,p.tx,p.ty)/(p.distance3d||1),0,1);
    const tx=target?entCX(target):p.tx,ty=target?entCY(target):p.ty,tz=target?(target.def.alt||0)+14:12;
    const x=lerp(o.x,tx,progress),y=lerp(o.y,ty,progress);
    if(!explored(x,y))continue;
    const angle=Math.atan2(ty-o.y,tx-o.x),distance=Math.max(1,dist(o.x,o.y,tx,ty));
    const arc=p.visual==='artillery'?Math.min(150,distance*.25):0;
    const z=lerp(o.z,tz,progress)+Math.sin(progress*PI)*arc;
    const pitch=Math.atan2(tz-o.z+Math.cos(progress*PI)*arc*PI,distance);
    const key=p.visual==='bomb'?'bomb':p.kind==='rocket'?'rocket':p.kind==='flame'?'flame':p.kind==='bullet'?'bullet':'shell';
    if(key==='bullet')oriented(key,x,y,z,15,.8,.8,angle,pitch);
    else if(key==='flame'){
      const size=3+progress*8;
      oriented(key,x,y,z,size*1.7,size,size,angle,pitch);
      oriented('exhaust',x-Math.cos(angle)*size,y-Math.sin(angle)*size,z,size*.7,size*.6,size*.6,angle,pitch);
    }else{
      oriented(key,x,y,z,1,1,1,angle,pitch);
      if(key==='rocket')oriented('exhaust',x-Math.cos(angle)*9,y-Math.sin(angle)*9,z,6,1.8,1.8,angle,pitch);
    }
  }
  for(const [key,pool]of Object.entries(projectilePools)){pool.count=counts[key];pool.instanceMatrix.needsUpdate=true;}
  metrics.projectileKinds=Object.keys(counts).filter(key=>counts[key]>0);
  let ri=0;
  for(const pile of G.piles){if(pile.dead||!explored(pile.x,pile.y))continue;for(let i=0;i<8&&ri<100;i++)put(resourceInstances,ri++,pile.x+(i%3-1)*10,pile.y+(Math.floor(i/3)-1)*10,4+(i%2)*4,8,7,7);}
  resourceInstances.count=ri;resourceInstances.instanceMatrix.needsUpdate=true;
  // Reuse GPU buffers: lightning used to allocate/dispose a geometry on every frame.
  for(const kind of ['shock','rail']){
    let pool=beamPools[kind];
    if(!pool){
      const positions=new Float32Array(64*9*2*3),geometry=new THREE.BufferGeometry();
      geometry.setAttribute('position',new THREE.BufferAttribute(positions,3).setUsage(THREE.DynamicDrawUsage));
      const line=new THREE.LineSegments(geometry,new THREE.LineBasicMaterial({color:kind==='rail'?'#dfbaff':'#aaffff',depthWrite:false}));
      line.frustumCulled=false;scene.add(line);pool=beamPools[kind]={line,positions};
    }
    let n=0;
    for(const a of G.shockArcs){
      if((a.kind||'shock')!==kind||!explored(a.x,a.y)||n>=64*9*2*3)continue;
      const dx=a.tx-a.x,dy=(a.worldTY??a.ty)-a.y,len=Math.max(1,Math.hypot(dx,dy));
      for(let i=0;i<9;i++)for(const j of [i,i+1]){
        const t=j/9,jitter=kind==='rail'||j===0||j===9?0:Math.sin(j*7+G.time*45)*9;
        pool.positions[n++]=lerp(a.x,a.tx,t)-dy/len*jitter;
        pool.positions[n++]=-lerp(a.y,a.worldTY??a.ty,t)-dx/len*jitter;
        pool.positions[n++]=lerp(a.sourceZ||25,a.targetZ||25,t)+jitter*.4;
      }
    }
    pool.line.geometry.setDrawRange(0,n/3);pool.line.geometry.attributes.position.needsUpdate=n>0;pool.line.visible=n>0;
  }
  metrics.activeBeams=G.shockArcs.length;
  if(ghostType!==G.placing){if(ghost){scene.remove(ghost);ghost.geometry.dispose();ghost.material.dispose();}ghost=null;ghostType=G.placing;if(ghostType){const s=BUILD_DEFS[ghostType].size*TILE;ghost=new THREE.Mesh(new THREE.BoxGeometry(s,s,35),new THREE.MeshBasicMaterial({color:'#8fe6bc',transparent:true,opacity:.3,depthWrite:false}));scene.add(ghost);}}
  if(ghost){const px=Math.round((G.mouse.wx-BUILD_DEFS[G.placing].size*TILE/2)/32)*32,py=Math.round((G.mouse.wy-BUILD_DEFS[G.placing].size*TILE/2)/32)*32,s=BUILD_DEFS[G.placing].size*TILE;ghost.position.set(px+s/2,-py-s/2,17.5);ghost.material.color.set(canPlace(G.placing,px,py)?'#85e7b1':'#f07465');}
}
function updateFogTexture(){
  if(fogTime===G.fogSeenVersion)return;
  fogTime=G.fogSeenVersion;
  const data=fogPixels.data;
  for(let i=0;i<COLS*ROWS;i++){data[i*4]=13;data[i*4+1]=20;data[i*4+2]=22;data[i*4+3]=G.fogSeen[i]?0:245;}
  fogMaskContext.putImageData(fogPixels,0,0);
  fogContext.clearRect(0,0,fogCanvas.width,fogCanvas.height);
  fogContext.imageSmoothingEnabled=true;fogContext.imageSmoothingQuality='high';
  fogContext.filter='blur(4px)';
  // Overscan avoids a transparent strip at the world boundary after the blur.
  fogContext.drawImage(fogMask,-4,-4,fogCanvas.width+8,fogCanvas.height+8);
  fogContext.filter='none';fogTexture.needsUpdate=true;
  api.fogSmooth=true;metrics.fogUploads=(metrics.fogUploads||0)+1;
}

function overlay() {
  const ctx=G.ctx,{w,h,dpr}=G.view;ctx.setTransform(dpr,0,0,dpr,0,0);ctx.clearRect(0,0,w,h);
  const gradient=ctx.createRadialGradient(w*.5,h*.45,h*.2,w*.5,h*.5,w*.75);gradient.addColorStop(0,'rgba(3,12,19,0)');gradient.addColorStop(1,'rgba(3,12,19,.3)');ctx.fillStyle=gradient;ctx.fillRect(0,0,w,h);
  for(const item of records.values()){
    const e=item.entity;if(!item.root.visible)continue;
    if(e.hp<e.maxHp||e.selected){const b=e.kind==='building',p=api.project(b?e.cx:e.x,b?e.cy:e.y,(b?70:e.def.alt||0)+(b?5:35));const bw=b?52:27;ctx.fillStyle='#071217b8';ctx.fillRect(p.x-bw/2,p.y,bw,4);ctx.fillStyle=e.hp/e.maxHp<.3?'#ed8b66':e.side==='player'?'#8ce8c7':'#eea176';ctx.fillRect(p.x-bw/2,p.y,bw*Math.max(0,e.hp/e.maxHp),3);if(e.type==='hacker'&&e.selected){ctx.fillStyle='#9ff8e5';ctx.font='bold 9px monospace';ctx.textAlign='center';ctx.fillText('LV.'+hackerLevel(e),p.x,p.y-5);}}
    if(e.stunned>0){const p=api.project(e.x,e.y,(e.def.alt||0)+42);ctx.fillStyle='#bcf6ff';ctx.font='bold 10px monospace';ctx.textAlign='center';ctx.fillText('ЭМИ '+e.stunned.toFixed(1),p.x,p.y);}
  }
  for(const f of G.floats){if(!explored(f.x,f.y))continue;const p=api.project(f.x,f.y,30);ctx.globalAlpha=Math.min(1,f.life);ctx.fillStyle=f.color||'#d5f3de';ctx.font='bold 11px monospace';ctx.textAlign='center';ctx.fillText(f.text,p.x,p.y);ctx.globalAlpha=1;}
  for(const m of G.markers||[]){const p=api.project(m.x,m.y,1);ctx.strokeStyle=m.type==='attack'?'#f89c70':'#9cf3cd';ctx.lineWidth=1.5;ctx.beginPath();ctx.ellipse(p.x,p.y,12+m.t*15,(12+m.t*15)*api.yScale,0,0,TAU3);ctx.stroke();}
  for(const b of buildingsOf('player'))if(b.rally&&b.selected){const p=api.project(b.rally.x,b.rally.y,1);ctx.strokeStyle='#8bdadf';ctx.beginPath();ctx.moveTo(p.x,p.y);ctx.lineTo(p.x,p.y-25);ctx.stroke();ctx.fillStyle='#8bdadf';ctx.fillRect(p.x,p.y-25,13,8);}
  for(const cloud of G.nukeClouds||[]){const p=api.project(cloud.x,cloud.y,70);const radius=(60+(cloud.max-cloud.t)*15)*G.cam.zoom;ctx.fillStyle='rgba(137,109,72,.35)';ctx.beginPath();ctx.ellipse(p.x,p.y-radius,Math.min(240,radius),Math.min(100,radius*.5),0,0,TAU3);ctx.fill();}
  if(G.paused&&!G.over){ctx.fillStyle='rgba(4,13,21,.5)';ctx.fillRect(0,0,w,h);ctx.fillStyle='#a7e9ef';ctx.font='bold 34px sans-serif';ctx.textAlign='center';ctx.fillText('ПАУЗА',w/2,h/2);}
}
function updateStatus(){
  const el=document.getElementById('graphicsStatus');
  if(el)el.textContent=failed?'WebGL недоступен · совместимый 2D':!wanted?'Совместимый 2D':`WebGL 3D · ${profile==='high'?'тени + PBR':'экономичный'} · локальные модели`;
  const b=document.getElementById('btnGraphics');if(b)b.textContent=wanted&&!failed?'3D':'2D';
}
function render(){
  if(!wanted||failed){api.active=false;if(renderer)renderer.domElement.style.display='none';return false;}
  if(!renderer&&!init())return false;
  api.active=true;renderer.domElement.style.display='block';
  try{
    const ratio=Math.min(G.view.dpr,profile==='high'?1.5:1)*Math.max(.7,Math.sqrt(G.quality||1));
    const width=Math.floor(G.view.w*ratio),height=Math.floor(G.view.h*ratio);
    if(renderer.domElement.width!==width||renderer.domElement.height!==height){renderer.setPixelRatio(ratio);renderer.setSize(G.view.w,G.view.h,false);}
    renderer.domElement.style.width=G.view.w+'px';renderer.domElement.style.height=G.view.h+'px';
    if(environmentDirty)createEnvironment();
    clampCamera();syncCamera();
    if(sessionRef!==G.entities[0]){sessionRef=G.entities[0];fogTime=-1;decalSource=null;decalTime=-1;}
    if(terrainSource!==G.terrain||terrainVersion!==G.map)buildWorld();
    updateEntities();updateEffects();updateFogTexture();
    if(decalSource!==G.decals || G.time-decalTime>.4 || G.time<decalTime){decalContext.clearRect(0,0,1024,820);if(G.decals)decalContext.drawImage(G.decals,0,0,1024,820);decalTexture.needsUpdate=true;decalSource=G.decals;decalTime=G.time;}
    renderer.render(scene,camera);metrics.draws=renderer.info.render.calls;metrics.triangles=renderer.info.render.triangles;metrics.geometries=renderer.info.memory.geometries;
    overlay();
    return true;
  }catch(error){api.failedReason=String(error);failed=true;api.active=false;renderer.domElement.style.display='none';updateStatus();console.error('3D render failed; switching to 2D.',error);notify('3D-рендер недоступен. Включён совместимый 2D.','warn');return false;}
}

function createShowroom(){
  if(!G.ready)return;
  const mobile=window.matchMedia?.('(pointer: coarse)').matches;api.setMode(mobile?'balanced':'high');const setting=document.getElementById('graphicsMode');if(setting)setting.value=mobile?'balanced':'high';
  startGame('easy');G.sandbox=true;G.ai=null;G.credits.player=75000;
  for(const b of buildingsOf('enemy'))markWorldRect(b.x+5,b.y+5,b.w-10,b.h-10,0);
  G.entities=G.entities.filter(e=>e.side!=='enemy');
  const lineup=['tank','light_tank','siege_tank','aa_tank','flame_tank'];
  lineup.forEach((type,i)=>spawnUnit(type,'player',1030+i*90,1780,{facing:-PI/5}));
  ['heavy_tank','rocket_tank','shock_tank','rail_tank'].forEach((type,i)=>spawnUnit(type,'player',1060+i*100,1910,{facing:-PI/5}));
  ['rifle','mg','rpg','sniper','hacker'].forEach((type,i)=>spawnUnit(type,'player',1130+i*30,2010,{facing:-PI/5}));
  spawnUnit('heli','player',1100,1560,{facing:0});spawnUnit('plane','player',1400,1570,{facing:-PI/8});
  spawnBuilding('armory','player',1550,2200);spawnBuilding('shock_tower','player',1550,1720);
  G.cam.zoom=1.35;centerOn(1200,1830);setSelection([]);updateFog();updateHUD(true);
  notify('ПОЛИГОН 3D: колесо / два пальца — осмотр. Волны врага отключены.','good');
}
function bindControls(){
  if(window.matchMedia?.('(pointer: coarse)').matches){
    api.setMode('balanced');const select=document.getElementById('graphicsMode');if(select)select.value='balanced';
  }
  document.getElementById('showroomBtn')?.addEventListener('click',createShowroom);
  document.getElementById('lightingMode')?.addEventListener('change',e=>api.setLighting(e.target.value));
  document.getElementById('btnLighting')?.addEventListener('click',()=>{const keys=Object.keys(LIGHTING);api.setLighting(keys[(keys.indexOf(lightingKey)+1)%keys.length]);});
  document.getElementById('btnInspect')?.addEventListener('click',()=>api.inspectSelection());
  document.getElementById('btnMenu')?.addEventListener('click',()=>{G.running=false;G.paused=true;G.placing=null;G.touchCommand=false;document.getElementById('menu').classList.remove('hidden');});

  document.getElementById('graphicsMode')?.addEventListener('change',e=>api.setMode(e.target.value));
  document.getElementById('btnGraphics')?.addEventListener('click',()=>{const mode=wanted?'classic':window.matchMedia?.('(pointer: coarse)').matches?'balanced':'high';api.setMode(mode);const select=document.getElementById('graphicsMode');if(select)select.value=mode;});
  document.getElementById('cameraAngle')?.addEventListener('input',e=>{api.angle=Number(e.target.value);const v=document.getElementById('cameraAngleValue');if(v)v.textContent=api.angle+'°';});
  updateStatus();
}
window.addEventListener('load',bindControls);
