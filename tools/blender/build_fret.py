"""Objets de fret du niveau 1 (aéroport de fret), construits par code, exportés en .glb sans textures
(les matériaux sont posés dans Godot par nom : peinture, acier, bois, joint, alu, bache, toile, sangle…).

blender -b --factory-startup -P tools/blender/build_fret.py [-- nom1 nom2 …]
→ assets/decor/models/<nom>/<nom>.glb

Objets : conteneur_20 (Caisse + PorteG + PorteD, pivots aux charnières), uld_ake (conteneur aérien LD3),
palette_euro, rayonnage, barriere, big_bag, sac_postal, filet_fret, telephone_bureau, tasse, cendrier,
tampon, ecran_crt, clavier, chariot_colis.
Axes Blender : X largeur, Y longueur (Godot -Z), Z hauteur. Origine au sol, centrée.
"""
import bpy, bmesh, sys, os, math, random
from mathutils import Vector, Matrix, noise

RACINE = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SORTIE = os.path.join(RACINE, "assets", "decor", "models")


# ------------------------------------------------------------------ outils

class Obj:
    """Objet en construction : un bmesh, une liste de matériaux (noms)."""

    def __init__(self, nom, mats):
        self.nom = nom
        self.mats = list(mats)
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.new("UVMap")

    def mi(self, mat):
        return self.mats.index(mat)

    def _marquer(self, geom_avant, mat):
        k = self.mi(mat)
        for f in self.bm.faces:
            if f.index == -1:
                f.material_index = k
                f.index = 0

    def _prep(self):
        for f in self.bm.faces:
            f.index = 0

    def boite(self, taille, centre, mat, rot=None):
        self._prep()
        m = Matrix.Translation(Vector(centre))
        if rot is not None:
            m = m @ rot.to_4x4()
        m = m @ Matrix.Diagonal((taille[0], taille[1], taille[2], 1.0))
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        k = self.mi(mat)
        faces = {f for v in r["verts"] for f in v.link_faces}
        for f in faces:
            f.material_index = k
        self._uv_boite(faces)

    def _uv_boite(self, faces):
        for f in faces:
            n = f.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            u, v = [(1, 2), (0, 2), (0, 1)][ax]
            for l in f.loops:
                l[self.uv].uv = (l.vert.co[u], l.vert.co[v])

    def tube(self, p0, p1, r, mat, seg=8, caps=True):
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        L = d.length
        if L < 1e-5:
            return
        q = Vector((0, 0, 1)).rotation_difference(d.normalized())
        m = Matrix.Translation((p0 + p1) / 2) @ q.to_matrix().to_4x4()
        res = bmesh.ops.create_cone(self.bm, cap_ends=caps, cap_tris=False, segments=seg, radius1=r, radius2=r, depth=L, matrix=m)
        k = self.mi(mat)
        faces = {f for v in res["verts"] for f in v.link_faces}
        for f in faces:
            f.material_index = k
        self._uv_boite(faces)

    def tour(self, profil, mat, seg=24, centre=(0, 0, 0), ferme_haut=False):
        """Surface de révolution : profil [(rayon, z)…] autour de Z."""
        c = Vector(centre)
        anneaux = []
        for (r, z) in profil:
            anneaux.append([self.bm.verts.new(c + Vector((r * math.cos(2 * math.pi * i / seg), r * math.sin(2 * math.pi * i / seg), z))) for i in range(seg)])
        k = self.mi(mat)
        for j in range(len(anneaux) - 1):
            a, b = anneaux[j], anneaux[j + 1]
            for i in range(seg):
                f = self.bm.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
                f.material_index = k
                for l, uv in zip(f.loops, ((i / seg, j), ((i + 1) / seg, j), ((i + 1) / seg, j + 1), (i / seg, j + 1))):
                    l[self.uv].uv = (uv[0] * 2, uv[1] * 0.1)
        if ferme_haut:
            f = self.bm.faces.new(list(reversed(anneaux[-1])))
            f.material_index = k

    def quad(self, pts, mat, uvs=((0, 0), (1, 0), (1, 1), (0, 1)), double=False):
        vs = [self.bm.verts.new(Vector(p)) for p in pts]
        f = self.bm.faces.new(vs)
        f.material_index = self.mi(mat)
        for l, uv in zip(f.loops, uvs):
            l[self.uv].uv = uv
        if double:
            vs2 = [self.bm.verts.new(Vector(p)) for p in reversed(pts)]
            f2 = self.bm.faces.new(vs2)
            f2.material_index = self.mi(mat)
            for l, uv in zip(f2.loops, reversed(uvs)):
                l[self.uv].uv = uv

    def grille(self, P, nu, nv, mat, double=False, uv_echelle=1.0):
        """Surface paramétrée P(u, v) (u, v dans [0, 1]) en nu × nv quads."""
        vs = [[self.bm.verts.new(Vector(P(i / nu, j / nv))) for j in range(nv + 1)] for i in range(nu + 1)]
        k = self.mi(mat)
        for i in range(nu):
            for j in range(nv):
                quadv = (vs[i][j], vs[i + 1][j], vs[i + 1][j + 1], vs[i][j + 1])
                uvq = ((i / nu, j / nv), ((i + 1) / nu, j / nv), ((i + 1) / nu, (j + 1) / nv), (i / nu, (j + 1) / nv))
                f = self.bm.faces.new(quadv)
                f.material_index = k
                for l, uv in zip(f.loops, uvq):
                    l[self.uv].uv = (uv[0] * uv_echelle, uv[1] * uv_echelle)
                if double:
                    f2 = self.bm.faces.new(tuple(self.bm.verts.new(v.co.copy()) for v in reversed(quadv)))
                    f2.material_index = k
                    for l, uv in zip(f2.loops, reversed(uvq)):
                        l[self.uv].uv = (uv[0] * uv_echelle, uv[1] * uv_echelle)
        return vs

    def objet(self, origine=(0, 0, 0)):
        bmesh.ops.remove_doubles(self.bm, verts=self.bm.verts, dist=0.0001)
        me = bpy.data.meshes.new(self.nom)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            mat = bpy.data.materials.get(m) or bpy.data.materials.new(m)
            me.materials.append(mat)
        for p in me.polygons:
            p.use_smooth = False
        o = bpy.data.objects.new(self.nom, me)
        bpy.context.scene.collection.objects.link(o)
        o.location = origine
        return o


