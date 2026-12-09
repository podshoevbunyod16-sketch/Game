// Offline-only model rasterizer. Never included in the Android/browser runtime.
import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { vehicle, building, loadSurfaceMaps } from '../src/renderer3d.js';
import turretBytes from '../assets/models/weapon-turret.glb';
import turretPalette from '../assets/models/turret-palette.png';

window.prepareModelBaker = async () => {
  await loadSurfaceMaps();
  const loader=new GLTFLoader();
  loader.manager.setURLModifier(url=>url.endsWith('colormap.png')?turretPalette:url);
  const downloaded=(await loader.parseAsync(turretBytes.buffer.slice(turretBytes.byteOffset,turretBytes.byteOffset+turretBytes.byteLength), '')).scene;
  const renderer=new THREE.WebGLRenderer({alpha:true,antialias:true,preserveDrawingBuffer:true});
  renderer.setClearColor(0,0);renderer.outputColorSpace=THREE.SRGBColorSpace;
  renderer.toneMapping=THREE.ACESFilmicToneMapping;renderer.toneMappingExposure=1.25;
  const scene=new THREE.Scene();scene.add(new THREE.HemisphereLight('#e3efff','#83795c',2.5));
  const sun=new THREE.DirectionalLight('#fff0d3',3.1);sun.position.set(-100,-80,200);scene.add(sun);
  const rim=new THREE.DirectionalLight('#b6dcf3',1);rim.position.set(100,100,90);scene.add(rim);
  const camera=new THREE.OrthographicCamera(-64,64,64,-64,1,1000);camera.up.set(0,0,1);camera.position.set(0,-150,180);camera.lookAt(0,0,0);
  return {
    bake(type,side,kind){
      const isBuilding=kind==='building',inf=!isBuilding&&UNIT_DEFS[type].cat==='inf';
      const model=isBuilding?building(type,side):vehicle(type,side);
      // A licensed external weapon model replaces the ordinary turret's upper assembly.
      if(type==='turret'){
        const old=model.getObjectByName('turret');if(old)old.removeFromParent();
        const imported=downloaded.clone(true),box=new THREE.Box3().setFromObject(imported),size=box.getSize(new THREE.Vector3());
        imported.name='turret';imported.scale.setScalar(45/Math.max(size.x,size.z));imported.rotation.x=Math.PI/2;imported.position.z=30;model.add(imported);
      }
      if(inf)model.scale.setScalar(1.35);
      const turret=model.getObjectByName('turret');
      const frames=isBuilding?(turret?16:1):16,cell=isBuilding?(turret?256:384):inf?192:256;
      const span=isBuilding?BUILD_DEFS[type].size*TILE+130:inf?76:type==='plane'?150:140;
      const layers=turret?2:1,phases=inf?3:1;
      const cols=isBuilding?1:8,rows=Math.ceil(frames/cols);
      const framesOut=[],capture=document.createElement('canvas');capture.width=capture.height=cell;const captureCtx=capture.getContext('2d',{willReadFrequently:true});
      renderer.setSize(cell,cell,false);camera.left=camera.bottom=-span/2;camera.right=camera.top=span/2;camera.updateProjectionMatrix();
      const root=new THREE.Group();scene.add(root);root.add(model);
      const turretPosition=turret?.position.clone();
      for(let phase=0;phase<phases;phase++)for(let layer=0;layer<layers;layer++)for(let frame=0;frame<frames;frame++){
        model.visible=true;model.rotation.z=-frame/frames*Math.PI*2;
        if(inf){for(const [name,sign] of [['leg-1',1],['leg1',-1]]){const leg=model.getObjectByName(name);if(leg)leg.rotation.y=phase===0?0:sign*(phase===1?.55:-.55);}}
        if(layers===2){
          // Bake independent hull and turret headings; gameplay keeps its true aim angle.
          for(const child of model.children)child.visible=layer===0?child!==turret:child===turret;
          turret.position.copy(turretPosition);if(layer===1){turret.position.x=0;turret.position.y=0;}
        }
        renderer.render(scene,camera);
        captureCtx.clearRect(0,0,cell,cell);captureCtx.drawImage(renderer.domElement,0,0);
        const data=captureCtx.getImageData(0,0,cell,cell).data;
        let left=cell,top=cell,right=0,bottom=0;
        for(let y=0;y<cell;y++)for(let x=0;x<cell;x++)if(data[(y*cell+x)*4+3]>2){left=Math.min(left,x);right=Math.max(right,x);top=Math.min(top,y);bottom=Math.max(bottom,y);}
        if(left===cell)throw Error('Empty model frame: '+type);
        left=Math.max(0,left-2);top=Math.max(0,top-2);right=Math.min(cell-1,right+2);bottom=Math.min(cell-1,bottom+2);
        const w=right-left+1,h=bottom-top+1,crop=document.createElement('canvas');crop.width=w;crop.height=h;
        crop.getContext('2d').drawImage(capture,left,top,w,h,0,0,w,h);
        framesOut.push({crop,rect:{w,h,ox:(left-cell/2)*span/cell,oy:(top-cell/2)*span/cell}});
      }
      scene.remove(root);
      // Tight shelf packing removes transparent padding while retaining supersampled detail.
      let x=2,y=2,rowHeight=0;const width=1024;
      for(const entry of framesOut){const r=entry.rect;if(x+r.w+2>width){x=2;y+=rowHeight+2;rowHeight=0;}r.x=x;r.y=y;x+=r.w+2;rowHeight=Math.max(rowHeight,r.h);}
      const canvas=document.createElement('canvas');canvas.width=width;canvas.height=y+rowHeight+2;const ctx=canvas.getContext('2d');
      for(const entry of framesOut)ctx.drawImage(entry.crop,entry.rect.x,entry.rect.y);
      return {png:canvas.toDataURL('image/png').split(',')[1],meta:{file:`${type}-${side}.png`,cell,span,frames,layers,phases,kind,width:canvas.width,height:canvas.height,rects:framesOut.map(e=>e.rect),decodedBytes:canvas.width*canvas.height*4}};
    },
    close(){renderer.dispose();}
  };
};
