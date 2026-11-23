import json, itertools, os
U = r"C:\Users\pooper\AppData\Local\BeamNG\BeamNG.drive\current\vehicles"
def build(name, sides, plateW=1.0, plateZ=(0.05, 0.35), dragCoef=100):
    nodes = {"b1": (-0.5,-0.5,0), "b2": (0.5,-0.5,0), "b3": (0.5,0.5,0), "b4": (-0.5,0.5,0),
             "t1": (-0.5,-0.5,0.4), "t2": (0.5,-0.5,0.4), "t3": (0.5,0.5,0.4), "t4": (-0.5,0.5,0.4),
             "p1": (0,-plateW/2,plateZ[0]), "p2": (0,plateW/2,plateZ[0]), "p3": (0,plateW/2,plateZ[1]), "p4": (0,-plateW/2,plateZ[1])}
    # p1->p2->p3: (0,1,0)x(0,0,1)... normal of (p2-p1)x(p3-p1) = (0,W,0)x(0,W,h) = (W*h,0,0) -> +x
    front = [["p1","p2","p3"],["p1","p3","p4"]]
    back = [["p1","p3","p2"],["p1","p4","p3"]]
    tris = (front if 'f' in sides else []) + (back if 'b' in sides else [])
    part = {"information": {"authors": "Groundmodel Studio physics test", "name": name}, "slotType": "main",
      "refNodes": [["ref:","back:","left:","up:"],["b1","b4","b2","t1"]],
      "nodes": [["id","posX","posY","posZ"], {"nodeWeight":10,"frictionCoef":1,"slidingFrictionCoef":1,"collision":True,"selfCollision":False,"group":""}] + [[k,*v] for k,v in nodes.items()],
      "beams": [["id1:","id2:"],{"beamType":"|NORMAL","beamSpring":3000000,"beamDamp":300,"beamDeform":"FLT_MAX","beamStrength":"FLT_MAX"}] + [[a,b] for a,b in itertools.combinations(nodes.keys(),2)],
      "triangles": [["id1:","id2:","id3:"],{"triangleType":"NONCOLLIDABLE","dragCoef":dragCoef,"liftCoef":100}] + tris}
    d = os.path.join(U, name); os.makedirs(d, exist_ok=True)
    json.dump({name: part}, open(os.path.join(d, name + ".jbeam"), "w"), indent=1)
    json.dump({"Name": name, "Type": "Prop"}, open(os.path.join(d, "info.json"), "w"))
build("gms_fin1", "f")
build("gms_fin2", "fb")
print("ok")