def ondule(u, pas, prof):
    """Profil trapézoïdal de tôle ondulée : 0 (creux) → prof (bosse)."""
    t = (u / pas) % 1.0
    if t < 0.25:
        return 0.0
    if t < 0.375:
        return prof * (t - 0.25) / 0.125
    if t < 0.875:
        return prof
    return prof * (1.0 - (t - 0.875) / 0.125)


def points_ondule(u0, u1, pas):
    """Abscisses des cassures du profil entre u0 et u1."""
    pts = [u0]
    k = math.floor(u0 / pas)
    while True:
        for f in (0.25, 0.375, 0.875, 1.0):
            u = (k + f) * pas
            if u0 < u < u1:
                pts.append(u)
        k += 1
        if k * pas > u1:
            break
    pts.append(u1)
    return sorted(set(pts))


def mur_ondule(o, mat, u0, u1, z0, z1, pas, prof, vers, double=True):
    """Tôle ondulée : `vers(u, w, z)` → point 3D (w = enfoncement vers l'extérieur)."""
    us = points_ondule(u0, u1, pas)
    k = o.mi(mat)
    for face_ext in ([True, False] if double else [True]):
        decal = 0.0 if face_ext else -0.004
        bas = [o.bm.verts.new(Vector(vers(u, ondule(u, pas, prof) + decal, z0))) for u in us]
        haut = [o.bm.verts.new(Vector(vers(u, ondule(u, pas, prof) + decal, z1))) for u in us]
        for i in range(len(us) - 1):
            q = (bas[i], bas[i + 1], haut[i + 1], haut[i])
            f = o.bm.faces.new(q if face_ext else tuple(reversed(q)))
            f.material_index = k
            for l in f.loops:
                l[o.uv].uv = (l.vert.co.x + l.vert.co.y, l.vert.co.z)


def vider():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def exporter(nom, objets=None):
    d = os.path.join(SORTIE, nom)
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, nom + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.context.scene.objects:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=p, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_texcoords=True, export_normals=True, export_materials="EXPORT")
    tris = 0
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            tris += sum(len(pl.vertices) - 2 for pl in o.data.polygons)
    print("EXPORT", nom, "triangles", tris, "→", os.path.relpath(p, RACINE))


# ------------------------------------------------------------------ conteneur maritime 20 pieds

def conteneur_20():
    vider()
    L, W, H = 6.058, 2.438, 2.591
    c = Obj("Caisse", ["peinture", "acier", "bois", "joint"])
    hy = L / 2
    # longerons bas et hauts
    for s in (-1, 1):
        c.boite((0.06, L - 0.3, 0.16), (s * (W / 2 - 0.03), 0, 0.08), "acier")
        c.boite((0.06, L - 0.3, 0.1), (s * (W / 2 - 0.03), 0, H - 0.05), "acier")
        # passages de fourches
        for y in (-1.03, 1.03):
            c.boite((0.012, 0.36, 0.1), (s * (W / 2 - 0.002), y, 0.065), "joint")
    for y in (-hy + 0.08, hy - 0.08):
        c.boite((W - 0.3, 0.12, 0.14), (0, y, 0.07), "acier")
        c.boite((W - 0.3, 0.12, 0.1), (0, y, H - 0.05), "acier")
    # montants d'angle et pièces de coin
    for sx in (-1, 1):
        for sy in (-1, 1):
            c.boite((0.15, 0.15, H - 0.2), (sx * (W / 2 - 0.075), sy * (hy - 0.075), H / 2), "acier")
            for z in (0.059, H - 0.059):
                c.boite((0.178, 0.162, 0.118), (sx * (W / 2 - 0.089), sy * (hy - 0.081), z), "acier")
                c.boite((0.06, 0.012, 0.05), (sx * (W / 2 - 0.089), sy * (hy + 0.0), z), "joint")
    # traverses du plancher (visibles par-dessous et par les côtés)
    y = -hy + 0.4
    while y < hy - 0.3:
        c.boite((W - 0.12, 0.05, 0.1), (0, y, 0.06), "acier")
        y += 0.6
    # plancher en bois
    c.boite((W - 0.14, L - 0.3, 0.03), (0, 0, 0.145), "bois")
    # côtés ondulés (double face pour l'intérieur)
    for s in (-1, 1):
        mur_ondule(c, "peinture", -hy + 0.15, hy - 0.15, 0.16, H - 0.1, 0.278, 0.036,
                   lambda u, w, z, s=s: (s * (W / 2 - 0.045 + w), u, z) if s > 0 else (s * (W / 2 - 0.045 + w), -u, z))
    # bout aveugle (+Y), ondulations verticales
    mur_ondule(c, "peinture", -W / 2 + 0.15, W / 2 - 0.15, 0.16, H - 0.1, 0.278, 0.03,
               lambda u, w, z: (-u, hy - 0.05 + w, z))
    # toit légèrement bombé en tôle
    mur_ondule(c, "peinture", -hy + 0.15, hy - 0.15, 0, 1, 0.6, 0.012,
               lambda u, w, z: ((z - 0.5) * (W - 0.12), -u, H - 0.035 + w) if True else None)
    o = c.objet()
    # portes (côté -Y) : pivot à la charnière
    for nom, s in (("PorteG", -1), ("PorteD", 1)):
        p = Obj(nom, ["peinture", "acier", "joint"])
        lw = W / 2 - 0.09
        x0 = 0.0
        # panneau : la charnière est à x = 0 ; la porte s'étend vers -s (vers le milieu)
        def X(x):
            return -s * x
        p.boite((lw, 0.035, H - 0.26), (X(lw / 2), -0.02, H / 2), "peinture")
        # nervures horizontales embouties
        for z in (0.45, 1.0, 1.55, 2.1):
            p.boite((lw - 0.1, 0.02, 0.22), (X(lw / 2), -0.045, z), "peinture")
        # cadre
        p.boite((lw, 0.05, 0.07), (X(lw / 2), -0.03, 0.17), "acier")
        p.boite((lw, 0.05, 0.07), (X(lw / 2), -0.03, H - 0.16), "acier")
        p.boite((0.06, 0.05, H - 0.26), (X(0.03), -0.03, H / 2), "acier")
        p.boite((0.06, 0.05, H - 0.26), (X(lw - 0.03), -0.03, H / 2), "acier")
        p.boite((0.012, 0.03, H - 0.3), (X(lw + 0.006), -0.01, H / 2), "joint")
        # barres de verrouillage (2 par vantail), supports, poignées, came
        for bx in (0.25 * lw, 0.7 * lw):
            p.tube((X(bx), -0.08, 0.05), (X(bx), -0.08, H - 0.05), 0.017, "acier", 10)
            for z in (0.12, 0.9, 1.75, H - 0.12):
                p.boite((0.07, 0.05, 0.05), (X(bx), -0.065, z), "acier")
            p.boite((0.05, 0.05, 0.04), (X(bx), -0.08, H - 0.035), "acier")
            p.boite((0.05, 0.05, 0.04), (X(bx), -0.08, 0.035), "acier")
            # poignée rabattue
            p.tube((X(bx), -0.1, 1.1), (X(bx - 0.03), -0.11, 1.55), 0.012, "acier", 6)
            p.boite((0.04, 0.03, 0.1), (X(bx - 0.03), -0.1, 1.15), "acier")
        # charnières
        for z in (0.4, 1.3, 2.2):
            p.boite((0.09, 0.07, 0.08), (X(0.02), -0.03, z), "acier")
        po = p.objet()
        po.location = (s * (W / 2 - 0.02), -hy, 0)
    exporter("conteneur_20")


