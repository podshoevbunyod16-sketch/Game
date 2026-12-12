#!/usr/bin/env python3
"""Generate an original game-ready MBT hull GLB. Uses only Python stdlib."""
import json,struct,math,sys
from pathlib import Path
P=[];N=[];I=[];M=[]
materials=[
 {"name":"olive_armor","pbrMetallicRoughness":{"baseColorFactor":[0.27,0.31,0.23,1],"metallicFactor":0.68,"roughnessFactor":0.72}},
 {"name":"dark_steel","pbrMetallicRoughness":{"baseColorFactor":[0.105,0.125,0.105,1],"metallicFactor":0.82,"roughnessFactor":0.62}},
 {"name":"rubber","pbrMetallicRoughness":{"baseColorFactor":[0.055,0.062,0.052,1],"metallicFactor":0.02,"roughnessFactor":0.94}},
 {"name":"worn_armor","pbrMetallicRoughness":{"baseColorFactor":[0.39,0.41,0.32,1],"metallicFactor":0.58,"roughnessFactor":0.78}}
]
# Geometry is authored X-forward, Y-up, Z-across the hull.
def tri(a,b,c,mat):
    base=len(P); P.extend([a,b,c]); ux=b[0]-a[0];uy=b[1]-a[1];uz=b[2]-a[2];vx=c[0]-a[0];vy=c[1]-a[1];vz=c[2]-a[2]
    nx=uy*vz-uz*vy;ny=uz*vx-ux*vz;nz=ux*vy-uy*vx;d=math.sqrt(nx*nx+ny*ny+nz*nz) or 1; n=[nx/d,ny/d,nz/d]
    N.extend([n,n,n]); I.append((mat,[base,base+1,base+2]))
def box(cx,cy,cz,sx,sy,sz,mat=0,rz=0):
    c=math.cos(rz);s=math.sin(rz)
    def v(x,y,z):return [cx+x*c-y*s,cy+x*s+y*c,cz+z]
    x=sx/2;y=sy/2;z=sz/2
    q=[v(-x,-y,-z),v(x,-y,-z),v(x,y,-z),v(-x,y,-z),v(-x,-y,z),v(x,-y,z),v(x,y,z),v(-x,y,z)]
    faces=[(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]
    for a,b,c0,d in faces:tri(q[a],q[b],q[c0],mat);tri(q[a],q[c0],q[d],mat)
def cyl(cx,cy,cz,r,h,mat=1,segments=12,axis='y'):
    # Cylinder axis Y by default, with flat-shaded radial normals.
    ring0=[];ring1=[]
    for j in range(segments):
        a=2*math.pi*j/segments
        if axis=='y':u=[cx+r*math.cos(a),cy-h/2,cz+r*math.sin(a)];v=[cx+r*math.cos(a),cy+h/2,cz+r*math.sin(a)]
        else:u=[cx-h/2,cy+r*math.cos(a),cz+r*math.sin(a)];v=[cx+h/2,cy+r*math.cos(a),cz+r*math.sin(a)]
        ring0.append(u);ring1.append(v)
    for j in range(segments):
        k=(j+1)%segments;tri(ring0[j],ring1[j],ring1[k],mat);tri(ring0[j],ring1[k],ring0[k],mat)
        center0=[cx,cy-h/2,cz] if axis=='y' else [cx-h/2,cy,cz];center1=[cx,cy+h/2,cz] if axis=='y' else [cx+h/2,cy,cz]
        tri(center0,ring0[k],ring0[j],mat);tri(center1,ring1[j],ring1[k],mat)
def wedge_front():
    # Angled glacis wedge, front is +X.
    v=[(20,14,-18),(34,18,-18),(34,28,-18),(14,30,-18),(20,14,18),(34,18,18),(34,28,18),(14,30,18)]
    for a,b,c,d in [(0,3,2,1),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)]:tri(v[a],v[b],v[c],0);tri(v[a],v[c],v[d],0)
# Main hull shell, sloped glacis, rear deck and modular side armor.
box(-1,13,0,62,18,34,0);box(-4,24,0,58,10,32,0);wedge_front();box(-25,27,0,18,5,31,3)
for side in [-1,1]:
    z=side*18
    box(-2,17,z,53,10,3,0);box(-4,25,z,47,5,2,3)
    # Six spaced applique armor blocks per side.
    for j in range(6):
        x=-23+j*8.5;box(x,22,z+side*.9,7.2,7.2,1.5,3,(-.08 if j%2 else .05))
        cyl(x,22,z+side*1.75,.55,.65,1,8)
    # Exhaust guards and rear fuel drum saddles.
    for j in range(5):box(-27+j*2.1,31,z-side*2.1,1.1,1.4,1.4,1)
    cyl(-27,20,z+side*2,4,12,1,16)
