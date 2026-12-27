extends RefCounted
## Session-only material experiment. Units N, mm, MPa. See Handoff/materials.md.
const Drive=preload("res://EscapementDrive.gd")
const RATIO=13.*TAU/18./2.5
const LENGTH=2.7
const WIDTH=2.
const ROOT=2.9
const MODULUS=200000.
# Midsections of the exported catches, Handoff/contact_section.py.
# Axial overlap, normal travel per rack mm and projected footprint spans.
const OVERLAP=[.60,.97]
const NORMAL=[.19863,.57351]
const DEPTH=[0.,.001,.005,.010,.020,.040,.050]
const SPAN=[[0.,.0095,.0474,.095,.1449,.2194,.2507],
	[0.,.0171,.0857,.1194,.1429,.1895,.2083]]

static func area(i:int,depth:float)->float:
	for j in range(1,DEPTH.size()):
		if depth<=DEPTH[j]:
			return OVERLAP[i]*lerpf(SPAN[i][j-1],SPAN[i][j],inverse_lerp(DEPTH[j-1],DEPTH[j],maxf(0.,depth)))
	return OVERLAP[i]*SPAN[i].back()

# Measured projected widths along the rotating path, averaged over 18 teeth.
# Separate from the normal-offset wear envelope above.
const TRAVEL=[0.,.001,.002,.004,.006,.008,.010,.012,.016,.020,.025,.030,.040,.050,.060,.080,.100,.120,.150,.200]
const WIDTHS=[[0.,.001916,.003795,.007541,.011268,.014976,.018667,.022339,.029630,.036849,.045775,.054591,.071903,.088796,.105281,.122336,.138239,.153774,.176388,.208365],
	[0.,.009905,.019778,.039593,.059502,.079507,.097411,.103284,.114996,.122979,.129758,.136529,.150049,.162097,.171665,.186662,.196138,.194499,.185970,.156133]]

# Representative axial section integral / full rectangular overlap.
const COVERAGE=[[.7585,.7585,.7591,.7597,.7604,.7611,.7617,.7624,.7638,.7651,.7668,.7684,.7717,.7749,.7781,.7868,.794,.7988,.8033,.808],
	[.8984,.8984,.8998,.9023,.905,.9077,.9106,.9151,.9234,.9322,.9435,.9534,.9629,.9676,.972,.9782,.9807,.9791,.9764,.9625]]

static func patch_length(i:int,x:float)->float:
	for j in range(1,TRAVEL.size()):
		if x<=TRAVEL[j]:
			return OVERLAP[i]*lerpf(COVERAGE[i][j-1],COVERAGE[i][j],inverse_lerp(TRAVEL[j-1],TRAVEL[j],x))
	return 0.

static func footprint(i:int,x:float)->float:
	if x<=0. or x>TRAVEL.back():return 0.
	for j in range(1,TRAVEL.size()):
		if x<=TRAVEL[j]:
			return patch_length(i,x)*lerpf(WIDTHS[i][j-1],WIDTHS[i][j],inverse_lerp(TRAVEL[j-1],TRAVEL[j],x))
	return 0.

static func elastic_normal(d,i:int)->float:
	# Only the elastic reaction at this closure. The whole-train dashpot
	# peaks at zero area and cannot provide a local stress history.
	return d.elastic(i,d.peak[i])/NORMAL[i]

static func pressure(d,i:int)->float:
	var patch=footprint(i,d.peak[i])
	return elastic_normal(d,i)/patch if patch>0. else 0.

# Johnson, Contact Mechanics (3.56–57). Equal-area elliptical punch,
# preserving aspect ratio. Both surfaces assumed isotropic steel.
const NU=.30
const REDUCED=MODULUS/(2.*(1.-NU*NU))
static func patch_rate(length:float,width:float)->float:
	if width<=0. or length<=0.:return 0.
	# K(e) = pi / (2 AGM(1,b/a)).
	var a=length/sqrt(PI)
	var b=width/sqrt(PI)
	for j in 7:
		var next=.5*(a+b)
		b=sqrt(a*b)
		a=next
	return 2.*REDUCED*a

static func profile_curves(substeps:=8)->Array:
	var tables=[]
	for i in 2:
		var x=PackedFloat64Array([0.])
		var f=PackedFloat64Array([0.])
		for j in range(1,TRAVEL.size()):
			var step=(TRAVEL[j]-TRAVEL[j-1])/substeps
			for k in substeps:
				var mid=TRAVEL[j-1]+(k+.5)*step
				var length=patch_length(i,mid)
				var width=footprint(i,mid)/length
				var rate=patch_rate(length,width)*NORMAL[i]*NORMAL[i]
				x.append(TRAVEL[j-1]+(k+1)*step)
				f.append(f[-1]+rate*step)
		tables.append({"x":x,"f":f})
	return tables

var slip=.1
const K=.0001
const LIMIT=.05
var strength=600.
var hardness=3000.
var tracks=[[],[]]
var wear=[]
var set_mm=[]
var hits=[]
var highest=[]
var beyond=[]

func _init():
	reset()

func reset():
	for data in [tracks[0],tracks[1],wear,set_mm,hits,highest,beyond]:
		data.resize(18)
		data.fill(0)

func configure(d,first:int):
	d.tooth=posmod(first-1,18)
	for i in 2:
		d.loss[i]=tracks[i][first]/NORMAL[i]+set_mm[first]/RATIO

func stress(force:float,_n:int)->float:
	return 6.*force*LENGTH/(RATIO*WIDTH*pow(ROOT,2))

func residual(sigma:float,h:float)->float:
	# Unload a rectangular cantilever. Integrate residual curvature with
	# the unit-load moment arm. Do not extrapolate past a plastic hinge.
	var ratio=sigma/strength
	if ratio<=1. or ratio>=1.5:return 0.
	# Exact integral of u*(1/sqrt(3-2*r*u)-r*u), u=1/r..1.
	# Factoring the cubic zero avoids cancellation near first yield.
	var x=sqrt(3.-2.*ratio)
	var integral=pow(1.-x,3)*(13.+3.*x-3.*x*x-x*x*x)/(24.*ratio*ratio)
	return integral*LENGTH*LENGTH*2.*strength/(MODULUS*h)

func apply(d,count:int):
	# Both dogs meet the same incoming tooth, on separate axial tracks.
	var n=(d.tooth+1)%18
	if count<=0 or beyond[n] or d.missed_teeth>0:return
	var peak=maxf(d.max_load[0],d.max_load[1])
	if peak<=0.:return
	var sigma=stress(peak,n)
	highest[n]=maxf(highest[n],sigma)
	if sigma>=1.5*strength:
		beyond[n]=1
		return
	var bend=maxf(set_mm[n],residual(sigma,ROOT))
	var next=[]
	for i in 2:
		# Spread volume over the 50 um study envelope, not the
		# instantaneous pressure patch. slip remains an assumed fraction.
		var volume=K*slip*sqrt(RATIO*RATIO-NORMAL[i]*NORMAL[i])*d.work[i]*count/(NORMAL[i]*hardness)
		var depth=tracks[i][n]+volume/area(i,LIMIT)
		if depth+bend>LIMIT:
			beyond[n]=2
			return
		next.append(depth)
	hits[n]+=count
	for i in 2:tracks[i][n]=next[i]
	wear[n]=maxf(next[0],next[1])
	set_mm[n]=bend