# ------------------------------------------------------------------ conteneur aérien LD3 (AKE)

def uld_ake():
    vider()
    D = 1.53
    prof = [(0.0, 0.0), (1.56, 0.0), (2.01, 0.46), (2.01, 1.63), (0.0, 1.63)]
    cx = 1.005
    u = Obj("ULD", ["alu", "rail", "bache", "plaque"])
    P = [(x - cx, z) for (x, z) in prof]
    # coque (profil extrudé selon Y) : dessus, côtés, pente, dos
    for i in range(len(P)):
        a, b = P[i], P[(i + 1) % len(P)]
        if i == 0:
            continue    # le dessous : plaque de base
        u.quad([(a[0], D / 2, a[1]), (b[0], D / 2, b[1]), (b[0], -D / 2, b[1]), (a[0], -D / 2, a[1])], "alu", double=True,
               uvs=((0, 0), (1, 0), (1, 1), (0, 1)))
    # fond (côté +Y) fermé
    fond = [(x, D / 2, z) for (x, z) in P]
    vs = [u.bm.verts.new(Vector(p)) for p in fond]
    f = u.bm.faces.new(vs)
    f.material_index = u.mi("alu")
    vs = [u.bm.verts.new(Vector(p)) for p in reversed(fond)]
    f = u.bm.faces.new(vs)
    f.material_index = u.mi("alu")
    # plaque de base et rebord
    u.boite((1.56, D + 0.02, 0.035), (-cx + 0.78, 0, 0.0175), "rail")
    for y in (-D / 2 - 0.005, D / 2 + 0.005):
        u.boite((1.58, 0.03, 0.06), (-cx + 0.78, y, 0.03), "rail")
    for x in (-cx - 0.005, -cx + 1.565):
        u.boite((0.03, D + 0.05, 0.06), (x, 0, 0.03), "rail")
    # cornières sur les arêtes du profil
    for (x, z) in P[1:]:
        u.boite((0.04, D + 0.02, 0.04), (x, 0, z), "rail")
    for (x, z) in P:
        for y in (-D / 2, D / 2):
            pass
    for i in range(1, len(P)):
        a, b = P[i], P[(i + 1) % len(P)]
        for y in (-D / 2 - 0.01, D / 2 + 0.01):
            u.tube((a[0], y, a[1]), (b[0], y, b[1]), 0.022, "rail", 6)
    # nervures verticales sur le côté droit et le dos
    for y in (-0.4, 0.0, 0.4):
        u.boite((0.025, 0.04, 1.17), (P[3][0] + 0.012, y, 1.045), "rail")
    for x in (-0.6, -0.1, 0.4):
        u.boite((0.04, 0.025, 1.6), (x, D / 2 + 0.012, 0.82), "rail")
    for y in (-0.4, 0.0, 0.4):
        u.boite((0.04, 0.04, 0.02), (0.0, y, 1.64), "rail")
    # rideau (côté -Y) : relevé aux deux tiers, roulé, avec plis ; sangles verticales
    hb = 1.02
    def rideau(uu, vv):
        x = -cx + 0.04 + uu * (2.01 - 0.08)
        z = 1.6 - vv * (1.6 - hb)
        pli = 0.025 * math.sin(uu * 2 * math.pi * 7) * (0.4 + vv)
        return (x, -D / 2 - 0.02 - pli - 0.03 * vv, z)
    u.grille(rideau, 42, 6, "bache", double=True, uv_echelle=2.0)
    u.tube((-cx + 0.04, -D / 2 - 0.07, hb + 0.03), (cx - 0.04, -D / 2 - 0.07, hb + 0.03), 0.07, "bache", 12)
    for x in (-0.6, 0.0, 0.6):
        u.boite((0.05, 0.012, 0.75), (x, -D / 2 - 0.08, 1.25), "rail")
    # plaque d'identification
    u.quad([(-cx + 0.25, D / 2 + 0.027, 1.2), (-cx + 0.25 + 0.55, D / 2 + 0.027, 1.2),
            (-cx + 0.25 + 0.55, D / 2 + 0.027, 1.45), (-cx + 0.25, D / 2 + 0.027, 1.45)][::-1], "plaque",
           uvs=((1, 0), (0, 0), (0, 1), (1, 1))[::-1])
    u.quad([(P[3][0] + 0.03, -0.3, 1.25), (P[3][0] + 0.03, 0.3, 1.25), (P[3][0] + 0.03, 0.3, 1.5), (P[3][0] + 0.03, -0.3, 1.5)], "plaque")
    u.objet()
    exporter("uld_ake")


