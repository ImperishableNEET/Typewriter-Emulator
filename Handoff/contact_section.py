"""Reproduce contact fits from exported vertices in mm. Requires NumPy."""
from pathlib import Path
import ast,json,numpy as np
root=Path(__file__).resolve().parents[1]/'GodivaStudio/assets'
parts=json.loads((root/'machine.json').read_bytes())['parts']
def mesh(label):
    _,_,offset,n,k=next(p for p in parts if label in p[0])
    v=np.fromfile(root/'machine.bin','<f4',3*n,offset=offset).reshape(-1,3).astype(float)*100-[11,94.4,-101]
    t=np.fromfile(root/'machine.bin','<i4',k,offset=offset+24*n).reshape(-1,3)
    return v,t
def section(v,t,z):
    i,j=t.flatten(),np.roll(t,1,axis=1).flatten()
    ok=(v[i,2]>z)!=(v[j,2]>z)
    a,b=v[i[ok]],v[j[ok]]
    return (a+(b-a)*((z-a[:,2])/(b[:,2]-a[:,2]))[:,None])[:,:2].reshape(-1,2,2)
def rot(a):
    return np.array([[np.cos(a),np.sin(a)],[-np.sin(a),np.cos(a)]])
def cross(x,y):
    return x[...,0]*y[...,1]-x[...,1]*y[...,0]
def intersections(a,b):
    p=a[:,0,None,:]
    q=b[None,:,0,:]
    u=a[:,1,None,:]-p
    v=b[None,:,1,:]-q
    den=cross(u,v)
    den[abs(den)<1e-12]=np.nan
    r=cross(q-p,v)/den
    s=cross(q-p,u)/den
    i,j=np.where((r>=0)&(r<=1)&(s>=0)&(s<=1))
    return (p[i,0]+r[i,j,None]*u[i,0]),b[j]
source=(root.parent/'ToothMaterial.gd').read_text()
table=ast.literal_eval(source.split('const WIDTHS=')[1].split('const COVERAGE')[0])
travel=ast.literal_eval(source.split('const TRAVEL=')[1].splitlines()[0])
w,t=mesh('escape wheel')
for i,(label,step) in enumerate([('escape:fixed',.403394),('Loose dog',2.500537)]):
    d,f=mesh(label)
    if not i:
        gap=d[:,2].min()-w[np.linalg.norm(w[:,:2],axis=1)>10,2].max()
        print("rest gap",gap)
        assert abs(gap-.2)<.001
        d[:,:2]=(d[:,:2]+[11,12.9])@rot(.23)-[11,12.9]
        d[:,2]-=.8
    z=(max(w[:,2].min(),d[:,2].min())+min(w[:,2].max(),d[:,2].max()))/2
    overlap=min(1,d[:,2].max())-max(-1,d[:,2].min())
    assert abs(overlap-[.60,.97][i])<.0001
    print(label,"overlap",overlap)
    a=section(w,t,z)@rot(step*np.pi/22.5)
    b=section(d,f,z)
    pts,edge=intersections(a@rot(.0001*np.pi/22.5),b)
    tangent=edge[0,1]-edge[0,0]
    tangent/=np.linalg.norm(tangent)
    point=pts.mean(0)
    arm=abs(point@tangent)
    print("arm",arm,"ratio",arm*np.pi/22.5,"point",point)
    assert abs(arm*np.pi/22.5-[.19863,.57351][i])<.0001
    # Undo the contact pose and count pitches clockwise from bottom.
    x,y=point@rot(-step*np.pi/22.5)
    assert round(np.arctan2(-x,-y)*9/np.pi)==1
    normal=np.array([-tangent[1],tangent[0]])
    if normal@point<0:normal=-normal
    # Independent forward difference of distance into the dog plane.
    projected=(point@rot(.00001*np.pi/22.5)-point)@normal/.00001
    assert abs(projected-arm*np.pi/22.5)<.00001
    expected=[[.0095,.0474,.095,.1449,.2194,.2507],[.0171,.0857,.1194,.1429,.1895,.2083]]
    for h,width in zip([.001,.005,.01,.02,.04,.05],expected[i]):
        pts,_=intersections(a,b-h*normal)
        assert abs(np.ptp((pts-point)@tangent)-width)<.0002
    # Compare every replicated tooth at the actual pitch and BVH threshold.
    fits=json.loads((root.parent/'ToothFits.gd').read_text().split('CONTACTS=')[1])
    series=[]
    # Restrict the test to the active catch to avoid a full cross product.
    for tooth,fit in enumerate(fits):
        phase=tooth*np.pi/9+(fit[i]-fits[0][i])*np.pi/22.5
        face=a@rot(phase)
        face=face[np.min(np.linalg.norm(face-point,axis=2),axis=1)<1.]
        widths=[]
        for dx in travel[1:]:
            pts,_=intersections(face@rot(dx*np.pi/22.5),b)
            assert len(pts)==2
            widths.append(np.ptp((pts-point)@tangent))
        series.append(widths)
    assert np.max(abs(np.mean(series,axis=0)-table[i][1:]))<.000001
    assert np.ptp(series,axis=0).max()<.0003
    # Actual axial extent of contact shrinks near relieved edges.
    coverage=ast.literal_eval(source.split('const COVERAGE=')[1].split('static func')[0])
    for samples in [256,512]:
        spans=np.zeros(len(travel))
        for j in range(samples):
            plane=z+overlap*((j+.5)/samples-.5)
            aa=section(w,t,plane)@rot(step*np.pi/22.5)
            bb=section(d,f,plane)
            aa=aa[np.min(np.linalg.norm(aa-point,axis=2),axis=1)<1.]
            for k,dx in enumerate(travel[1:],1):
                pts,_=intersections(aa@rot(dx*np.pi/22.5),bb)
                if len(pts):
                    assert len(pts)==2
                    spans[k]+=np.ptp((pts-point)@tangent)/samples
        assert np.max(abs(spans[1:]/series[0]-coverage[i][1:]))<(.002 if samples==256 else .000051)
    print('mean',np.mean(series,axis=0).round(6),'range',np.ptp(series,axis=0).max())
print("CONTACT_SECTION_OK")
