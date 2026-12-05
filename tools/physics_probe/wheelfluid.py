"""Wheel-in-fluid model used to check the vehicle runs (development only).

A tire is a cylinder (radius r, width w) with two flat sidewalls (annulus from the hub
radius rh to r). The fluid is at rest. Every submerged surface element feels a drag
stress K * |u|^n against its full velocity u relative to the fluid (measured on the plate
probes: same stress for motion along the normal, in the surface plane and at 45 deg).
Moving up scales it by an anisotropy factor (see ANISO). Buoyancy is rho * g * the
submerged volume of the closed tire.

Coordinates: x forward, z up, origin at the wheel centre. The wheel moves forward at v,
its tread surface moves at vw (vw = v: rolling without slip; vw > v: wheelspin).
"""
import math

G = 9.81
ANISO = 'step'  # 'step': x(1 - a) when moving up at all; 'blend': x(1 - a * up fraction); 'vertical': only the vertical force


def aniso_factor(a, uz, u, mode=None):
    mode = mode or ANISO
    if uz <= 0 or u <= 0:
        return 1.0, 1.0
    if mode == 'step':
        return 1 - a, 1 - a
    if mode == 'blend':
        f = 1 - a * uz / u
        return f, f
    return 1.0, 1 - a  # vertical: horizontal force unchanged, vertical scaled


def seg_area(r, h):
    h = min(max(h, 0), 2 * r)
    d = r - h
    return r * r * math.acos(min(max(d / r, -1), 1)) - d * math.sqrt(max(2 * r * h - h * h, 0))


def element_force(p, x, z, v, vw, r, dA, mode=None):
    """Force (fx, fz) on a surface element at (x, z) of area dA."""
    ux, uz = v + vw / r * z, -vw / r * x
    u = math.hypot(ux, uz)
    if u <= 0:
        return 0.0, 0.0
    n = p['n']
    stress = p['K'] * (u ** n if n > 0 else 1)
    fh, fv = aniso_factor(p['a'], uz, u, mode)
    return -stress * dA * ux / u * fh, -stress * dA * uz / u * fv


def wheel_forces(p, s, v, vw, r, w, rh=None, sidewalls=True, steps=96, mode=None):
    """Drag (fx < 0 resists forward motion) and lift on a wheel sunk s below the surface.

    Returns fx (forward force; thrust > 0), fz (upward), buoyancy.
    """
    if s <= 0:
        return 0.0, 0.0, 0.0
    s = min(s, 2 * r)
    fx = fz = 0.0
    lim = math.acos(min(max(1 - s / r, -1), 1))
    dth = 2 * lim / steps
    for i in range(steps):
        th = -lim + (i + 0.5) * dth  # angle from the bottom, positive toward the front
        x, z = r * math.sin(th), -r * math.cos(th)
        ex, ez = element_force(p, x, z, v, vw, r, w * r * dth, mode)
        fx += ex
        fz += ez
    if sidewalls:
        rh = rh if rh is not None else 0.5 * r
        surface_z = -r + s
        nr, nt = 12, 48
        for i in range(nr):
            rr = rh + (r - rh) * (i + 0.5) / nr
            dr = (r - rh) / nr
            for j in range(nt):
                phi = 2 * math.pi * (j + 0.5) / nt
                x, z = rr * math.sin(phi), -rr * math.cos(phi)
                if z >= surface_z:
                    continue
                ex, ez = element_force(p, x, z, v, vw, r, 2 * rr * dr * 2 * math.pi / nt, mode)  # both sidewalls
                fx += ex
                fz += ez
    buoy = p['rho'] * G * w * seg_area(r, s)
    return fx, fz, buoy


def sink_for_load(p, load_n, v, vw, r, w, depth, **kw):
    """Sinkage where buoyancy + fluid lift carry load_n, capped at the hard ground."""
    def up(s):
        _, fz, b = wheel_forces(p, s, v, vw, r, w, **kw)
        return fz + b
    if depth <= 0:
        return 0.0, True
    if up(depth) < load_n:
        return depth, True
    lo, hi = 0.0, depth
    for _ in range(40):
        mid = (lo + hi) / 2
        if up(mid) >= load_n:
            hi = mid
        else:
            lo = mid
    return hi, False