# ------------------------------------------------------------------ palette Europe 1200 × 800

def palette_euro():
    vider()
    r = random.Random(4)
    p = Obj("Palette", ["bois"])
    def j():
        return r.uniform(-0.004, 0.004)
    # 3 planches de dessous (selon X)
    for y in (-0.33, 0.0, 0.33):
        p.boite((1.2 + j(), 0.1 if y == 0 else 0.145, 0.022), (j(), y + j(), 0.011), "bois")
    # 9 dés
    for x in (-0.5275, 0.0, 0.5275):
        for y in (-0.3275, 0.0, 0.3275):
            p.boite((0.145, 0.1 if y == 0 else 0.145, 0.078), (x + j(), y + j(), 0.022 + 0.039), "bois")
    # 3 traverses (selon Y)
    for x in (-0.5275, 0.0, 0.5275):
        p.boite((0.145, 0.8 + j(), 0.022), (x + j(), j(), 0.1 + 0.011), "bois")
    # 5 planches du dessus (selon X)
    for i, (y, w) in enumerate(((-0.3275, 0.145), (-0.1625, 0.1), (0.0, 0.145), (0.1625, 0.1), (0.3275, 0.145))):
        rot = Matrix.Rotation(r.uniform(-0.008, 0.008), 3, "Z")
        p.boite((1.2 + j(), w - 0.004, 0.022), (j(), y, 0.122 + 0.011 + r.uniform(0, 0.002)), "bois", rot)
    p.objet()
    exporter("palette_euro")


# ------------------------------------------------------------------ rayonnage à palettes (une travée)

def rayonnage():
    vider()
    LX, PY, H = 2.8, 1.1, 4.6
    o = Obj("Rayonnage", ["montant", "lisse", "acier"])
    for x in (-LX / 2, LX / 2):
        for y in (-PY / 2, PY / 2):
            o.boite((0.09, 0.07, H), (x, y, H / 2), "montant")
            o.boite((0.16, 0.14, 0.008), (x, y, 0.004), "acier")
            # perforations : petites encoches sombres (deux colonnes)
            pass
        # croisillons
        z = 0.15
        k = 0
        while z < H - 0.6:
            z2 = z + 0.55
            ya, yb = (-PY / 2 + 0.035, PY / 2 - 0.035) if k % 2 == 0 else (PY / 2 - 0.035, -PY / 2 + 0.035)
            o.tube((x, ya, z), (x, yb, z2), 0.016, "montant", 6)
            z = z2
            k += 1
        o.tube((x, -PY / 2, 0.15), (x, PY / 2, 0.15), 0.016, "montant", 6)
        o.tube((x, -PY / 2, H - 0.2), (x, PY / 2, H - 0.2), 0.016, "montant", 6)
    for z in (1.55, 3.05):
        for y in (-PY / 2 - 0.03, PY / 2 + 0.03):
            o.boite((LX - 0.09, 0.05, 0.13), (0, y, z), "lisse")
            for x in (-LX / 2 + 0.06, LX / 2 - 0.06):
                o.boite((0.04, 0.06, 0.2), (x, y, z), "acier")
        # supports de palettes
        for x in (-0.95, -0.32, 0.32, 0.95):
            o.boite((0.05, PY + 0.06, 0.03), (x, 0, z + 0.08), "acier")
    o.objet()
    exporter("rayonnage")


# ------------------------------------------------------------------ barrière de foule en acier

def barriere():
    vider()
    o = Obj("Barriere", ["galva"])
    L, H = 2.2, 1.08
    o.tube((-L / 2, 0, 0.12), (L / 2, 0, 0.12), 0.019, "galva", 8)
    o.tube((-L / 2, 0, H), (L / 2, 0, H), 0.019, "galva", 8)
    for x in (-L / 2, L / 2):
        o.tube((x, 0, 0.05), (x, 0, H), 0.019, "galva", 8)
        o.tube((x - 0.0, -0.3, 0.02), (x, 0.3, 0.02), 0.012, "galva", 6)
        o.tube((x, -0.3, 0.02), (x, 0, 0.3), 0.01, "galva", 6)
        o.tube((x, 0.3, 0.02), (x, 0, 0.3), 0.01, "galva", 6)
    x = -L / 2 + 0.11
    while x < L / 2 - 0.05:
        o.tube((x, 0, 0.12), (x, 0, H), 0.008, "galva", 5, False)
        x += 0.11
    # crochets
    o.tube((L / 2, 0, 0.9), (L / 2 + 0.06, 0, 0.9), 0.008, "galva", 5)
    o.tube((L / 2, 0, 0.25), (L / 2 + 0.06, 0, 0.25), 0.008, "galva", 5)
    o.objet()
    exporter("barriere")


# ------------------------------------------------------------------ sacs (big bag, sac postal)

def _sac(o, mat, taille, centre, graine, gonfle=0.12, affaisse=0.15, ferme_haut=True):
    sx, sy, sz = taille
    def P(u, v):
        # u : tour (0..1), v : hauteur (0..1) ; section carrée arrondie
        a = 2 * math.pi * u
        c, s = math.cos(a), math.sin(a)
        k = 1.0 / max(abs(c), abs(s)) ** 0.55
        b = 1.0 + gonfle * math.sin(math.pi * v) - affaisse * v * v
        x = c * k * sx / 2 * b
        y = s * k * sy / 2 * b
        z = v * sz
        n = noise.noise(Vector((x * 3 + graine, y * 3, z * 3))) * 0.025
        return (centre[0] + x * (1 + n), centre[1] + y * (1 + n), centre[2] + z + n * 0.5)
    vs = o.grille(P, 32, 10, mat, uv_echelle=3.0)
    # fond et dessus (couvercle bombé)
    bas = [vs[i][0] for i in range(32)]
    f = o.bm.faces.new(list(reversed(bas)))
    f.material_index = o.mi(mat)
    haut = [vs[i][10] for i in range(32)]
    if ferme_haut:
        cv = o.bm.verts.new(Vector((centre[0], centre[1], centre[2] + sz + 0.04)))
        for i in range(32):
            f = o.bm.faces.new((haut[i], haut[(i + 1) % 32], cv))
            f.material_index = o.mi(mat)
    # couture : la grille a un doublon en u = 1 (fusionné par remove_doubles)


