import json, glob, os, sys, statistics as st
D = r"C:\Users\pooper\AppData\Local\BeamNG\BeamNG.drive\current\temp\gms_probe"
g = 9.81
pat = sys.argv[1]
rows = []
for f in sorted(glob.glob(os.path.join(D, pat + '.json'))):
    d = json.load(open(f)); s = d['samples']; o = d['opts']; m = d['mass']
    t0 = o.get('accelT', 0.5)
    w = [r for r in s if r[0] > t0]
    if not w: print(os.path.basename(f), 'no samples'); continue
    F = [r[1] for r in w]; v = [r[2] for r in w]
    zmin = st.mean(r[4] for r in w); z = st.mean(r[3] for r in w)
    rows.append((o['vTarget'], st.mean(v), st.mean(F)/(m*g), st.pstdev(F)/(m*g), st.mean(F), z, zmin, os.path.basename(f)))
for r in rows: print(f"{r[7]:28s} vT={r[0]:6.2f} v={r[1]:7.3f} mu={r[2]:7.4f} sd={r[3]:6.3f} F={r[4]:9.2f} z={r[5]:.4f} zmin={r[6]:.4f}")
