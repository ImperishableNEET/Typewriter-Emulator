"""Extract the playable meshes and optical master from the current operating Blender scene."""
from pathlib import Path
import bpy, numpy as np, json, collections, struct, wave, io, sys
from mathutils import Vector
s=bpy.context.scene;s.frame_set(1);dg=bpy.context.evaluated_depsgraph_get()
master=next(o for o in s.objects if o.get('accent_machine'))
assets=Path(__file__).resolve().parents[1]/'GodivaStudio/assets'
dst=Path(sys.argv[sys.argv.index('--output')+1]) if '--output' in sys.argv else assets
dst.mkdir(exist_ok=True,parents=True)
def xyz(v):return [v[0]*10,v[2]*10,-v[1]*10]
preserve_media='--preserve-media' in sys.argv
if preserve_media:
    chars=json.loads((assets/'machine.json').read_text(encoding='utf8'))['chars']
else:
    templates=json.loads(master['accent_templates'])
    atlas=np.zeros((52*8,32*11,4),dtype=np.float32);atlas[:,:,:3]=1
    img_cache={};chars={}
    for i,(ch,name) in enumerate(templates.items()):
        mesh=bpy.data.meshes[name];mat=mesh.materials[0]
        tex=next(n for n in mat.node_tree.nodes if n.type=='TEX_IMAGE');im=tex.image;w,h=im.size[:]
        if im.name not in img_cache:
            pix=np.empty(w*h*4,np.float32);im.pixels.foreach_get(pix);img_cache[im.name]=pix.reshape(h,w,4)[:,:,0]
        uv=np.array([d.uv[:] for d in mesh.uv_layers.active.data])*[w,h]
        x,y=np.rint(uv.min(0)).astype(int);r,t=np.rint(uv.max(0)).astype(int);cell=img_cache[im.name][y:t,x:r]
        # The approved atlas stores optical darkness relative to the paper.
        xx=(i%11)*32;yy=(7-i//11)*52
        atlas[yy:yy+52,xx:xx+32,3]=cell
        chars[ch]=[xx,(i//11)*52]
    im=bpy.data.images.new('Desktop strike master',352,416,alpha=True)
    im.pixels.foreach_set(atlas.ravel());im.filepath_raw=str(dst/'strikes.png');im.file_format='PNG';im.save()
    from mathutils.bvhtree import BVHTree
    pressure=np.zeros_like(atlas);pressure[:,:,:3]=1
    for face in s.objects:
        if 'face_loops' not in face:continue
        ch=face['character']
        if face['shifted_face'] and ch=='.':continue
        verts=[v.co.copy() for v in face.data.vertices]
        cap=max(v.y for v in verts)
        polys=[p.vertices[:] for p in face.data.polygons if all(abs(verts[i].y-cap)<1e-6 for i in p.vertices)]
        tree=BVHTree.FromPolygons(verts,polys)
        xx,top=chars[ch];yy=416-top-52
        for row in range(52):
            z=(-1.2486+(row+.5)*4.04518/52)/100-(.066 if face['shifted_face'] else 0)
            for col in range(32):
                x=(-1.25+(col+.5)*2.5/32)/100
                pressure[yy+row,xx+col,3]=float(tree.ray_cast(Vector((x,.05,z)),Vector((0,-1,0)),.1)[0] is not None)
    xx,top=chars['1'];sx,st=chars['l'];pressure[416-top-52:416-top,xx:xx+32]=pressure[416-st-52:416-st,sx:sx+32]
    im.pixels.foreach_set(pressure.ravel());im.filepath_raw=str(dst/'pressure.png');im.save()
bars={o['guide_key']:o for o in s.objects if 'guide_key' in o}
def bar_info(o):
    a=Vector(o.rotation_axis_angle[1:])
    axis=o.parent.matrix_world.to_quaternion()@a
    return dict(pivot=xyz(o.matrix_world.translation),axis=[axis.x,axis.z,-axis.y],angle=float(o.animation_data.drivers.find('rotation_axis_angle',index=0).driver.expression.split('*')[0]))
rig={k:bar_info(o) for k,o in bars.items()}
parts=collections.defaultdict(lambda:collections.defaultdict(list));materials={};keypoints={}
def material(mat):
    name=mat.name if mat else 'Default'
    if name not in materials:
        col=[.3,.32,.31];metal=.1;rough=.5;transmission=0.;ior=1.5
        if mat:
            col=list(mat.diffuse_color[:3])
            bs=next((n for n in mat.node_tree.nodes if n.type=='BSDF_PRINCIPLED'),None) if mat.use_nodes else None
            if bs:
                col=list(bs.inputs['Base Color'].default_value[:3]);metal=bs.inputs['Metallic'].default_value;rough=bs.inputs['Roughness'].default_value
                transmission=float(bs.inputs["Transmission Weight"].default_value)
                ior=float(bs.inputs["IOR"].default_value)
        materials[name]=[col,metal,rough]
        if transmission>0.:
            materials[name].extend([transmission,ior])
    return name
release_key=next(o for o in s.objects if o.get('key_label')=='⇄')
margin_stems=('Margin release |','Margin | left bypass pivot slide','Margin | line lock rockshaft',
              'Margin | release link','Jam release |','Key pivot | ⇄')
margin_moving={}
flex_indices={};flex_poses={};flex_values={};flex_surfaces={}
shift_moving={}
shift_keys={name:next(o for o in s.objects if o.get('key_label')==name) for name in ('Left shift','Right shift','Shift lock')}
def shift_controls(left,right,latched):
    for name,val in zip(shift_keys,(left,right,latched)):
        shift_keys[name]['press']=float(val)
        shift_keys[name].update_tag()
    master['shift_lock']=float(latched);master.update_tag();bpy.context.view_layer.update()
# The derivative can open on a different typing take. Sample the key inputs in this
# private export process only. The saved Blender documents and their actions stay intact.
counterstop=next(o for o in s.objects if o.name.startswith('Margin release | counterstop slide'))
counterstop_rocker=next(o for o in s.objects if o.name.startswith('Margin release | counterstop rocker'))

def controls(press,bypass,column_delta):
    release_key['press']=press
    master['margin_released']=bypass
    master['column']=0.
    master['right_margin']=-column_delta
    release_key.update_tag();master.update_tag();bpy.context.view_layer.update()
    # Both inputs carry animation. Blender can evaluate a custom-property
    # driver before the other input finishes updating in the same graph pass.
    # Flush the two intermediate driver stages after the input values settle.
    counterstop.update_tag();bpy.context.view_layer.update()
    counterstop_rocker.update_tag();bpy.context.view_layer.update()
controls(0.,0.,-2.)
shift_controls(False,False,False)
sys.path.insert(0,str(Path(__file__).resolve().parents[2]/"Source"))
from desktop_bail_grabs import BailGrabExport
from desktop_paper_grabs import PaperGrabExport
from desktop_key_action import KeyActionExport
from desktop_key_grabs import KeyGrabExport
from desktop_tab_rig import TabExport
from desktop_touch_rig import TouchExport
from desktop_carriage_rig import CarriageExport
from desktop_ribbon_rig import RibbonExport
tab_rig=TabExport(s,master)
ribbon_rig=RibbonExport(s,master,dg)
hood_groups=set()
base_left=float(master['left_margin'])
base_right=float(master['right_margin'])
carriage_rig=CarriageExport(s,master,dg)
touch_rig=TouchExport(s,master,dg)
bail_grabs=BailGrabExport(s,master,dg)
paper_grabs=PaperGrabExport(s,master,dg)
key_actions=KeyActionExport(s,bars,dg)
key_export=KeyGrabExport(s,master,dg)
rail_motion={}
for o in s.objects:
    if o.type not in ('MESH','FONT','CURVE','SURFACE') or (o.hide_render and not o.get('ribbon_trigger')):continue
    chain=[o];p=o.parent
    while p:chain.append(p);p=p.parent
    if master.parent not in chain:continue
    if any(n in o.name.lower() for n in ['stationery','carbon stack','impression','paper mesh','witness mark']):continue
    group='body';bar=next((a for a in chain if 'guide_key' in a),None)
    key=next((a for a in chain if a.name.startswith('Key pivot | ')),None)
    if bar:group='bar:'+bar['guide_key']
    elif key:group='key:'+key.name.split(' | ',1)[1].rsplit('.',1)[0]
    elif any(a.name.startswith('Inspection | removable hood') for a in chain):group='hood'
    elif any(a.name.startswith(('Carriage | lateral travel','Carriage | sliding','Carriage | translating','Carriage travel','Carriage assembly','Carriage | travel','Carriage | linear')) for a in chain):group='carriage'
    elif any(a.name.startswith('Shift | type segment lift') for a in chain):group='segment'
    if o.name.startswith('Key ') and ' | ' in o.name and o.name[4].isdigit():
        label=o.name.split(' | ')[1].rsplit('.',1)[0]
        keypoints[label]=xyz(o.matrix_world@(sum((Vector(p) for p in o.bound_box),Vector())/8))
        group='key:'+label
    for prefix,part in [('Postcard bail | left roller spindle','roller_left'),('Postcard bail | right roller spindle','roller_right'),('Postcard bail | scale and straps','bail'),('Carriage return | pivot','return_lever'),('Platen | axle rotation','platen'),('Left | ribbon reel axis','reel_left'),('Right | ribbon reel axis','reel_right')]:
        if any(a.name.startswith(prefix) for a in chain):
            group=part;break
    if o.name.startswith(('Ribbon | lower red band','Ribbon | upper black band')):group='ribbon'
    if any('Body casting and underpan' in c.name for c in o.users_collection):
        group='shell'
        if o.name.startswith(('Rolled steel base flange','Underpan joint |','Moulded isolation foot')):
            group='base_cover'
        elif o.name.startswith('Lower mechanism pan'):
            group='inner_pan'
    if o.name.startswith('Cast crossmember | behind the number row') and o.get('photo_fitted'):
        group='shell'
    if o.name.startswith('Spacebar | long'):group='key:Space'
    if any(a.name.startswith('Margin | adjustable right stop') for a in chain):
        group='margin_stop:right'
    elif any(a.name.startswith('Margin | adjustable left stop') for a in chain):
        group='margin_stop:left'
    elif group=='carriage':
        # H and L are fixed to the traveling rack, independent of the adjustable stops.
        pass
    elif any(a.name.startswith(margin_stems) for a in chain):
        driver=o.parent if o.name.startswith('Service key stem | ') else o
        group='margin_part:'+driver.name
        margin_moving[group]=driver
    elif o.name.startswith('Shift works |') or group in ('key:Left shift','key:Right shift','key:Shift lock'):
        group='shift_part:'+o.name
        shift_moving[group]=o
    if o.name.startswith('Tabulator key | '):
        label=o.name.split(' | ',1)[1].split('.')[0]
        keypoints[label]=xyz(o.matrix_world@(sum((Vector(p) for p in o.bound_box),Vector())/8))
    if o.name.startswith('Ribbon index | '):
        label=o.name.split(' | ',1)[1].split('.')[0]
        keypoints['Ribbon index '+label]=xyz(o.matrix_world@(sum((Vector(p) for p in o.bound_box),Vector())/8))
    if o.name.startswith('Manual ribbon | ') and 'side-guide finger tab' in o.name:
        side='left' if 'Left' in o.name else 'right'
        keypoints['Ribbon guide '+side]=xyz(o.matrix_world@(sum((Vector(p) for p in o.bound_box),Vector())/8))
    group=tab_rig.group(o,chain,group)
    group=ribbon_rig.group(o,group)
    group=carriage_rig.group(o,chain,group)
    group=touch_rig.group(o,group)
    group=paper_grabs.group(o,chain,group)
    group=bail_grabs.group(o,chain,group)
    group=key_actions.group(o,chain,group)
    group=key_export.group(o,chain,group)
    if o.name.startswith('Escapement | Fixed dog'):
        group='escape:fixed'
    if o.name.startswith('Escapement | Spring hook post'):
        group='escape:post'
    guide=next((a for a in chain if a.name.startswith('Carriage bearing | ') and a.name.endswith('guide D')),None)
    if o.name.endswith('vee race') and o.name.startswith('Carriage bearing | '):
        group='race:'+o.name
        rail_motion[group]=[1 if 'moving' in o.name else 0]
    if guide:
        if 'radius_mm' in o:
            group='rolling:'+o.name
            axis=Vector(o['axis_in_guide'])
            rail_motion[group]=[xyz(o.matrix_world.translation),list(Vector(xyz(axis)).normalized()),o['radius_mm']/100]
        else:
            group='sliding:'+guide.name
            rail_motion[group]=[]
    if o.get('rear_carriage_cover'):
        group='rear_carriage_cover'
    if any(a.name.startswith('Inspection | removable hood') for a in chain):hood_groups.add(group)
    e=o.evaluated_get(dg);me=e.to_mesh()
    if not me:continue
    me.calc_loop_triangles()
    n=len(me.vertices);nt=len(me.loop_triangles)
    if nt:
        pos=np.empty((n,3),np.float32);norm=pos.copy();me.vertices.foreach_get('co',pos.ravel());me.vertices.foreach_get('normal',norm.ravel())
        # The removable exterior panels mix flat sheet metal and rounded edges.
        # Preserve Blender's face-corner normals across their stamped rims.
        corner_normals=group in ('base_cover','inner_pan','rear_carriage_cover')
        if corner_normals:
            vertices=np.empty(len(me.loops),np.int32)
            me.loops.foreach_get('vertex_index',vertices)
            pos=pos[vertices]
            norm=np.empty((len(me.loops),3),np.float32)
            me.corner_normals.foreach_get('vector',norm.ravel())
        transform=np.array(e.matrix_world);pos=pos@transform[:3,:3].T+transform[:3,3];norm=norm@np.linalg.pinv(transform[:3,:3])
        norm/=np.maximum(1e-12,np.linalg.norm(norm,axis=1,keepdims=True))
        tris=np.empty((nt,3),np.int32);ids=np.empty(nt,np.int32)
        me.loop_triangles.foreach_get('loops' if corner_normals else 'vertices',tris.ravel());me.loop_triangles.foreach_get('material_index',ids)
        for mid in np.unique(ids):
            inds=tris[ids==mid][:,::-1].ravel();idx,back=np.unique(inds,return_inverse=True)
            v=pos[idx][:,[0,2,1]]*10;v[:,2]*=-1
            ns=norm[idx][:,[0,2,1]];ns[:,2]*=-1
            material_name=material(me.materials[int(mid)] if int(mid)<len(me.materials) else None)
            ribbon_rig.capture(group,material_name,idx)
            carriage_rig.capture(group,material_name,idx)
            shape_keys=getattr(o.data,'shape_keys',None)
            if group in margin_moving and shape_keys and len(shape_keys.key_blocks)>1:
                assert len(shape_keys.key_blocks)==2,(o.name,'additional moving profiles need separate morphs')
                flex_indices[group,material_name]=idx
                flex_values[group]=shape_keys.key_blocks[1]
                flex_poses[group]=[]
            parts[group][material_name].append((v.astype('<f4'),ns.astype('<f4'),back.astype('<i4')))
    e.to_mesh_clear()
# Rotation, translation and stretch use the native constraint evaluation. Five samples
# across a press preserve the arc of the pivoted lever and the clevis-to-crank rod.
# The right-stop and bypass flags are independent of key depression.
basis=np.array([[10.,0.,0.,0.],[0.,0.,10.,0.],[0.,-10.,0.,0.],[0.,0.,0.,1.]])
inv_basis=np.linalg.inv(basis)
rest_inverse={name:np.linalg.inv(np.array(o.evaluated_get(dg).matrix_world)) for name,o in margin_moving.items()}
track={name:[] for name in margin_moving}
column_samples=[-2.,-1.,-.65,0.,.65,1.,2.]
for column_delta in column_samples:
    for bypass in (0.,1.):
        for press in np.linspace(0.,1.,5):
            controls(float(press),bypass,column_delta)
            for name,value in flex_values.items():flex_poses[name].append(round(value.value,7))
            for name,o in margin_moving.items():
                delta=basis@np.array(o.evaluated_get(dg).matrix_world)@rest_inverse[name]@inv_basis
                # Godot consumes the three basis columns, followed by the origin.
                track[name].append(np.round(delta[:3,:].T.flatten(),7).tolist())
controls(1.,1.,0.)
for (name,mat),idx in flex_indices.items():
    o=margin_moving[name].evaluated_get(dg);me=o.to_mesh()
    pos=np.empty((len(me.vertices),3),np.float32);norm=pos.copy()
    me.vertices.foreach_get('co',pos.ravel());me.vertices.foreach_get('normal',norm.ravel())
    transform=np.linalg.inv(rest_inverse[name])
    pos=(pos[idx]@transform[:3,:3].T+transform[:3,3])[:,[0,2,1]]*10;pos[:,2]*=-1
    norm=norm[idx]@np.linalg.pinv(transform[:3,:3]);norm/=np.maximum(1e-12,np.linalg.norm(norm,axis=1,keepdims=True))
    norm=norm[:,[0,2,1]];norm[:,2]*=-1
    flex_surfaces[name,mat]=(pos.astype('<f4'),norm.astype('<f4'))
    o.to_mesh_clear()
identity=np.eye(4)[:3,:].T.flatten()
margin_motion={name:poses for name,poses in track.items() if not np.allclose(poses,identity,atol=1.e-6)}
controls(0.,0.,-2.)
shift_inverse={name:np.linalg.inv(np.array(o.evaluated_get(dg).matrix_world)) for name,o in shift_moving.items()}
shift_track={name:[] for name in shift_moving}
for locked in (False,True):
    for right in (False,True):
        for left in (False,True):
            shift_controls(left,right,locked)
            for name,o in shift_moving.items():
                delta=basis@np.array(o.evaluated_get(dg).matrix_world)@shift_inverse[name]@inv_basis
                shift_track[name].append(np.round(delta[:3,:].T.flatten(),7).tolist())
shift_motion={name:poses for name,poses in shift_track.items() if not np.allclose(poses,identity,atol=1.e-6)}
shift_controls(False,False,False)
tab_data=tab_rig.sample()
ribbon_data=ribbon_rig.manifest()
flex_surfaces.update(ribbon_rig.morphs())
carriage_data,carriage_surfaces=carriage_rig.sample()
flex_surfaces.update(carriage_surfaces)
touch_data=touch_rig.manifest()
keypoints["Touch regulator"]=touch_data["tips"][1]
paper_data=paper_grabs.manifest()
bail_data=bail_grabs.manifest()
action_data=key_actions.manifest()
for key,pivot in key_actions.pivots.items():
    rig[key]["trip_fraction"]=float(pivot["trip_fraction"])
service_key_data=key_export.manifest()
meta=[]
with (dst/'machine.bin').open('wb') as f:
    for group,mats in parts.items():
        for mat,items in mats.items():
            offset=f.tell();index=[];base=0
            for v,ns,ix in items:index.append(ix+base);base+=len(v)
            v=np.concatenate([i[0] for i in items]);ns=np.concatenate([i[1] for i in items]);idx=np.concatenate(index)
            for a in [v,ns,idx]:f.write(a.tobytes())
            surface=[group,mat,offset,len(v),len(idx)]
            if (group,mat) in flex_surfaces:
                surface.append(True)
                for a in flex_surfaces[group,mat]:f.write(a.tobytes())
            meta.append(surface)
(dst/'machine.json').write_text(json.dumps(dict(rail_motion=rail_motion,chars=chars,bars=rig,hood_grip=xyz(next(o for o in s.objects if "inset black enamel" in o.name).matrix_world.translation),key_action=action_data,key_grabs=service_key_data,paper_grabs=paper_data,bail_grabs=bail_data,materials=materials,parts=meta,keys=keypoints,hood_groups=sorted(hood_groups),tab_rig=tab_data,ribbon_rig=ribbon_data,carriage_rig=carriage_data,touch_rig=touch_data,margin_samples=column_samples,margin_flex=flex_poses,margin_motion=margin_motion,shift_motion=shift_motion,margin_reference=[base_left,base_right]),ensure_ascii=False),encoding='utf8')
if not preserve_media:
    snd=s.sequence_editor.strips['Godiva | mechanical Foley'].sound
    with wave.open(io.BytesIO(bytes(snd.packed_file.data)),'rb') as w:
        sr=w.getframerate();w.setpos(int((11-1)*sr/24));raw=w.readframes(int(.28*sr))
    with wave.open(str(dst/'strike.wav'),'wb') as w:w.setparams((1,2,sr,0,'NONE',''));w.writeframes(raw)
print('EXPORTED',len(meta),list(parts),len(chars))