def big_bag():
    vider()
    o = Obj("BigBag", ["toile", "sangle"])
    _sac(o, "toile", (0.92, 0.92, 0.88), (0, 0, 0.0), 1.3, 0.09, 0.05)
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * 0.4, sy * 0.4
            o.tube((x, y, 0.2), (x, y, 0.9), 0.022, "sangle", 6)
            o.tube((x, y, 0.9), (x * 0.9, y * 0.9, 1.08), 0.02, "sangle", 6)
            o.tube((x * 0.9, y * 0.9, 1.08), (x * 0.75, y * 0.75, 0.93), 0.02, "sangle", 6)
    o.objet()
    exporter("big_bag")


def sac_postal():
    vider()
    o = Obj("Sac", ["toile", "sangle"])
    # sac couché (selon X), bout noué
    def P(u, v):
        a = 2 * math.pi * u
        r = 0.2 * (1 - 0.55 * max(0.0, v - 0.75) / 0.25) * (1 + 0.08 * math.sin(math.pi * v))
        y = math.cos(a) * r * 1.15
        z = math.sin(a) * r * 0.65 + 0.13
        z = max(z, 0.0 + 0.01 * math.cos(a * 3))
        n = noise.noise(Vector((u * 5, v * 4, 0.3))) * 0.02
        return (-0.35 + v * 0.75, y + n, z + n)
    vs = o.grille(P, 24, 12, "toile", uv_echelle=2.0)
    f = o.bm.faces.new([vs[i][0] for i in range(24)][::-1])
    f.material_index = o.mi("toile")
    # col noué
    o.tube((0.4, 0, 0.13), (0.52, 0, 0.15), 0.035, "toile", 8)
    o.tube((0.4, 0, 0.13), (0.43, 0, 0.13), 0.045, "sangle", 8)
    o.objet()
    exporter("sac_postal")


# ------------------------------------------------------------------ filet de fret (sur une palette chargée)

def filet_fret():
    vider()
    o = Obj("Filet", ["sangle"])
    LX, LY, H = 1.24, 1.04, 1.25
    pas = 0.22
    def surf(x, y, z):
        # boîte légèrement gonflée
        b = 1 + 0.03 * math.sin(math.pi * min(1, z / H))
        return Vector((x * b, y * b, z))
    perim = []
    t = 0.0
    tour = 2 * (LX + LY)
    def pt_perim(t):
        t = t % tour
        if t < LX:
            return (-LX / 2 + t, -LY / 2)
        t -= LX
        if t < LY:
            return (LX / 2, -LY / 2 + t)
        t -= LY
        if t < LX:
            return (LX / 2 - t, LY / 2)
        t -= LX
        return (-LX / 2, LY / 2 - t)
    n = int(tour / pas)
    zs = [0.05 + i * (H - 0.05) / 5 for i in range(6)]
    for i in range(n):
        a = pt_perim(i * tour / n)
        b = pt_perim((i + 1) * tour / n)
        for z in zs:
            o.tube(surf(a[0], a[1], z), surf(b[0], b[1], z), 0.008, "sangle", 4, False)
        o.tube(surf(a[0], a[1], zs[0]), surf(a[0], a[1], H), 0.008, "sangle", 4, False)
    # dessus
    for k in range(1, 6):
        x = -LX / 2 + k * LX / 6
        o.tube(surf(x, -LY / 2, H), surf(x, LY / 2, H + 0.0), 0.008, "sangle", 4, False)
    for k in range(1, 5):
        y = -LY / 2 + k * LY / 5
        o.tube(surf(-LX / 2, y, H), surf(LX / 2, y, H), 0.008, "sangle", 4, False)
    # crochets du bas
    for i in range(0, n, 2):
        a = pt_perim(i * tour / n)
        o.boite((0.03, 0.03, 0.05), (a[0] * 1.01, a[1] * 1.01, 0.03), "sangle")
    o.objet()
    exporter("filet_fret")


# ------------------------------------------------------------------ objets de bureau

def telephone_bureau():
    vider()
    o = Obj("Telephone", ["plastique", "noir"])
    # socle en coin, touches, combiné posé
    o.boite((0.2, 0.22, 0.05), (0, 0, 0.025), "plastique")
    o.boite((0.19, 0.1, 0.04), (0, 0.04, 0.06), "plastique", Matrix.Rotation(0.25, 3, "X"))
    for i in range(4):
        for j in range(3):
            o.boite((0.022, 0.016, 0.008), (-0.03 + j * 0.03, -0.065 + i * 0.022, 0.052), "noir")
    o.boite((0.07, 0.03, 0.004), (0.06, -0.08, 0.051), "noir")
    # combiné
    o.boite((0.05, 0.2, 0.035), (0, 0.04, 0.1), "plastique")
    for y in (-0.06, 0.14):
        o.boite((0.06, 0.06, 0.045), (0, y, 0.095), "plastique")
    # cordon spiralé
    pts = []
    for k in range(60):
        t = k / 59
        a = t * 2 * math.pi * 14
        pts.append(Vector((-0.1 - 0.05 * math.sin(t * math.pi) + 0.008 * math.cos(a), 0.12 - t * 0.2, 0.06 - 0.05 * t + 0.008 * math.sin(a))))
    for a, b in zip(pts, pts[1:]):
        o.tube(a, b, 0.003, "noir", 4, False)
    o.objet()
    exporter("telephone_bureau")


