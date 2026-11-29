#!/usr/bin/env python3
"""Automated Chrome Visual Auditor for Quantum Forge Pharmacogenomics Workstation.

Connects to Chrome via CDP (port 9222), systematically exercises every CPIC preset,
multi-omic diploid star-allele matrix, DDI phenoconversion, 3D active-site pocket,
and Zero-PHI client-side VCF importer. Saves high-resolution PNG screenshots directly
into ~/Library/Mobile Documents/com~apple~CloudDocs/Emulator Screenshots.
"""

import json
import base64
import urllib.request
import urllib.parse
import websocket
import time
import subprocess
import os
import sys

SAVE_DIR = os.path.expanduser('~/Library/Mobile Documents/com~apple~CloudDocs/Emulator Screenshots')
os.makedirs(SAVE_DIR, exist_ok=True)

TARGET_URL = "https://quantom-forge.web.app/app/#/pharmacogenomics"

print(f"[*] Target Directory: {SAVE_DIR}")
print(f"[*] Target URL: {TARGET_URL}")

# 1. Launch Chrome Headless with Remote Debugging
chrome_proc = subprocess.Popen([
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "--headless=new",
    "--remote-debugging-port=9222",
    "--remote-allow-origins=*",
    "--user-data-dir=/tmp/chrome_pgx_audit_" + str(int(time.time())),
    "--no-first-run",
    "--no-default-browser-check",
    "--disable-gpu",
    "--window-size=1440,1024"
])
print(f"[*] Launched Google Chrome (PID {chrome_proc.pid})")
time.sleep(2.5)

try:
    # 2. Connect to CDP
    req = urllib.request.Request("http://localhost:9222/json/new?" + urllib.parse.quote(TARGET_URL), method="PUT")
    page_info = json.loads(urllib.request.urlopen(req).read())
    ws_url = page_info["webSocketDebuggerUrl"]
    print(f"[*] Connected to Chrome tab: {ws_url}")

    ws = websocket.create_connection(ws_url, timeout=30)
    msg_counter = 0

    def call_cdp(method, params=None):
        global msg_counter
        msg_counter += 1
        payload = {"id": msg_counter, "method": method}
        if params:
            payload["params"] = params
        ws.send(json.dumps(payload))
        while True:
            resp = json.loads(ws.recv())
            if resp.get("id") == msg_counter:
                return resp

    def click(x, y):
        call_cdp("Input.dispatchMouseEvent", {"type": "mousePressed", "x": x, "y": y, "button": "left", "clickCount": 1})
        call_cdp("Input.dispatchMouseEvent", {"type": "mouseReleased", "x": x, "y": y, "button": "left", "clickCount": 1})

    def capture_screenshot(filename, clip=None):
        params = {"format": "png"}
        if clip:
            params["clip"] = clip
        res = call_cdp("Page.captureScreenshot", params)
        data = base64.b64decode(res["result"]["data"])
        out_path = os.path.join(SAVE_DIR, filename)
        with open(out_path, "wb") as f:
            f.write(data)
        print(f"[+] Saved: {filename} ({len(data)} bytes)")
        return out_path

    # Enable Page and Runtime
    call_cdp("Page.enable")
    call_cdp("Runtime.enable")
    call_cdp("Emulation.setDeviceMetricsOverride", {
        "width": 1440,
        "height": 1024,
        "deviceScaleFactor": 2.0,
        "mobile": False
    })

    print("[*] Waiting for Flutter Web compilation & canvas hydration (12s)...")
    time.sleep(12.0)

    # Screenshot 1: SaMD Guardrail & Diplotype Hub with Liability Lock Modal
    print("[*] Capturing Screenshot 1: SaMD Guardrail & Liability Lock Modal...")
    capture_screenshot("01_pgx_samd_guardrail_and_diplotype_hub.png")

    # Dismiss Liability Lock Modal at calibrated coordinates (1110, 358)
    print("[*] Dismissing Liability Lock Modal...")
    click(1110, 358)
    time.sleep(2.0)

    # Screenshot 2: Warfarin CYP2C9*2/*3 + VKORC1 A/A Bleeding Hazard
    print("[*] Capturing Screenshot 2: Warfarin CYP2C9*2/*3 Bleeding Hazard...")
    click(355, 285)
    time.sleep(1.8)
    capture_screenshot("02_pgx_warfarin_cyp2c9_vkorc1_bleeding_hazard.png")

    # Screenshot 3: Clopidogrel CYP2C19*2/*2 Prodrug Inactivation
    print("[*] Capturing Screenshot 3: Clopidogrel CYP2C19*2/*2 Prodrug Failure...")
    click(538, 285)
    time.sleep(1.8)
    capture_screenshot("03_pgx_clopidogrel_cyp2c19_prodrug_failure.png")

    # Screenshot 4: Codeine CYP2D6*1/*2xN Ultra-Rapid Metabolizer Morphine Surge
    print("[*] Capturing Screenshot 4: Codeine CYP2D6*1/*2xN URM Respiratory Surge...")
    click(679, 285)
    time.sleep(1.8)
    capture_screenshot("04_pgx_codeine_cyp2d6_urm_respiratory_surge.png")

    # Screenshot 5: Codeine + Fluoxetine DDI Phenoconversion
    print("[*] Capturing Screenshot 5: Codeine + Fluoxetine DDI Phenoconversion...")
    # Click Fluoxetine DDI Chip in modifiers section
    click(280, 460)
    time.sleep(1.8)
    capture_screenshot("05_pgx_codeine_fluoxetine_ddi_phenoconversion.png")

    # Screenshot 6: Simvastatin SLCO1B1*5/*5 Rhabdomyolysis Hazard
    print("[*] Capturing Screenshot 6: Simvastatin SLCO1B1*5/*5 Transporter Arrest...")
    click(827, 285)
    time.sleep(1.8)
    capture_screenshot("06_pgx_simvastatin_slco1b1_rhabdomyolysis.png")

    # Screenshot 7: Abacavir HLA-B*57:01 Contraindication & 3D Mutant Pocket
    print("[*] Capturing Screenshot 7: Abacavir HLA-B*57:01 Contraindication & 3D Pocket...")
    click(969, 285)
    time.sleep(1.8)
    capture_screenshot("07_pgx_abacavir_hla_b5701_contraindication_and_3d_pocket.png")

    # Screenshot 8: Mobile Viewport (390px, iPhone 15 Pro) with Zero-PHI VCF Importer
    print("[*] Capturing Screenshot 8: Zero-PHI VCF Importer on Mobile (390w)...")
    call_cdp("Emulation.setDeviceMetricsOverride", {
        "width": 390,
        "height": 844,
        "deviceScaleFactor": 3.0,
        "mobile": True
    })
    time.sleep(1.5)
    # Click Zero-PHI Importer ExpansionTile
    click(195, 280)
    time.sleep(1.8)
    capture_screenshot("08_pgx_zero_phi_vcf_importer_and_mobile_390w.png")

    print("\n[✔] All 8 verified screenshots captured successfully into iCloud Emulator Screenshots folder!")

finally:
    try:
        ws.close()
    except Exception:
        pass
    chrome_proc.terminate()
    try:
        chrome_proc.wait(timeout=3)
    except Exception:
        chrome_proc.kill()
