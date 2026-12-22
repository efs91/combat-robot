"""Planches 2D des chevaux, rendues depuis les modeles 3D de Rare Earth Road Online :

    blender -b --factory-startup -P tools/chevaux_2d.py -- <dossier des cheval_<n>.glb> <dossier de sortie>

Une planche par cheval : 9 colonnes (0 : a l'arret, 1 a 8 : galop), 3 lignes (profil vers la droite, face, dos).
Le sol est a 90 % de la hauteur de la case (comme _sprite_pose de rpg_view.gd).
"""
import bpy, math, os, sys
from mathutils import Vector
import numpy as np

SRC, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
CASE, PAS, HAUT = 160, 8, math.radians(12)
os.makedirs(OUT, exist_ok=True)
for n in range(1, 6):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(SRC, "cheval_%d.glb" % n))
    sc = bpy.context.scene
    arm = next(o for o in sc.objects if o.type == "ARMATURE")
    meshes = [o for o in sc.objects if o.type == "MESH" and o.users_collection and not o.name.startswith("Icosphere")]
    engines = [e.identifier for e in sc.render.bl_rna.properties["engine"].enum_items]
    sc.render.engine = "BLENDER_EEVEE_NEXT" if "BLENDER_EEVEE_NEXT" in engines else "BLENDER_EEVEE"
    sc.render.film_transparent = True
    sc.render.resolution_x = sc.render.resolution_y = CASE
    sc.view_settings.view_transform = "Standard"
    w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.9, 0.95, 1, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.65
    sun = bpy.data.objects.new("s", bpy.data.lights.new("s", "SUN")); sun.data.energy = 2.6
    sun.rotation_euler = (math.radians(40), math.radians(-25), 0); sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c")); cam.data.type = "ORTHO"; sc.collection.objects.link(cam); sc.camera = cam

    def pose(nom, t):
        a = next(x for x in bpy.data.actions if x.name.split("_")[0].split(".")[0] == nom)
        if arm.animation_data is None: arm.animation_data_create()
        for tr in arm.animation_data.nla_tracks: tr.mute = True
        arm.animation_data.action = a
        if hasattr(a, "slots") and len(a.slots): arm.animation_data.action_slot = a.slots[0]
        f0, f1 = a.frame_range
        f = f0 + (f1 - f0) * t
        sc.frame_set(int(f), subframe=f % 1.0)

    pose("idle", 0.0)
    pts = [o.evaluated_get(bpy.context.evaluated_depsgraph_get()).matrix_world @ Vector(c) for o in meshes
           for c in o.evaluated_get(bpy.context.evaluated_depsgraph_get()).bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)])
    if n == 1: taille = max(hi.y - lo.y, hi.z - lo.z) * 1.32; print("BORNES", tuple(lo), tuple(hi), "taille", taille)
    cam.data.ortho_scale = taille
    mid = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    sheet = np.zeros((CASE * 3, CASE * (PAS + 1), 4), np.float32)
    for li, d in enumerate([Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, -1, 0))]):
        look = (d * math.cos(HAUT) - Vector((0, 0, math.sin(HAUT)))).normalized()
        q = look.to_track_quat("-Z", "Y"); up = q @ Vector((0, 1, 0))
        cam.rotation_euler = q.to_euler(); cam.location = mid + up * 0.4 * taille - look * 10 * taille
        cam.data.clip_end = 40 * taille
        for co in range(PAS + 1):
            pose("idle", 0.0) if co == 0 else pose("canter", (co - 1) / PAS)
            sc.render.filepath = os.path.join(OUT, "_case.png"); bpy.ops.render.render(write_still=True)
            im = bpy.data.images.load(sc.render.filepath, check_existing=False)
            a = np.array(im.pixels[:], np.float32).reshape(CASE, CASE, 4); bpy.data.images.remove(im)
            y = CASE * (2 - li); sheet[y:y + CASE, co * CASE:(co + 1) * CASE] = a
    im = bpy.data.images.new("p", CASE * (PAS + 1), CASE * 3, alpha=True); im.pixels = sheet.ravel().tolist()
    im.filepath_raw = os.path.join(OUT, "cheval_%d.png" % n); im.file_format = "PNG"; im.save()
    print("PLANCHE", n)
os.remove(os.path.join(OUT, "_case.png"))
