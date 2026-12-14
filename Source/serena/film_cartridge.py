"""Serena's replaceable high-yield film cartridge, in carrier coordinates."""
def build_film_cartridge():
    plastic = mat("Warm grey film cartridge",(.48,.43,.35),.03,.43)
    ink = mat("Dark winding arrows",(.018,.014,.011))
    shell_outline = [(-4.72,-1.46),(4.72,-1.46),(4.76,.96),(4.48,2.02),
                     (3.86,2.67),(2.85,2.97),(1.89,2.94),(1.20,2.68),
                     (.64,2.35),(0,2.23),(-.64,2.35),(-1.20,2.68),
                     (-1.89,2.94),(-2.85,2.97),(-3.86,2.67),(-4.48,2.02),(-4.76,.96)]
    def prism(name,path,low,high,material):
        n=len(path)
        faces=[tuple(reversed(range(n))),tuple(range(n,2*n))]
        faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
        return mesh(name,[(x,y,z) for z in (low,high) for x,y in path],faces,material)
    def arc(cx,cy,inner,outer,start,stop,samples=18):
        angles=[radians(start+(stop-start)*i/samples) for i in range(samples+1)]
        return [(cx+r*cos(a),cy+r*sin(a)) for r,seq in
                ((outer,angles),(inner,reversed(angles))) for a in seq]
    base=prism("Ribbon cassette body",shell_outline,10.91,12.12,plastic)
    mounted(base,cassette)
    top=prism("Ribbon cassette top",shell_outline,12.12,12.40,plastic)
    for cx,windows in [(-2.74,[(50,132),(212,306)]),(2.74,[(-49,49),(61,129),(225,309)])]:
        mounted(shaft("Cassette spool window film pack",(cx,.70,12.14),1.86,.13,keys,'Z'),cassette)
        for start,stop in windows:
            trim(top,prism("Window punch",arc(cx,.70,1.27,1.81,start,stop),12.04,12.58,None),"Open spool window")
        trim(top,shaft("Arbor punch",(cx,.70,12.30),.56,.65,None,'Z'),"Arbor opening")
    trim(top,box("Adjustment slot punch",(-1.94,.70,12.31),(1.55,.21,.70),None,0),"Supply hub slot")
    mounted(top,cassette)
    mounted(shaft("Ribbon cassette supply arbor",(-2.74,.70,12.36),.30,.22,steel,'Z'),cassette)
    wind=joint("SerenaRibbonWindHub",(2.74,.70,12.49),cassette)
    mounted(shaft("Ribbon take-up hub",(2.74,.70,12.43),.34,.37,orange,'Z',18),wind)
    mounted(shaft("Ribbon take-up socket",(2.74,.70,12.622),.15,.014,keys,'Z'),wind)
    for a in (42,222):
        # Counterclockwise arrows printed on the short spokes around the arbor.
        path=arc(2.74,.7,.79,.88,a,a+45)
        mounted(prism("Ribbon cassette winding arrow",path,12.403,12.413,ink),cassette)
        theta=radians(a+45)
        end=Vector((2.74+.84*cos(theta),.70+.84*sin(theta)))
        along=Vector((-sin(theta),cos(theta)))
        across=Vector((cos(theta),sin(theta)))
        head=[end+.18*along,end+.15*across-.03*along,end-.15*across-.03*along]
        mounted(prism("Ribbon cassette arrowhead",head,12.403,12.413,ink),cassette)
    mounted(box("Ribbon cassette label field",(0,-.86,12.407),(1.66,.91,.018),plastic,.05),cassette)
    for label,y,size in (("IBM",-.56,.27),("High Yield",-.78,.16),
                         ("Correctable Film",-1.00,.15),("Ribbon",-1.17,.15)):
        mounted(legend(label,(0,y,12.423),size,ink),cassette)

build_film_cartridge()
