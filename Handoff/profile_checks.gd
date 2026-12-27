extends SceneTree
const Mat=preload("res://ToothMaterial.gd")
func _initialize():
	var m=Mat.new()
	assert(is_equal_approx(Mat.patch_rate(sqrt(PI),sqrt(PI)),2.*Mat.REDUCED))
	var prev=[]
	for resolution in [8,32]:
		var d=Mat.Drive.new()
		d.curves=Mat.profile_curves(resolution)
		d.cycle(.15)
		print(resolution," ",d.done()," ",d.peak," ",d.max_load," ",d.impact_time," ",d.rebound)
		assert(d.done())
		for i in 2:
			var x=d.peak[i]
			var f=d.elastic(i,x)
			print("k ",f/x," pressure ",m.pressure(d,i))
			assert(x>0. and x<Mat.TRAVEL.back() and is_equal_approx(x,d.equilibrium(i,f)))
			if resolution==8:prev.append(x)
			else:assert(absf(prev[i]/x-1.)<.01)
	var curves=Mat.profile_curves()
	for i in 2:
		assert(Mat.patch_length(i,.005)<Mat.OVERLAP[i])
		for j in range(1,curves[i].f.size()):
			assert(curves[i].f[j]>curves[i].f[j-1])
	for tooth in 18:
		var d=Mat.Drive.new()
		m.configure(d,tooth)
		d.curves=curves
		d.cycle(.1)
		assert(d.done() and is_equal_approx(d.rack,2.5))
		for i in 2:
			assert(m.pressure(d,i)>m.hardness)
			assert(d.peak[i]<Mat.TRAVEL.back())
		var split=Mat.Drive.new()
		m.configure(split,tooth)
		split.curves=curves
		for frame in 12:split.cycle(1./120.)
		assert(split.peak==d.peak and split.done())
	assert(Mat.Drive.new().curves.is_empty())
	print("PROFILE_OK")
	quit()
