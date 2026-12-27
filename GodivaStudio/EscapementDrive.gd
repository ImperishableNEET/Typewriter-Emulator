extends RefCounted
## Local coordinate in mm, positive in the writing direction. Forces in N.
## Mass, preload and sliding resistance match build_carriage_motor.py.
const MASS=.90
const DRAG=.65
const STEP=5e-6
const Fits=preload("res://ToothFits.gd")
# Effective mesh compliance in rack coordinates. Fitted, not steel properties.
const STIFFNESS=40000. # N/mm
const DAMPING=2.*.62*sqrt(MASS*STIFFNESS/1000.)
# Optional rack-force curves for isolated study specimens only.
var curves=[]
func elastic(i:int,x:float)->float:
	if curves.is_empty():return STIFFNESS*x
	var c=curves[i]
	var j=clampi(c.x.bsearch(x),1,c.x.size()-1)
	return lerpf(c.f[j-1],c.f[j],inverse_lerp(c.x[j-1],c.x[j],x))

func equilibrium(i:int,f:float)->float:
	if curves.is_empty():return f/STIFFNESS
	var c=curves[i]
	var j=clampi(c.f.bsearch(f),1,c.f.size()-1)
	return lerpf(c.x[j-1],c.x[j],inverse_lerp(c.f[j-1],c.f[j],f))

func reaction(x:float,v:float)->float:
	if x<=0.:return 0.
	var f=elastic(contact_index,x)
	# Hold damping ratio fixed using secant stiffness for the comparison.
	var damping=DAMPING if curves.is_empty() else 1.24*sqrt(MASS*f/(1000.*x))
	return maxf(0.,f+damping*v)

var loss=[0.,0.]
# First incident velocity in mm/s, before the fitted dashpot acts.
var incident=[0.,0.]
func impact_mj(i:int)->float:
	return .0005*MASS*incident[i]*incident[i]

var max_load=[0.,0.]
var work=[0.,0.]
var tooth=0
var compression=0.
var peak=[0.,0.]
var impact_time=[-1.,-1.]
var rebound=[0.,0.]
var seated=false
var second=false
var contact_index=0
# Optional bench fault. Delay measured from transfer release, in seconds.
var catch_delay=0.
var released_at=0.
var missed_teeth=0
var first_arrival=-1.

func threshold(index:int)->float:
	return (FIRST if index==0 else PITCH*(1+missed_teeth))+Fits.CONTACTS[(tooth+missed_teeth)%18][index]+loss[index]

func done()->bool:
	return second and seated

const FIRST=.4
const PITCH=2.5
const PLAY=.30
var pull=5.2
var return_scale=1.
var rack=0.
var wheel=0.
var speed=0.
var lock_force=0.
var dog_depth=0.
var dog_rate=0.
var recovering=false
var remainder=0.
var elapsed=0.

func tick(dt:float,reverse_force:=0.,auto_release:=false):
	remainder+=dt
	while remainder>=STEP-1.e-10:
		remainder-=STEP
		if auto_release and elapsed>=.020-1.e-9 and seated:
			recovering=true
		elapsed+=STEP
		# Fitted, damped torsional return. Normalize the .22 rad throw to one.
		# A zero return spring leaves the transfer catch engaged.
		if recovering:
			dog_rate+=STEP*(return_scale*(12000.+36000.*dog_depth)-260.*dog_rate)
			dog_depth=maxf(0.,dog_depth-STEP*dog_rate)
			if dog_depth==0.:dog_rate=0.
		if recovering and not second and dog_depth<.94:
			second=true
			released_at=elapsed
			contact_index=1
			seated=false
			compression=0.
		var limit=threshold(contact_index)
		if second and rack>=limit and impact_time[1]<0.:
			if first_arrival<0.:first_arrival=elapsed-released_at
			if elapsed-released_at<catch_delay:
				missed_teeth+=1
				limit=threshold(1)
		var nominal=(PITCH*(1+missed_teeth) if second else FIRST)+loss[contact_index]
		var force=pull-reverse_force
		if seated and force>=0. and rack==wheel:
			lock_force=maxf(0.,force-DRAG)
			compression=equilibrium(contact_index,lock_force)
			continue
		# On deliberate reversal the dog retains the pinion while the rack
		# traverses the dead band. A freely rebounding tooth is not latched.
		if seated and (force<0. or rack<wheel):
			speed=move_toward(speed+STEP*force*1000./MASS,0.,STEP*DRAG*1000./MASS)
			rack=clampf(rack+STEP*speed,wheel-PLAY,wheel)
			compression=0.
			lock_force=0.
			if rack==wheel-PLAY or rack==wheel:
				speed=0.
				lock_force=maxf(0.,absf(force)-DRAG)
			continue
		# Unilateral Kelvin-Voigt contact. Never pull the tooth across a gap.
		compression=maxf(0.,rack-limit)
		lock_force=0.
		# Locate first contact inside a step. Full-step dashpot overshoot
		# otherwise makes peak stress depend on the arbitrary frame phase.
		var crossing=limit-rack
		var incoming=speed
		if compression>0.:
			if impact_time[contact_index]<0.:impact_time[contact_index]=elapsed
			peak[contact_index]=maxf(peak[contact_index],compression)
			lock_force=reaction(compression,speed)
			max_load[contact_index]=maxf(max_load[contact_index],lock_force)
		speed=move_toward(speed+STEP*(force-lock_force)*1000./MASS,0.,STEP*DRAG*1000./MASS)
		rack+=STEP*speed
		if compression>0.:
			var end_load=reaction(rack-limit,speed)
			work[contact_index]+=.5*(lock_force*absf(incoming)+end_load*absf(speed))*STEP
		if crossing>=0. and rack>limit and (not second or elapsed-released_at>=catch_delay):
			var fraction=crossing/(rack-limit+crossing)
			var duration=(1.-fraction)*STEP
			var hit_speed=lerpf(incoming,speed,fraction)
			var initial_load=DAMPING*hit_speed if curves.is_empty() else reaction(.5*duration*hit_speed,hit_speed)
			max_load[contact_index]=maxf(max_load[contact_index],initial_load)
			speed-=duration*initial_load*1000./MASS
			rack=limit+duration*(hit_speed+speed)*.5
			work[contact_index]+=initial_load*(rack-limit)
			if impact_time[contact_index]<0.:
				impact_time[contact_index]=elapsed-duration
				incident[contact_index]=hit_speed
		wheel=rack
		if impact_time[contact_index]>=0.:
			rebound[contact_index]=maxf(rebound[contact_index],limit-rack)
			if absf(speed)<.015 and absf(force-elastic(contact_index,compression))<=DRAG+.05:
				# Restore the loaded pitch datum after the transient.
				seated=true
				rack=nominal
				wheel=nominal
				speed=0.
				lock_force=maxf(0.,force-DRAG)
				compression=equilibrium(contact_index,lock_force)
		if not recovering:dog_depth=clampf(wheel/(FIRST+loss[0]),0.,1.)

func cycle(dt:float):
	# The input remains depressed for 20 ms. Slow drives must also reach the catch.
	tick(dt,0.,true)

func pose()->float:
	if impact_time[contact_index]>=0.:return 0. if second else 1.
	# Keep the rendered catches on the clearance-tested path while the
	# spring stop runs ahead of the rack.
	return clampf((PITCH+loss[1]-wheel)/(PITCH+loss[1]-FIRST-loss[0]) if second else wheel/(FIRST+loss[0]),0.,1.)
