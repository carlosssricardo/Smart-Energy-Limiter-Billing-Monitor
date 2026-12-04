# build_sw.py - Buat platform + aplikasi Vitis dari XSA hasil create_project.tcl
# Jalankan dari folder root repo (Vitis 2026.1):
#   vitis -s scripts/build_sw.py
# Hasil: build/vitis_ws/energy_app/build/energy_app.elf
import os
import shutil
import vitis

REPO      = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
XSA       = os.path.join(REPO, "build", "system_bd_wrapper.xsa")
WORKSPACE = os.path.join(REPO, "build", "vitis_ws")
SRC       = os.path.join(REPO, "ps_app")

PLATFORM  = "zybo_platform"
DOMAIN    = "standalone_ps7_cortexa9_0"
CPU       = "ps7_cortexa9_0"
APP       = "energy_app"

if not os.path.isfile(XSA):
    raise SystemExit(f"XSA tidak ditemukan: {XSA} (jalankan scripts/create_project.tcl dulu)")

# Workspace dibuat ulang agar selalu sinkron dengan XSA terbaru
if os.path.isdir(WORKSPACE):
    shutil.rmtree(WORKSPACE)
os.makedirs(WORKSPACE)

client = vitis.create_client()
client.set_workspace(path=WORKSPACE)

platform = client.create_platform_component(
    name=PLATFORM, hw_design=XSA, os="standalone", cpu=CPU, domain_name=DOMAIN)
platform.build()

xpfm = os.path.join(WORKSPACE, PLATFORM, "export", PLATFORM, PLATFORM + ".xpfm")
app = client.create_app_component(
    name=APP, platform=xpfm, domain=DOMAIN, template="empty_application")
app.import_files(from_loc=SRC, files=["main.c", "energy_monitor.h"], dest_dir_in_cmp="src")
app.build()

elf = os.path.join(WORKSPACE, APP, "build", APP + ".elf")
print("=== Build selesai ===")
print("ELF :", elf, "(ada)" if os.path.isfile(elf) else "(TIDAK ADA - cek log)")
vitis.dispose()
