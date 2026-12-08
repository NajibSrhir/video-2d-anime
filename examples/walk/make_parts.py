# Example only: how the walk shot's part masks were cut (colour rules + polygons after GrabCut). It reads the
# film's key art and whole-figure masks, which are not shipped with the skill, so it does not run here as is.
import cv2,numpy as np
import tempfile; S=tempfile.gettempdir(); M='shots/b2r/masks/'
img=cv2.imread('ref/gen/b2.png'); H,W=img.shape[:2]
rd=lambda n: cv2.imread(M+n+'.png',0)>127
def poly(pts):
    t=np.zeros((H,W),np.uint8); cv2.fillPoly(t,[np.array(pts,np.int32)],1); return t>0
lft,ctr,rgt=rd('left2'),rd('centre2'),rd('right2')
hsv=cv2.cvtColor(img,cv2.COLOR_BGR2HSV).astype(int); b,g,r=[img[...,i].astype(int) for i in range(3)]
# heads
def big(m):
    n,lab,st,_=cv2.connectedComponentsWithStats(m.astype(np.uint8)); return lab==1+np.argmax(st[1:,cv2.CC_STAT_AREA])
def fillc(m): return cv2.drawContours(np.zeros((H,W),np.uint8),cv2.findContours(m.astype(np.uint8),cv2.RETR_EXTERNAL,cv2.CHAIN_APPROX_NONE)[0],-1,1,-1)>0
def inkgrow(m,reg,n=3):
    dk=hsv[...,2]<95
    for _ in range(n): m=m|((cv2.dilate(m.astype(np.uint8),np.ones((3,3),np.uint8))>0)&dk&reg)
    return m
# bits of foliage inside the whole-figure mask, between skirt, hand and bag handles: they stay background
fol=poly([(585,540),(700,540),(700,662),(585,662)])&(g>r-12)&(hsv[...,2]>70)&(b<g-20)
lft=lft&~fol
npoly=poly([(415,155),(618,155),(618,286),(570,294),(560,300),(526,300),(512,296),(480,296),(452,292),(436,272),(425,250)])&lft
nh=npoly&(r>b+22)
nh=fillc(big(cv2.morphologyEx(nh.astype(np.uint8),cv2.MORPH_CLOSE,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(7,7)))>0))
nh=inkgrow(nh,npoly,3)
yh=poly([(885,100),(1035,100),(1028,150),(1022,172),(1016,195),(1014,212),(1003,226),(985,237),(962,243),(940,237),(922,227),(908,215),(905,190),(900,172),(890,150)])&ctr
mpoly=poly([(1320,85),(1505,85),(1505,200),(1462,205),(1458,218),(1452,232),(1446,243),(1444,256),(1396,256),(1394,243),(1384,232),(1377,216),(1372,205),(1320,200)])&rgt
sky=(r>180)&(b<112)&(g<185)
skin=(r>200)&(b>115)&(g>150)
mh=mpoly&~sky&((np.indices((H,W))[0]<238)|skin)
mh=big(cv2.morphologyEx(mh.astype(np.uint8),cv2.MORPH_OPEN,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(3,3)))>0)
mh=fillc(inkgrow(mh,mpoly&~sky,2))&mpoly
rgt=rgt&~(mpoly&~mh&(np.indices((H,W))[0]<205))
# right: collar (navy) must not be in head: drop navy-blue non-dark... keep polygon only
# left pointing arm
na=poly([(330,175),(425,175),(436,262),(486,292),(510,298),(497,340),(481,390),(455,374),(370,302),(330,285)])&lft&~nh
# left bag arm + bags
armp=poly([(588,322),(606,312),(622,330),(634,372),(652,440),(672,548),(684,578),(684,596),(640,600),(636,580),(620,552),(606,500),(596,448),(584,400),(580,345)])&lft
reg=poly([(630,585),(700,585),(775,640),(775,835),(580,835),(580,700),(620,640)])&lft
warm=(r>b+18)|(hsv[...,2]>150)            # bags, handles, hand: not navy
bag=reg&warm&~fol
dark=hsv[...,2]<95
bag=cv2.morphologyEx(bag.astype(np.uint8),cv2.MORPH_CLOSE,cv2.getStructuringElement(cv2.MORPH_ELLIPSE,(9,9)))>0
for _ in range(4): bag|=(cv2.dilate(bag.astype(np.uint8),np.ones((3,3),np.uint8))>0)&dark&reg
bag&=reg
nb=armp|bag
n,lab,st,_=cv2.connectedComponentsWithStats(nb.astype(np.uint8)); nb=lab==1+np.argmax(st[1:,cv2.CC_STAT_AREA])
nb=fillc(nb)&~fol
nb&=lft
nlegs=rd('nob_legB')|rd('nob_legF')
nbody=lft&~nlegs&~nh&~na&~nb; nbody[700:]=False
ybody=ctr&~rd('centre_legB')&~rd('centre_legF')&~yh
mbody=rgt&~rd('meg_legB')&~rd('meg_legF')&~mh
out=dict(n_head=nh,y_head=yh,m_head=mh,n_arm=na,n_bag=nb,n_body=nbody,y_body=ybody,m_body=mbody,ny_heads=nh|yh)
for k,v in out.items(): cv2.imwrite(M+k+'.png',v.astype(np.uint8)*255); print(k,int(v.sum()))
ov=img.astype(np.float32)*0.55
cols=dict(n_head=(0,0,255),y_head=(0,0,255),m_head=(0,0,255),n_arm=(0,255,0),n_bag=(0,255,255),n_body=(255,0,255),y_body=(255,0,255),m_body=(255,0,255))
for k,c in cols.items(): ov[out[k]]=0.6*img[out[k]]+0.4*np.array(c)
ov=ov.astype(np.uint8)
def tile(x,y,w,h,sc,name):
    t=cv2.resize(ov[y:y+h,x:x+w],None,fx=sc,fy=sc,interpolation=cv2.INTER_CUBIC)
    for gx in range((x//20+1)*20,x+w,20):
        cv2.line(t,((gx-x)*sc,0),((gx-x)*sc,t.shape[0]),(255,255,0) if gx%100==0 else (110,110,0),1)
        if gx%40==0: cv2.putText(t,str(gx),((gx-x)*sc+2,12),0,0.4,(255,255,255),1)
    for gy in range((y//20+1)*20,y+h,20):
        cv2.line(t,(0,(gy-y)*sc),(t.shape[1],(gy-y)*sc),(255,255,0) if gy%100==0 else (110,110,0),1)
        if gy%40==0: cv2.putText(t,str(gy),(2,(gy-y)*sc-2),0,0.4,(255,255,255),1)
    cv2.imwrite(S+'/'+name,t,[cv2.IMWRITE_JPEG_QUALITY,85])
tile(320,150,330,260,4,'o_n1.jpg'); tile(560,300,230,540,2,'o_n2.jpg'); tile(860,90,200,180,5,'o_y.jpg'); tile(1310,80,210,190,5,'o_m.jpg')

# afterwards: n_bag = largest component, opened 3x3; fill.png = shadow | centre_legB | meg_legB (areas the background must be filled under)