def tasse():
    vider()
    o = Obj("Tasse", ["ceramique", "cafe"])
    o.tour([(0.0, 0.0), (0.03, 0.0), (0.04, 0.004), (0.042, 0.095), (0.038, 0.095), (0.036, 0.01), (0.0, 0.01)], "ceramique", 20)
    o.tour([(0.037, 0.06), (0.0, 0.06)], "cafe", 20)
    pts = [Vector((0.04 + 0.03 * math.sin(t * math.pi), 0, 0.025 + t * 0.055)) for t in [k / 8 for k in range(9)]]
    for a, b in zip(pts, pts[1:]):
        o.tube(a, b, 0.006, "ceramique", 6)
    o.objet()
    exporter("tasse")


def cendrier():
    vider()
    o = Obj("Cendrier", ["verre", "cendre", "megot"])
    o.tour([(0.0, 0.0), (0.06, 0.0), (0.065, 0.03), (0.055, 0.03), (0.05, 0.01), (0.0, 0.01)], "verre", 16)
    o.tour([(0.049, 0.014), (0.0, 0.018)], "cendre", 16)
    r = random.Random(3)
    for k in range(6):
        a = r.uniform(0, 6.28)
        p0 = Vector((math.cos(a) * 0.015, math.sin(a) * 0.015, 0.02))
        p1 = p0 + Vector((math.cos(a) * 0.035, math.sin(a) * 0.035, 0.008 + r.uniform(0, 0.01)))
        o.tube(p0, p1, 0.0045, "megot", 6)
    o.objet()
    exporter("cendrier")


def tampon():
    vider()
    o = Obj("Tampon", ["bois", "noir", "encreur"])
    o.boite((0.06, 0.03, 0.012), (0, 0, 0.006), "noir")
    o.boite((0.055, 0.025, 0.012), (0, 0, 0.018), "bois")
    o.tour([(0.006, 0.024), (0.008, 0.04), (0.014, 0.06), (0.016, 0.075), (0.01, 0.085), (0.0, 0.087)], "bois", 14)
    # encreur ouvert à côté
    o.boite((0.1, 0.065, 0.014), (0.09, 0.0, 0.007), "noir")
    o.boite((0.09, 0.055, 0.003), (0.09, 0.0, 0.0145), "encreur")
    o.boite((0.1, 0.004, 0.06), (0.09, 0.034, 0.035), "noir", Matrix.Rotation(-0.35, 3, "X"))
    o.objet()
    exporter("tampon")


def ecran_crt():
    vider()
    o = Obj("Ecran", ["plastique", "ecran", "noir"])
    # coque avant, cône arrière, pied
    o.boite((0.4, 0.06, 0.34), (0, -0.14, 0.24), "plastique")
    o.boite((0.32, 0.25, 0.27), (0, 0.02, 0.24), "plastique")
    o.boite((0.22, 0.12, 0.18), (0, 0.17, 0.24), "plastique")
    o.boite((0.24, 0.22, 0.03), (0, 0.0, 0.015), "plastique")
    o.boite((0.08, 0.08, 0.06), (0, 0.0, 0.06), "plastique")
    # écran (légèrement bombé) et bouton
    def P(u, v):
        x = (u - 0.5) * 0.32
        z = 0.1 + v * 0.26
        return (x, -0.172 - 0.012 * (1 - (2 * u - 1) ** 2) * (1 - (2 * v - 1) ** 2), z)
    o.grille(P, 6, 6, "ecran")
    o.boite((0.02, 0.01, 0.01), (0.16, -0.172, 0.085), "noir")
    o.objet()
    exporter("ecran_crt")


def clavier():
    vider()
    o = Obj("Clavier", ["plastique", "touche"])
    o.boite((0.44, 0.15, 0.022), (0, 0, 0.011), "plastique", Matrix.Rotation(0.05, 3, "X"))
    for r in range(5):
        n = 14 if r < 4 else 8
        for c in range(n):
            w = 0.022 if r < 4 else (0.03 if c != 3 else 0.12)
            x = -0.19 + c * 0.0255 + (0.006 * r if r < 4 else 0) + (0 if r < 4 or c <= 3 else 0.1)
            if r == 4 and c == 3:
                x = -0.19 + 3 * 0.0255 + 0.05
            o.boite((w, 0.02, 0.01), (x, 0.05 - r * 0.024, 0.026 - r * 0.0012), "touche")
    o.objet()
    exporter("clavier")


def chariot_colis():
    """Chariot à colis de l'aéroport (plateau à ridelles grillagées, quatre roues)."""
    vider()
    o = Obj("ChariotColis", ["acier", "plateau", "joint"])
    L, W = 2.4, 1.2
    o.boite((L, W, 0.04), (0, 0, 0.42), "plateau")
    o.boite((L + 0.04, 0.06, 0.08), (0, -W / 2, 0.38), "acier")
    o.boite((L + 0.04, 0.06, 0.08), (0, W / 2, 0.38), "acier")
    for x in (-L / 2 + 0.3, L / 2 - 0.3):
        for y in (-W / 2 + 0.15, W / 2 - 0.15):
            o.tube((x, y - 0.06, 0.16), (x, y + 0.06, 0.16), 0.16, "joint", 14)
            o.boite((0.06, 0.16, 0.24), (x, y, 0.29), "acier")
    # ridelles grillagées aux deux bouts
    for x in (-L / 2 + 0.02, L / 2 - 0.02):
        o.tube((x, -W / 2, 0.44), (x, -W / 2, 1.5), 0.02, "acier", 6)
        o.tube((x, W / 2, 0.44), (x, W / 2, 1.5), 0.02, "acier", 6)
        o.tube((x, -W / 2, 1.5), (x, W / 2, 1.5), 0.02, "acier", 6)
        z = 0.55
        while z < 1.45:
            o.tube((x, -W / 2, z), (x, W / 2, z), 0.005, "acier", 4, False)
            z += 0.1
        y = -W / 2 + 0.1
        while y < W / 2:
            o.tube((x, y, 0.44), (x, y, 1.5), 0.005, "acier", 4, False)
            y += 0.1
    # timon
    o.tube((-L / 2, 0, 0.3), (-L / 2 - 0.8, 0, 0.25), 0.03, "acier", 6)
    o.boite((0.06, 0.25, 0.04), (-L / 2 - 0.82, 0, 0.25), "acier")
    o.objet()
    exporter("chariot_colis")