# Engine deck grills, slats and access panels.
for j in range(8):box(-21+j*4.2,30,0,1.2,.7,22,1)
for x in [-22,-8,7]:
    box(x,30,0,8,.8,25,3)
    for z in [-8,-4,0,4,8]:cyl(x,30.6,z,.45,.5,1,8)
# Driver hatch, commander's ring and periscope blocks.
cyl(18,30,0,5.5,1.2,1,24);cyl(18,31,0,4.4,.7,3,20)
box(18,32,0,5,1,3,0)
for z in [-7,-3.5,3.5,7]:box(22,31,z,3,1,1.3,1)
cyl(-9,30,0,7,1.2,1,24);cyl(-9,31,0,5.8,.8,3,24)
# Headlights, guards, tow eyes and frontal reinforced ribs.
for side in [-1,1]:
    z=side*12
    cyl(33,18,z,2.1,3,3,12,'x');box(33,18,z+side*2.2,5,4,1,1)
    box(34,15,z,7,1.2,5,1)
    # side fender braces
    for x in [-24,-10,4,18]:box(x,14,side*20,2,8,2,1)
# Reinforced tow hooks and spare track links on rear plate.
for side in [-1,1]:
    z=side*9
    cyl(-33,13,z,2.3,5,1,12,'x');box(-33,10,z,4,2,5,1)
    for j in range(3):box(-29+j*3,21,z,2.5,5,2,1)
# Original geometry is one static hull mesh; turret and running gear remain animated in Three.js.
# Build one primitive per material so GLTF keeps PBR material assignments.
prims=[];binary=bytearray();views=[];accessors=[]
def align4():
    while len(binary)%4:binary.append(0)
def add_accessor(data,component_type,typ,count,target,mins=None,maxs=None):
    align4();offset=len(binary);binary.extend(data);vi=len(views);views.append({"buffer":0,"byteOffset":offset,"byteLength":len(data),"target":target})
    ac={"bufferView":vi,"componentType":component_type,"count":count,"type":typ}
    if mins is not None:ac['min']=mins;ac['max']=maxs
    ai=len(accessors);accessors.append(ac);return ai
for material in range(4):
    tris=[t for m,t in I if m==material]
    if not tris:continue
    verts=[];norms=[];indices=[]
    for m,idx in I:
        if m!=material:continue
        for ii in idx:
            verts.append(P[ii]);norms.append(N[ii]);indices.append(len(indices))
    flatp=[v for xyz in verts for v in xyz];flatn=[v for xyz in norms for v in xyz]
    pos=add_accessor(struct.pack('<%sf'%len(flatp),*flatp),5126,'VEC3',len(verts),34962,[min(v[i] for v in verts) for i in range(3)],[max(v[i] for v in verts) for i in range(3)])
    nor=add_accessor(struct.pack('<%sf'%len(flatn),*flatn),5126,'VEC3',len(norms),34962)
    ind=add_accessor(struct.pack('<%sI'%len(indices),*indices),5125,'SCALAR',len(indices),34963)
    prims.append({"attributes":{"POSITION":pos,"NORMAL":nor},"indices":ind,"material":material,"mode":4})
gltf={"asset":{"version":"2.0","generator":"Game project original MBT hull generator"},"scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"name":"mbt-hull","mesh":0}],"meshes":[{"name":"Original MBT hull","primitives":prims}],"materials":materials,"buffers":[{"byteLength":len(binary)}],"bufferViews":views,"accessors":accessors}
js=json.dumps(gltf,separators=(',',':')).encode();js+=b' '*((4-len(js)%4)%4);binary.extend(b'\0'*((4-len(binary)%4)%4))
length=12+8+len(js)+8+len(binary);glb=struct.pack('<4sII',b'glTF',2,length)+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(binary),bytes((66,73,78,0)))+binary
Path(sys.argv[1]).write_bytes(glb)
print('Wrote',sys.argv[1],'bytes',len(glb),'triangles',len(P),'materials',len(prims))
