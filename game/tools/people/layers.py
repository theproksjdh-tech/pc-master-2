"""Flat layers (colour, normals, object id) of the people for 2D drawing. layers.py OUT px names..."""
import sys,os,bpy,random
from people import scene,person
from cast import CAST
out,px,only=sys.argv[1],int(sys.argv[2]),sys.argv[3:]
def emit(kind,seed=0):
    m=bpy.data.materials.new('e'); m.use_nodes=True; t=m.node_tree; t.nodes.clear()
    e=t.nodes.new('ShaderNodeEmission'); o=t.nodes.new('ShaderNodeOutputMaterial'); t.links.new(e.outputs[0],o.inputs[0])
    if kind=='col': a=t.nodes.new('ShaderNodeVertexColor'); a.layer_name='col'; t.links.new(a.outputs[0],e.inputs[0])
    elif kind=='nor':
        g=t.nodes.new('ShaderNodeNewGeometry'); v=t.nodes.new('ShaderNodeVectorMath'); v.operation='MULTIPLY_ADD'; v.inputs[1].default_value=(.5,)*3; v.inputs[2].default_value=(.5,)*3
        t.links.new(g.outputs['Normal'],v.inputs[0]); t.links.new(v.outputs[0],e.inputs[0])
    else: e.inputs[0].default_value=(*seed,1)
    return m
for p in CAST:
    if only and p['name'] not in only: continue
    scene(px); person(p); s=bpy.context.scene; s.cycles.samples=1; s.render.dither_intensity=0; s.cycles.use_denoising=False; s.cycles.max_bounces=0; s.view_settings.exposure=0; s.cycles.pixel_filter_type='BOX'; s.cycles.filter_width=.01
    obs=[o for o in bpy.data.objects if o.type=='MESH']; names=[o.data.materials[0].name.split('.')[0] for o in obs]
    ms={k:emit(k) for k in('col','nor')}; r=random.Random(1)
    kind={'skin':.1,'hair':.3,'cloth':.5,'hard':.65,'eye':.8,'dark':.9,'metal':1.}
    for k in('col','nor','id'):
        s.view_settings.view_transform='Standard' if k=='col' else 'Raw'
        for i,o in enumerate(obs):
            n=o.name if 0 else names[i]
            o.data.materials.clear(); o.data.materials.append(ms[k] if k!='id' else emit('id',(kind[n],r.random(),r.random())))
        s.render.filepath=os.path.join(out,f"{p['name']}_{k}.png"); bpy.ops.render.render(write_still=True)
    print('done',p['name'],flush=True)
