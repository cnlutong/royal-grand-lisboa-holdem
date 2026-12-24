"""Blender 5, run from project root. Macro insert, units in chip radii."""
import bpy as b, math as m, random, os
from mathutils import Vector
random.seed(54)
b.ops.wm.read_factory_settings(use_empty=True)
s=b.context.scene
s.render.engine='CYCLES'
s.cycles.samples=6
s.cycles.use_denoising=True
s.render.resolution_x,s.render.resolution_y,s.render.resolution_percentage=960,432,100
s.render.fps=30
s.render.use_motion_blur=True
s.render.motion_blur_shutter=.48
s.render.filepath=os.environ.get('C03_TMP','/tmp/dp-c03')+'/chip'
s.world=b.data.worlds.new('Night')
s.world.color=(.032,.04,.05)
s.view_settings.look='AgX - Medium High Contrast'
def mat(n,c,metal=0):
 a=b.data.materials.new(n);a.use_nodes=True
 p=a.node_tree.nodes.get('Principled BSDF')
 p.inputs['Base Color'].default_value=(*c,1)
 p.inputs['Metallic'].default_value=metal
 p.inputs['Roughness'].default_value=.29
 return a
red,blue,ivory,gold,green=[mat(*t) for t in [('Lacquer',(.44,.008,.009)),('Ink',(.006,.055,.093)),('Bone',(.94,.78,.49)),('Foil',(.95,.47,.09),.84),('Felt',(.005,.056,.038))]]
b.ops.mesh.primitive_plane_add(size=90)
b.context.object.data.materials.append(green)
nodes=green.node_tree.nodes
p=nodes.get('Principled BSDF')
p.inputs['Roughness'].default_value=.92
noise=nodes.new('ShaderNodeTexNoise');noise.inputs['Scale'].default_value=3500
bump=nodes.new('ShaderNodeBump');bump.inputs['Strength'].default_value=.55
link=green.node_tree.links.new
link(noise.outputs[0],bump.inputs['Height']);link(bump.outputs[0],p.inputs['Normal'])
def disc(color):
 mesh=b.data.meshes.new(color.name)
 for a in [color,ivory,gold]:mesh.materials.append(a)
 rings=[(.001,.158),(.29,.158),(.32,.159),(.60,.159),(.63,.16),(.72,.16),(.77,.16),(.955,.16),(.981,.155),(1,.133),(1,.102),(1,.093),(1,.068),(1,.058),(1,.026),(.975,.004),(.94,0)]
 v=[];f=[];ids=[]
 for j,(r,z) in enumerate(rings):
  for i in range(120):
   x=m.pi*i/60;v.append((r*m.cos(x),r*m.sin(x),z))
   k=j*120+i;l=j*120+(i+1)%120
   if j:
    f.append((k-120,k,l,l-120))
    ids.append(2 if j in [2,4,11,13] or (j==6 and i%3==0) else (1 if j>=7 and i%15<5 else 0))
 mesh.from_pydata(v,[],f)
 for face,idx in zip(mesh.polygons,ids):face.material_index=idx;face.use_smooth=True
 return mesh
meshes=[disc(red),disc(blue)]
for k,(x,y,count) in enumerate([(-1.35,0,10),(.72,.14,6),(2.81,.44,8),(-3.45,.56,4),(-.55,2,13),(1.6,2.1,10)]):
 for i in range(count):
  o=b.data.objects.new('Clay',meshes[k%2]);s.collection.objects.link(o)
  o.rotation_euler.z=random.random()*6.28
  o.location=(x+random.uniform(-.026,.026),y+5,i*.162)
  for fr in range(-1,20):
   t=max(0,min(1,(fr-k*.18)/16))
   o.location.y=y+5-6.1*(1-(1-t)**1.65)+i*.003*m.sin(t*m.pi)
   o.keyframe_insert(data_path='location',frame=fr)
def point(o,target):
 o.rotation_euler=(Vector(target)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,size,col in [((-4,3,5),1900,4,(1,.48,.16)),((5,1,3),900,3,(.35,.72,1)),((-1,-6,5),490,5,(1,.75,.49))]:
 b.ops.object.light_add(type='AREA',location=pos)
 o=b.context.object;o.data.energy=power;o.data.size=size;o.data.color=col;point(o,(0,0,.4))
b.ops.object.camera_add(location=(1.1,-7,2.45))
c=b.context.object;s.camera=c;point(c,(0,0,.67))
c.data.lens=48;c.data.dof.use_dof=True;c.data.dof.aperture_fstop=.32
for f,d in [(0,11.4),(10,6.1),(16,5.25)]:
 c.data.dof.focus_distance=d;c.data.dof.keyframe_insert(data_path='focus_distance',frame=f)
s.frame_start=0;s.frame_end=15
b.ops.render.render(animation=True)
