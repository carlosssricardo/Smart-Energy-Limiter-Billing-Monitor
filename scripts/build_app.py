# build_app.py - Build ulang HANYA aplikasi setelah mengubah ps_app/main.c
# Jalankan dari folder root repo:  vitis -s scripts/build_app.py
import os
import shutil
import vitis

REPO      = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORKSPACE = os.path.join(REPO, "build", "vitis_ws")
SRC       = os.path.join(REPO, "ps_app")
APP       = "energy_app"

dst = os.path.join(WORKSPACE, APP, "src")
if not os.path.isdir(dst):
    raise SystemExit("Workspace belum ada - jalankan scripts/build_sw.py dulu")
for f in ("main.c", "energy_monitor.h"):
    shutil.copy2(os.path.join(SRC, f), os.path.join(dst, f))

client = vitis.create_client()
client.set_workspace(path=WORKSPACE)
client.get_component(name=APP).build()
vitis.dispose()
