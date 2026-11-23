import json, itertools, os, sys
U = r"C:\Users\pooper\AppData\Local\BeamNG\BeamNG.drive\current"
L, W, H = 1.0, 1.0, float(os.environ.get("PROBE_H", "0.5"))
nodes = {
 "b1": (-L/2,-W/2,0), "b2": (L/2,-W/2,0), "b3": (L/2,W/2,0), "b4": (-L/2,W/2,0),
 "t1": (-L/2,-W/2,H), "t2": (L/2,-W/2,H), "t3": (L/2,W/2,H), "t4": (-L/2,W/2,H),
}
faces = [("b1","b2","b3","b4"),("t1","t2","t3","t4"),("b1","b2","t2","t1"),("b2","b3","t3","t2"),("b3","b4","t4","t3"),("b4","b1","t1","t4")]
def sub(a,b): return [a[i]-b[i] for i in range(3)]
def cross(a,b): return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
def dot(a,b): return sum(a[i]*b[i] for i in range(3))
center = (0,0,H/2)
def tri(a,b,c):
    n = cross(sub(nodes[b],nodes[a]), sub(nodes[c],nodes[a]))
    fc = [(nodes[a][i]+nodes[b][i]+nodes[c][i])/3 for i in range(3)]
    return [a,b,c] if dot(n, sub(fc,center)) > 0 else [a,c,b]
def build(name, triangles, extra={}):
    part = {
      "information": {"authors": "Groundmodel Studio physics test", "name": name},
      "slotType": "main",
      "refNodes": [["ref:","back:","left:","up:"],["b1","b4","b2","t1"]],
      "nodes": [["id","posX","posY","posZ"],
                {"nodeWeight":10,"frictionCoef":1,"slidingFrictionCoef":1,"collision":True,"selfCollision":False,"group":"", **extra}] +
               [[k,*v] for k,v in nodes.items()],
      "beams": [["id1:","id2:"],{"beamType":"|NORMAL","beamSpring":3000000,"beamDamp":300,"beamDeform":"FLT_MAX","beamStrength":"FLT_MAX"}] +
               [[a,b] for a,b in itertools.combinations(nodes.keys(),2)],
    }
    if triangles:
        part["triangles"] = [["id1:","id2:","id3:"],{"triangleType":"NONCOLLIDABLE","dragCoef":100,"liftCoef":100}]
        for f in faces:
            part["triangles"].append(tri(f[0],f[1],f[2])); part["triangles"].append(tri(f[0],f[2],f[3]))
    d = os.path.join(U,"vehicles",name); os.makedirs(d, exist_ok=True)
    json.dump({name: part}, open(os.path.join(d, name + ".jbeam"),"w"), indent=1)
    json.dump({"Name": name, "Type": "Prop", "Author": "Groundmodel Studio test"}, open(os.path.join(d,"info.json"),"w"))
import sys as _s
for spec in _s.argv[1:]:
    name, hasTri, extra = spec.split(":", 2)
    build(name, hasTri == "1", json.loads(extra) if extra else {})
print("ok")
