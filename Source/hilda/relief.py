"""Rebuild Hilda's relief mask from the original ink atlas. Run from repo root."""
from pathlib import Path
import json
import numpy as np
from PIL import Image
p=Path('GodivaStudio/machines/hilda')
m=json.loads((p/'manifest.json').read_text(encoding='utf8'))
a=np.asarray(Image.open(p/'strikes.png'))[:,:,3]
from scipy.ndimage import label
from scipy.ndimage import binary_fill_holes
def islands(mask,keep):
 l,n=label(mask)
 return np.isin(l,np.argsort(np.bincount(l.ravel())[1:])[::-1][:keep]+1)
def candidate(ch,alpha,keep,cut):
 b=islands(alpha>=cut,keep)
 holes=binary_fill_holes(b)&~b
 l,n=label(holes)
 b |= holes & (np.bincount(l.ravel())[l]<6)
 # Avoid edges shared only at a corner. Prefer the stronger faint pixel.
 while True:
  u,v,w,z=b[:-1,:-1],b[1:,:-1],b[:-1,1:],b[1:,1:]
  corners=np.argwhere((u==z)&(v==w)&(u!=v))
  if not len(corners):break
  y,x=corners[0]
  tile=b[y:y+2,x:x+2]
  tile[np.unravel_index(np.argmax(np.where(tile,-1,alpha[y:y+2,x:x+2].astype(int))),tile.shape)]=True
 return b
def die(ch,alpha):
 keep=3 if ch=='%' else 2 if ch in 'ij;="!:?' else 1
 expected=2 if ch in 'Bg8%&' else 1 if ch in 'abdeopqADOPQR690@' else None
 best=None
 for cut in range(77,1,-1):
  b=candidate(ch,alpha,keep,cut)
  if expected is None:
   if np.count_nonzero((alpha>=77)&~b)<=3 or cut==2:return b
   continue
  score=np.count_nonzero((alpha>=77)&~b)*10+np.count_nonzero(b&(alpha<77))
  if expected is not None:
   score+=abs(label(binary_fill_holes(b)&~b)[1]-expected)*400
  if best is None or score<best[0]:best=(score,b)
 return best[1]
relief=np.zeros_like(a)
for ch,(x,y,*_) in m['chars'].items():
 relief[y:y+52,x:x+32]=die(ch,a[y:y+52,x:x+32])*255
image=Image.new('RGBA',a.shape[::-1],'white')
image.putalpha(Image.fromarray(relief))
image.save(p/'relief.png')