# ------------------------------------------------------------------ modèles Sketchfab : mise à l'échelle et nettoyage

SKETCHFAB = os.path.join(RACINE, "_sources", "sketchfab")


def _normaliser(uid, nom, cible_long, axe_long, res_tex, rot_z=0.0):
    """Importe un glTF Sketchfab, le pose au sol centré, longueur `cible_long` selon `axe_long`, textures réduites."""
    vider()
    bpy.ops.import_scene.gltf(filepath=os.path.join(SKETCHFAB, uid, "scene.gltf"))
    bpy.context.view_layer.update()
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    # tout appliquer (hiérarchie Sketchfab) puis fusionner
    for o in bpy.context.scene.objects:
        o.select_set(o.type == "MESH")
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for o in list(bpy.context.scene.objects):
        if o.type != "MESH":
            bpy.data.objects.remove(o)
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    if len(meshes) > 1:
        bpy.ops.object.join()
    o = bpy.context.view_layer.objects.active
    o.name = nom
    o.rotation_euler = (0, 0, rot_z)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    vs = [o.matrix_world @ v.co for v in o.data.vertices]
    mn = Vector([min(v[i] for v in vs) for i in range(3)])
    mx = Vector([max(v[i] for v in vs) for i in range(3)])
    k = cible_long / (mx - mn)[axe_long]
    o.scale = (k, k, k)
    o.location = (-(mn.x + mx.x) / 2 * k, -(mn.y + mx.y) / 2 * k, -mn.z * k)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    for im in bpy.data.images:
        if im.size[0] > res_tex:
            im.scale(res_tex, res_tex)
        # les textures partent en JPEG (sauf la normal map et ORM, PNG d'origine réduites)
    print("TAILLE", nom, tuple(round(x, 3) for x in o.dimensions))
    d = os.path.join(SORTIE, nom)
    os.makedirs(d, exist_ok=True)
    p = os.path.join(d, nom + ".glb")
    bpy.ops.export_scene.gltf(filepath=p, export_format="GLB", export_apply=True, export_image_format="JPEG",
                              export_jpeg_quality=88)
    print("EXPORT", nom, "→", os.path.relpath(p, RACINE))


def chariot_elevateur():
    # « Forklift » (Arsen Ismailov / fdgasd7, CC-BY 4.0) : 3,69 m fourches comprises
    _normaliser("bdb03db7036e436286f4e2fd34c02a89", "chariot_elevateur", 3.4, 1, 2048)


def transpalette():
    # « Pallet Jack » (FFeller, CC-BY 4.0) : ~1,55 m timon compris
    _normaliser("eccf1ee2e5d64743a7b4be69acfc734f", "transpalette", 1.55, 1, 1024)


# ------------------------------------------------------------------ structure de hall (2e passe)

def ferme():
    """Ferme métallique en treillis (24 m selon X, 1,1 m de haut), membrures en cornières, diagonales."""
    vider()
    L, H = 24.0, 1.1
    o = Obj("Ferme", ["acier"])
    for z in (0.06, H - 0.06):
        o.boite((L, 0.16, 0.012), (0, 0, z + 0.05), "acier")      # semelle de la cornière double
        for y in (-0.04, 0.04):
            o.boite((L, 0.012, 0.11), (0, y, z), "acier")
    n = 12
    for i in range(n + 1):
        x = -L / 2 + i * L / n
        o.boite((0.09, 0.09, H - 0.12), (x, 0, H / 2), "acier")
        if i < n:
            x2 = x + L / n
            a, b = ((x, 0, 0.1), (x2, 0, H - 0.1)) if i % 2 == 0 else ((x, 0, H - 0.1), (x2, 0, 0.1))
            o.tube(a, b, 0.032, "acier", 6)
    # platines d'appui aux extrémités
    for x in (-L / 2 + 0.05, L / 2 - 0.05):
        o.boite((0.1, 0.3, H + 0.1), (x, 0, H / 2), "acier")
    o.objet()
    exporter("ferme")


def poteau():
    """Poteau en H (HEA 300) de 8 m, bas protégé par un fourreau peint en bandes jaunes et noires."""
    vider()
    H = 8.0
    o = Obj("Poteau", ["acier", "danger", "joint"])
    for y in (-0.14, 0.14):
        o.boite((0.3, 0.02, H), (0, y, H / 2), "acier")
    o.boite((0.012, 0.26, H), (0, 0, H / 2), "acier")
    o.boite((0.5, 0.5, 0.025), (0, 0, 0.0125), "acier")
    for x in (-0.19, 0.19):
        for y in (-0.19, 0.19):
            o.tube((x, y, 0.02), (x, y, 0.07), 0.018, "joint", 6)
    # fourreau de protection 0-1,5 m
    o.boite((0.4, 0.4, 1.5), (0, 0, 0.75 + 0.025), "danger")
    o.objet()
    exporter("poteau")


def chemin_cables():
    """Chemin de câbles en fil (3 m selon Y), tiges de suspente de 1,4 m, faisceau de câbles."""
    vider()
    L, W, H = 3.0, 0.4, 0.1
    o = Obj("CheminCables", ["galva", "noir", "cable_gris"])
    for x in (-W / 2, W / 2):
        o.tube((x, -L / 2, H), (x, L / 2, H), 0.004, "galva", 3)
        o.tube((x, -L / 2, H / 2), (x, L / 2, H / 2), 0.004, "galva", 3)
    for xx in (-0.12, 0.0, 0.12):
        o.tube((xx, -L / 2, 0.0), (xx, L / 2, 0.0), 0.004, "galva", 3)
    y = -L / 2 + 0.05
    while y < L / 2:
        o.tube((-W / 2, y, H), (-W / 2, y, 0), 0.004, "galva", 3)
        o.tube((-W / 2, y, 0), (W / 2, y, 0), 0.004, "galva", 3)
        o.tube((W / 2, y, 0), (W / 2, y, H), 0.004, "galva", 3)
        y += 0.2
    # suspentes et traverse (tous les 1,5 m)
    for y in (-0.75, 0.75):
        o.boite((W + 0.12, 0.04, 0.04), (0, y, -0.03), "galva")
        for x in (-W / 2 - 0.04, W / 2 + 0.04):
            o.tube((x, y, -0.03), (x, y, 1.4), 0.006, "galva", 5)
    # câbles posés en vrac
    import random
    r = random.Random(7)
    for k in range(7):
        x = -0.15 + 0.3 * k / 6
        z = 0.02 + r.uniform(0, 0.05)
        rad = r.choice((0.008, 0.012, 0.016))
        pts = [(x + r.uniform(-0.02, 0.02), -L / 2 + i * L / 3, z + r.uniform(-0.01, 0.01)) for i in range(4)]
        for a, b in zip(pts, pts[1:]):
            o.tube(a, b, rad, "noir" if k % 3 else "cable_gris", 4)
    o.objet()
    exporter("chemin_cables")


def porte_sectionnelle():
    """Porte sectionnelle de quai 3 × 3,2 m (face vers -Y), hublots, rails, butoirs, poteaux de protection."""
    vider()
    W, H, E = 3.0, 3.2, 0.05
    o = Obj("PorteSectionnelle", ["porte", "acier", "joint", "verre", "lisse"])
    n = 6
    hp = H / n
    for i in range(n):
        z0 = i * hp
        o.boite((W, E, hp - 0.012), (0, 0, z0 + hp / 2), "porte")
        for zz in (z0 + hp * 0.33, z0 + hp * 0.66):
            o.boite((W - 0.04, 0.012, 0.03), (0, -E / 2 - 0.004, zz), "porte")
        o.boite((W, 0.02, 0.012), (0, -E / 2 + 0.005, z0 + hp - 0.006), "joint")
    # hublots sur le 4e panneau
    for x in (-1.05, -0.35, 0.35, 1.05):
        zc = 3 * hp + hp / 2
        o.boite((0.5, 0.02, 0.22), (x, -E / 2 - 0.006, zc), "verre")
        o.boite((0.54, 0.016, 0.03), (x, -E / 2 - 0.01, zc + 0.125), "joint")
        o.boite((0.54, 0.016, 0.03), (x, -E / 2 - 0.01, zc - 0.125), "joint")
    # rails, linteau, joint bas, poignée
    for x in (-W / 2 - 0.06, W / 2 + 0.06):
        o.boite((0.1, 0.12, H + 0.2), (x, 0.02, (H + 0.2) / 2), "acier")
    o.boite((W + 0.32, 0.14, 0.25), (0, 0.0, H + 0.12), "acier")
    o.boite((W, 0.06, 0.03), (0, -0.01, 0.015), "joint")
    o.boite((0.18, 0.04, 0.03), (0.9, -E / 2 - 0.02, 0.6), "acier")
    # butoirs de quai en caoutchouc et poteaux de protection
    for x in (-W / 2 - 0.35, W / 2 + 0.35):
        o.boite((0.25, 0.12, 0.5), (x, -0.06, 0.45), "joint")
        o.tube((x, -0.45, 0), (x, -0.45, 1.2), 0.09, "lisse", 12)
    o.objet()
    exporter("porte_sectionnelle")


def projecteur_pied():
    """Projecteur de chantier sur trépied : « Pied » (trépied + mât, 2,3 m) et « Tete » (pivot au sommet)."""
    vider()
    p = Obj("Pied", ["acier", "joint", "noir"])
    hub = 0.75
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.tube((0.62 * math.cos(a), 0.62 * math.sin(a), 0.0), (0.05 * math.cos(a), 0.05 * math.sin(a), hub), 0.016, "acier", 6)
        p.boite((0.05, 0.05, 0.03), (0.62 * math.cos(a), 0.62 * math.sin(a), 0.015), "joint")
    p.tube((0, 0, hub - 0.1), (0, 0, 2.25), 0.024, "acier", 8)
    p.tube((0, 0, hub - 0.05), (0, 0, hub + 0.08), 0.04, "joint", 8)
    p.boite((0.45, 0.04, 0.03), (0, 0, 2.22), "acier")
    # câble d'alimentation qui descend du mât
    p.tube((0.03, 0.0, 2.1), (0.08, 0.05, 1.0), 0.006, "noir", 5)
    p.tube((0.08, 0.05, 1.0), (0.3, 0.25, 0.01), 0.006, "noir", 5)
    p.objet()
    t = Obj("Tete", ["projo", "verre_lampe", "joint"])
    # boîtier : face avant vers -Y (Godot +Z) ; pivot au centre de l'étrier
    t.boite((0.36, 0.12, 0.28), (0, 0.02, 0.0), "projo")
    for x in (-0.12, -0.04, 0.04, 0.12):
        t.boite((0.012, 0.06, 0.26), (x, 0.11, 0.0), "projo")     # ailettes
    t.boite((0.32, 0.01, 0.24), (0, -0.045, 0.0), "verre_lampe")
    t.boite((0.36, 0.03, 0.02), (0, -0.05, 0.13), "joint")
    t.boite((0.36, 0.03, 0.02), (0, -0.05, -0.13), "joint")
    for x in (-0.2, 0.2):
        t.boite((0.015, 0.05, 0.2), (x, 0.02, -0.05), "projo")      # étrier
    t.objet()
    o = bpy.data.objects["Tete"]
    o.location = (0, 0, 2.38)
    exporter("projecteur_pied")


TOUS = {
    "conteneur_20": conteneur_20, "uld_ake": uld_ake, "palette_euro": palette_euro, "rayonnage": rayonnage,
    "barriere": barriere, "big_bag": big_bag, "sac_postal": sac_postal, "filet_fret": filet_fret,
    "telephone_bureau": telephone_bureau, "tasse": tasse, "cendrier": cendrier, "tampon": tampon,
    "ecran_crt": ecran_crt, "clavier": clavier, "chariot_colis": chariot_colis,
    "chariot_elevateur": chariot_elevateur, "transpalette": transpalette,
    "ferme": ferme, "poteau": poteau, "chemin_cables": chemin_cables, "porte_sectionnelle": porte_sectionnelle,
    "projecteur_pied": projecteur_pied,
}

if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    for nom in (args or list(TOUS)):
        TOUS[nom]()
