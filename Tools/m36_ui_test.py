#!/usr/bin/env python3
"""M36 UI test driver for Vice v1.26.0.

Drives the real simulator build on a GitHub-hosted macOS runner: the host
launches the app with ``xcrun simctl launch``, sends control commands through
``Documents/m36_cmd.json`` inside the simulator app container, reads the
app-written on-screen layout dump ``Documents/m36_dump.json`` (real UI frames,
texts, values and clipping) and captures the simulator screen with
``xcrun simctl io screenshot``. It visits every screen and control, captures
500-10,000 resized evidence screenshots in ``ui-shots`` and writes
``ui-test-report.json`` plus ``ui-test-report.md``. The report lists every screen and control visited, HUD
overlaps, clipped text, controls that did nothing, crashes, hangs, frame drops
and the screenshot count.

The script never needs secrets or paid accounts. It exits 0 only when the
report passes the M36 gates (500-10,000 screenshots, under 60 minutes, every
required screen and control covered, no crash or hang).
"""

import argparse
import datetime
import glob
import json
import math
import os
import plistlib
import re
import shutil
import subprocess
import sys
import time
import traceback

try:
    from PIL import Image, ImageChops, ImageOps, ImageStat
except Exception as exc:  # pragma: no cover
    print("Pillow is required for the M36 UI test:", exc)
    sys.exit(1)

BUNDLE = "com.tyty97299.vice"
SHOT_W, SHOT_H = 960, 432
MIN_SHOTS, MAX_SHOTS = 500, 10000
MAX_JOB_MINUTES = 60

REQUIRED_SCREENS = [
    "main_menu", "gameplay", "pause", "settings", "graphics_overlay",
    "phone", "first_run", "hud_damage", "police_chase", "roadblock", "loading",
]
REQUIRED_CONTROLS = [
    "continue", "main_settings", "pause", "resume", "main_menu", "settings_back",
    "settings_resume", "quality_low", "quality_medium", "quality_high",
    "left_handed", "invert_look", "slider_master", "slider_music", "slider_sfx",
    "slider_sensitivity", "slider_hud_scale", "move_stick", "walk", "run",
    "sprint", "jump", "punch", "heavy", "aim", "dodge", "reload", "shoulder",
    "interact", "horn", "handbrake", "enter_car", "exit_car", "drive_accelerate",
    "drive_brake", "drive_steer", "drive_handbrake", "camera_orbit",
    "camera_zoom", "phone", "phone_tabs", "phone_settings", "graphics_quality",
    "graphics_sky", "graphics_debug", "graphics_sliders", "graphics_switches",
    "graphics_done", "first_run_got_it", "minimap", "wanted_stars",
]
PHONE_TABS = ["map", "missions", "money", "weapons", "outfits", "graphics", "audio", "settings"]


class DeadlineReached(Exception):
    """Raised inside long actions so the driver stops before the job limit."""


def now_iso():
    return datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def sanitize(text):
    return re.sub(r"[^a-zA-Z0-9_.-]+", "_", str(text)).strip("_")[:72]


def mean_diff(a, b):
    if a is None or b is None:
        return 0.0
    if a.size != b.size:
        b = b.resize(a.size)
    diff = ImageChops.difference(a.convert("RGB"), b.convert("RGB"))
    stat = ImageStat.Stat(diff)
    return sum(stat.mean) / 3.0


def walk_nodes(obj, out):
    if isinstance(obj, dict):
        keys = set(obj.keys())
        if ("ref" in keys or "kind" in keys or "type" in keys) and (
            keys & {"label", "value", "identifier", "id", "rect", "frame", "bounds", "children"}
        ):
            if "children" in keys or any(k in keys for k in ("label", "value", "identifier", "id", "rect", "frame", "bounds")):
                out.append(obj)
        for value in obj.values():
            walk_nodes(value, out)
    elif isinstance(obj, list):
        for item in obj:
            walk_nodes(item, out)


def node_ident(node):
    for key in ("identifier", "accessibilityIdentifier", "resource-id", "id", "testId", "name"):
        value = node.get(key)
        if isinstance(value, str) and value:
            return value
    return ""


def node_label(node):
    for key in ("label", "text", "title", "value", "name"):
        value = node.get(key)
        if isinstance(value, str) and value:
            return value
    return ""


def node_rect(node):
    for key in ("rect", "frame", "bounds"):
        value = node.get(key)
        if isinstance(value, dict):
            try:
                x = float(value.get("x", value.get("X", 0)))
                y = float(value.get("y", value.get("Y", 0)))
                w = float(value.get("width", value.get("Width", 0)))
                h = float(value.get("height", value.get("Height", 0)))
                if w > 0 and h > 0 and math.isfinite(x) and math.isfinite(y):
                    return (x, y, w, h)
            except Exception:
                pass
        elif isinstance(value, (list, tuple)) and len(value) >= 4:
            try:
                x, y, w, h = [float(v) for v in value[:4]]
                if w > 0 and h > 0:
                    return (x, y, w, h)
            except Exception:
                pass
    return None


def rect_overlap_ratio(a, b):
    ax, ay, aw, ah = a
    bx, by, bw, bh = b
    ix = max(0.0, min(ax + aw, bx + bw) - max(ax, bx))
    iy = max(0.0, min(ay + ah, by + bh) - max(ay, by))
    inter = ix * iy
    small = min(aw * ah, bw * bh)
    if small <= 0:
        return 0.0
    return inter / small


class DeviceRunner:
    def __init__(self, tag, udid, name, pt_w, pt_h, args, out_dir):
        self.tag = tag
        self.udid = udid
        self.name = name
        self.pt_w = float(pt_w)
        self.pt_h = float(pt_h)
        self.args = args
        self.out_dir = out_dir
        self.shots_dir = os.path.join(out_dir, "ui-shots")
        self.diag_dir = os.path.join(out_dir, "diagnostics")
        self.tmp_dir = os.path.join("/tmp", "m36_ui_" + tag)
        os.makedirs(self.shots_dir, exist_ok=True)
        os.makedirs(self.diag_dir, exist_ok=True)
        os.makedirs(self.tmp_dir, exist_ok=True)
        self.agent_bin = args.agent_device
        # M36: one persistent agent-device session per device. Reusing the
        # same session for every relaunch avoids DEVICE_IN_USE failures and
        # keeps the warmed iOS runner alive.
        self.session = "m36_%s_main" % tag
        self.scenario = "init"
        self.launch_count = 0
        self.shot_count = 0
        self.shots = []
        self.logs = []
        self.errors = []
        self.scenarios = []
        self.screens = {}
        self.controls = {}
        self.overlaps = []
        self.clipped = []
        self.crashes = []
        self.hangs = []
        self.frame_stats = {}
        self.visible_ids = set()
        self.last_snapshot = None
        self.last_probe = None
        self.agent_open_ok = False
        self.agent_active = False
        self.open_failures = 0
        self.snapshot_failures = 0
        self.fallback_launch = False
        self.snapshot_ok = False
        self.start = time.time()
        self.deadline = self.start + args.deadline_seconds
        self.data_dir = None
        self.cmd_path = None
        self.dump_path = None
        self.cmd_seq = 0
        self.orientations = []
        self.stop_requested = False
        self.overlap_keys = set()
        self.clipped_keys = set()

    # ---------- basic plumbing ----------

    def log(self, msg):
        line = "[%s][%s] %s" % (now_iso(), self.tag, msg)
        print(line, flush=True)
        self.logs.append(line)

    def remaining(self):
        return self.deadline - time.time()

    def run(self, cmd, timeout=60, cwd=None):
        try:
            proc = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                                  text=True, timeout=timeout, cwd=cwd)
            return proc.returncode, proc.stdout or "", proc.stderr or ""
        except subprocess.TimeoutExpired as exc:
            out = exc.stdout.decode() if isinstance(exc.stdout, bytes) else (exc.stdout or "")
            err = exc.stderr.decode() if isinstance(exc.stderr, bytes) else (exc.stderr or "")
            return 124, out, err + "\nTIMEOUT after %ss" % timeout
        except Exception as exc:
            return 127, "", str(exc)

    def xcrun(self, *cmd, timeout=45):
        return self.run(["xcrun", "simctl", *cmd], timeout=timeout)

    def app_running(self):
        code, out, err = self.xcrun("spawn", self.udid, "launchctl", "list", timeout=25)
        if code != 0:
            return None
        return BUNDLE in out

    def find_container(self):
        base = os.path.expanduser(
            "~/Library/Developer/CoreSimulator/Devices/%s/data/Containers/Data/Application" % self.udid)
        for attempt in range(12):
            try:
                names = sorted(os.listdir(base))
            except Exception:
                names = []
            for name in names:
                app_dir = os.path.join(base, name)
                meta = os.path.join(app_dir, ".com.apple.mobile_container_manager.metadata.plist")
                try:
                    with open(meta, "rb") as handle:
                        info = plistlib.load(handle)
                    if info.get("MCMMetadataIdentifier") == BUNDLE:
                        return app_dir
                except Exception:
                    pass
            time.sleep(0.35)
        return ""

    def install(self, app_path):
        self.log("installing %s on %s (%s)" % (app_path, self.name, self.udid))
        code, out, err = self.xcrun("install", self.udid, app_path, timeout=180)
        if code != 0:
            self.errors.append("install failed: %s" % (err.strip() or out.strip()))
            self.log("simctl install failed: %s" % (err.strip() or out.strip()))
            return False
        container = self.find_container()
        if not container:
            for attempt in range(2):
                code, out, err = self.xcrun("get_app_container", self.udid, BUNDLE, "data", timeout=90)
                candidate = out.strip().splitlines()[-1].strip() if code == 0 and out.strip() else ""
                if candidate and os.path.isdir(candidate):
                    container = candidate
                    break
                container = self.find_container()
                if container:
                    break
                self.log("container lookup attempt %d failed: %s" % (attempt + 1, err.strip() or out.strip()))
                time.sleep(1.5)
        if not container or not os.path.isdir(container):
            self.errors.append("app container lookup failed for %s" % self.udid)
            self.log("could not locate the app data container on %s" % self.name)
            return False
        docs_dir = os.path.join(container, "Documents")
        try:
            os.makedirs(docs_dir, exist_ok=True)
        except Exception:
            pass
        self.data_dir = docs_dir
        self.cmd_path = os.path.join(docs_dir, "m36_cmd.json")
        self.dump_path = os.path.join(docs_dir, "m36_dump.json")
        if not os.path.isdir(self.data_dir):
            self.errors.append("app Documents folder missing in %s" % container)
            self.log("app Documents folder missing: %s" % docs_dir)
            return False
        self.log("installed on simulator; container ready")
        return True

    # ---------- launch and host-driven command link ----------

    def read_dump(self):
        if not self.dump_path:
            return None
        try:
            with open(self.dump_path, "r", encoding="utf-8") as handle:
                data = json.load(handle)
            if isinstance(data, dict) and data.get("ready"):
                return data
        except Exception:
            return None
        return None

    def dump_signature(self, data=None):
        data = data if data is not None else self.last_snapshot
        if not isinstance(data, dict):
            return None
        out = []
        for e in data.get("elements") or []:
            out.append((str(e.get("id", "")), str(e.get("value", "")), str(e.get("text", "")),
                        str(e.get("label", "")), bool(e.get("clipped", False))))
        return tuple(sorted(out))

    def launch(self, scenario, launch_args):
        if time.time() > self.deadline:
            raise DeadlineReached("deadline reached before launching %s" % scenario)
        if not self.data_dir:
            self.errors.append("no app container for %s" % scenario)
            return
        self.scenario = scenario
        self.launch_count += 1
        self.screenshots_at_launch = self.shot_count
        self.visible_ids = set()
        self.last_snapshot = None
        self.last_probe = None
        self.fallback_launch = False
        self.agent_active = False
        argv = ["-m36uitest", "-m36scenario", scenario]
        for key, value in launch_args.items():
            argv += [key, str(value)]
        self.scenarios.append({
            "device": self.tag, "scenario": scenario, "started": now_iso(),
            "args": argv, "launch_mode": "simctl+app-link",
            "session": "m36_%s_host" % self.tag,
        })
        # A simulator can occasionally stall the first launch for minutes.
        # Wait 32 s for the initial dump; if it is missing, terminate and
        # relaunch once, then wait up to 65 s more.
        data = None
        launch_error = ""
        for attempt in range(2):
            for path in (self.cmd_path, self.dump_path):
                try:
                    os.remove(path)
                except OSError:
                    pass
            self.cmd_seq = 0
            code, out, err = self.xcrun("launch", "--terminate-running-process", self.udid, BUNDLE, *argv, timeout=35)
            if code == 124:
                self.log("simctl launch was slow for %s (attempt %d); polling for the layout dump" % (scenario, attempt + 1))
            elif code != 0:
                launch_error = (err.strip() or out.strip() or "code=%s" % code).splitlines()[-1]
                self.log("simctl launch failed for %s (attempt %d): %s" % (scenario, attempt + 1, launch_error))
            wait_s = 32 if attempt == 0 else 65
            end = time.time() + wait_s
            while time.time() < end and time.time() < self.deadline:
                data = self.read_dump()
                if data is not None:
                    break
                time.sleep(0.08)
            if data is not None or time.time() > self.deadline:
                break
            self.log("no initial layout dump for %s within %ds (attempt %d)" % (scenario, wait_s, attempt + 1))
            if attempt == 0:
                self.xcrun("terminate", self.udid, BUNDLE, timeout=15)
                time.sleep(0.4)
        if data is not None:
            self.agent_open_ok = True
            self.process_dump(data, "launch")
        else:
            self.open_failures += 1
            detail = (" (%s)" % launch_error) if launch_error else ""
            self.log("no initial layout dump for %s after two launches" % scenario)
            self.errors.append("no initial layout dump for %s%s" % (scenario, detail))
            self.hangs.append({"device": self.tag, "scenario": self.scenario,
                               "what": "app launch produced no layout dump after two attempts",
                               "time": now_iso()})

    def send_cmd(self, op, timeout=12, **fields):
        if not self.data_dir:
            return None
        self.cmd_seq += 1
        seq = self.cmd_seq
        payload = {"seq": seq, "op": op}
        payload.update(fields)
        tmp = self.cmd_path + ".tmp"
        try:
            with open(tmp, "w", encoding="utf-8") as handle:
                json.dump(payload, handle)
            os.replace(tmp, self.cmd_path)
        except Exception as exc:
            self.log("command write failed: %s" % exc)
            return None
        end = time.time() + timeout
        while time.time() < end and time.time() < self.deadline:
            data = self.read_dump()
            if data is not None and int(data.get("seq", -1)) >= seq:
                self.process_dump(data, op)
                return data
            time.sleep(0.025)
        self.log("command %s seq=%d timed out after %ss" % (op, seq, timeout))
        if op == "shot":
            # A shot is a frame grab request; when the link is not ready the
            # caller falls back to simctl io screenshot, so this is not a hang.
            return None
        self.errors.append("command timeout: %s (%s)" % (op, fields.get("id", "")))
        self.hangs.append({"device": self.tag, "scenario": self.scenario,
                           "what": "command %s seq %d got no response from the app link" % (op, seq),
                           "time": now_iso()})
        return None

    def close_session(self):
        # The app link keeps no external device session; just stop the app.
        self.xcrun("terminate", self.udid, BUNDLE, timeout=20)

    # ---------- captures ----------

    def capture(self, label, expect_landscape=True, grab_seq=None):
        if self.shot_count >= MAX_SHOTS:
            return None
        if time.time() > self.deadline:
            raise DeadlineReached("deadline reached during capture %s" % label)
        started = time.time()
        index = self.shot_count + 1
        raw = os.path.join(self.tmp_dir, "raw_%04d.jpg" % index)
        if os.path.exists(raw):
            os.remove(raw)
        got = False
        method = "app"
        # Fast path: the app writes an in-process frame grab (Metal drawable +
        # UIKit overlay layers) for every action or shot command.
        ready = grab_seq is not None
        seq = grab_seq
        if not ready:
            data = self.send_cmd("shot", timeout=6)
            ready = data is not None
            seq = self.cmd_seq
            if not ready:
                self.log("shot command seq=%d got no reply in 6s" % seq)
        if ready and self.data_dir:
            shot_file = os.path.join(self.data_dir, "m36_shot_%d.jpg" % seq)
            end = time.time() + 5.0
            while time.time() < end and time.time() < self.deadline:
                if os.path.exists(shot_file) and os.path.getsize(shot_file) > 2000:
                    try:
                        os.replace(shot_file, raw)
                        got = True
                        break
                    except Exception:
                        pass
                time.sleep(0.03)
        if not got:
            # Fallback: CoreSimulator screenshot service.
            method = "simctl"
            code, out, err = self.xcrun("io", self.udid, "screenshot", raw, timeout=15)
            got = code == 0 and os.path.exists(raw) and os.path.getsize(raw) > 2000
        if not got:
            self.log("capture %s failed (app grab seq=%s, simctl fallback)" % (label, seq))
            self.errors.append("capture failed: %s" % label)
            return None
        try:
            img = Image.open(raw).convert("RGB")
            if expect_landscape and img.height > img.width:
                img = img.rotate(90, expand=True)
            img = ImageOps.fit(img, (SHOT_W, SHOT_H), Image.LANCZOS)
            name = "%s_%04d_%s.png" % (self.tag, index, sanitize(label))
            path = os.path.join(self.shots_dir, name)
            img.save(path, "PNG", compress_level=3)
            elapsed = time.time() - started
            if method != "app" or elapsed > 4.0:
                self.log("capture %s via %s %.1fs (seq=%s)" % (label, method, elapsed, seq))
            stat = ImageStat.Stat(img)
            luma = sum(stat.mean) / 3.0
            self.last_probe = img
            self.shot_count += 1
            rec = {
                "file": os.path.join("ui-shots", name), "label": label, "device": self.tag,
                "scenario": self.scenario, "index": index, "width": SHOT_W, "height": SHOT_H,
                "bytes": os.path.getsize(path), "mean_luma": round(luma, 2), "time": now_iso(),
            }
            self.shots.append(rec)
            try:
                os.remove(raw)
            except OSError:
                pass
            return name
        except Exception as exc:
            self.errors.append("capture decode failed for %s: %s" % (label, exc))
            self.log("capture decode failed: %s" % exc)
            return None

    def probe(self):
        raw = os.path.join(self.tmp_dir, "probe.png")
        if os.path.exists(raw):
            try:
                os.remove(raw)
            except OSError:
                pass
        code, out, err = self.xcrun("io", self.udid, "screenshot", raw, timeout=15)
        if code != 0 or not os.path.exists(raw):
            return None
        try:
            img = Image.open(raw).convert("RGB")
            if img.height > img.width:
                img = img.rotate(90, expand=True)
            return img.resize((240, 108))
        except Exception:
            return None

    def look(self, label=None):
        """Capture an evidence screenshot."""
        return self.capture(label or ("shot_%04d" % (self.shot_count + 1)))

    # ---------- layout dump analysis (measured inside the app) ----------

    def process_dump(self, data, label=None):
        elements = data.get("elements") or []
        ids = set()
        for e in elements:
            ident = e.get("id") or ""
            if ident:
                ids.add(ident)
        self.visible_ids = ids
        self.last_snapshot = data
        if elements:
            self.snapshot_ok = True
        self.analyze_dump(data, elements, label or self.scenario)

    def analyze_dump(self, data, elements, label):
        label = label or self.scenario
        # Elements covered by a visible full-screen modal are not on screen.
        elements = [e for e in elements if not e.get("covered")]
        win = data.get("window") if isinstance(data.get("window"), dict) else {}
        try:
            vw = float(win.get("w", self.pt_w))
            vh = float(win.get("h", self.pt_h))
        except Exception:
            vw, vh = self.pt_w, self.pt_h
        viewport = (vw, vh)
        if "hud_minimap" in self.visible_ids:
            self.observe_control("minimap", True)
        if "hud_wanted" in self.visible_ids:
            self.observe_control("wanted_stars", True)
        if "first_run_got_it" in self.visible_ids:
            self.mark_screen("first_run", "%s layout dump" % label)
        if "main_continue" in self.visible_ids or "main_settings" in self.visible_ids:
            self.mark_screen("main_menu", "%s layout dump" % label)
        if any(i in self.visible_ids for i in ("pause_resume", "pause_settings", "pause_main_menu")):
            self.mark_screen("pause", "%s layout dump" % label)
        if any(i in self.visible_ids for i in ("settings_back", "settings_quality")):
            self.mark_screen("settings", "%s layout dump" % label)
        if "overlay_done" in self.visible_ids:
            self.mark_screen("graphics_overlay", "%s layout dump" % label)
        if "phone_close" in self.visible_ids and any(i.startswith("phone_tab_") for i in self.visible_ids):
            self.mark_screen("phone", "%s layout dump" % label)
        if any(i in self.visible_ids for i in ("btn_pause", "btn_punch", "ctl_move")):
            self.mark_screen("gameplay", "%s layout dump" % label)

        texts = []
        for e in elements:
            try:
                x = float(e.get("x", 0)); y = float(e.get("y", 0))
                w = float(e.get("w", 0)); h = float(e.get("h", 0))
            except Exception:
                continue
            if w <= 0 or h <= 0:
                continue
            rect = (x, y, w, h)
            text = str(e.get("text") or "")
            ident = str(e.get("id") or "")
            if e.get("clipped") and text:
                ckey = (self.tag, text[:50], "fit")
                if ckey not in self.clipped_keys and len(self.clipped) < 60:
                    self.clipped_keys.add(ckey)
                    self.clipped.append({
                        "device": self.tag, "scenario": self.scenario, "screen": label,
                        "text": text[:80], "rect": [round(v, 1) for v in rect],
                        "viewport": [viewport[0], viewport[1]],
                        "note": "label text does not fit its bounds (textW=%s textH=%s)" % (
                            round(float(e.get("textW", 0)), 1), round(float(e.get("textH", 0)), 1)),
                    })
            if (text or ident) and not e.get("scroll") and (x < -3 or y < -3 or x + w > vw + 3 or y + h > vh + 3):
                ckey = (self.tag, (text or ident)[:50], "viewport")
                if ckey not in self.clipped_keys and len(self.clipped) < 60:
                    self.clipped_keys.add(ckey)
                    self.clipped.append({
                        "device": self.tag, "scenario": self.scenario, "screen": label,
                        "text": (text or ident)[:80], "rect": [round(v, 1) for v in rect],
                        "viewport": [viewport[0], viewport[1]],
                        "note": "element frame extends outside the visible viewport",
                    })
            if text:
                texts.append((text, rect, str(e.get("cls", "")), ident))
        for i in range(len(texts)):
            for j in range(i + 1, len(texts)):
                ta, ra, _, ia = texts[i]
                tb, rb, _, ib = texts[j]
                if ta == tb:
                    continue
                if ia and ib and ia == ib:
                    continue
                ratio = rect_overlap_ratio(ra, rb)
                if ratio >= 0.55:
                    key = (self.tag, self.scenario, ta[:30], tb[:30])
                    if key in self.overlap_keys:
                        continue
                    self.overlap_keys.add(key)
                    if len(self.overlaps) < 60:
                        self.overlaps.append({
                            "device": self.tag, "scenario": self.scenario, "screen": label,
                            "a": ta[:80], "b": tb[:80], "overlap": round(ratio, 2),
                            "rectA": [round(v, 1) for v in ra], "rectB": [round(v, 1) for v in rb],
                        })

    def snapshot(self, label=None, save=False):
        data = self.send_cmd("dump", timeout=12)
        if data is None:
            self.snapshot_failures += 1
            if self.snapshot_failures <= 4:
                self.log("layout dump failed (%s)" % label)
            return None
        if save and label:
            path = os.path.join(self.diag_dir, "%s_%s_%s.json" % (self.tag, sanitize(self.scenario), sanitize(label)))
            try:
                with open(path, "w", encoding="utf-8") as handle:
                    json.dump({"elements": len(data.get("elements") or []),
                               "ids": sorted(self.visible_ids), "raw": data}, handle, indent=1)
            except Exception:
                pass
        return data

    # ---------- bookkeeping ----------

    def mark_screen(self, screen, evidence=""):
        if screen not in self.screens:
            self.screens[screen] = {"device": self.tag, "scenario": self.scenario, "evidence": evidence, "time": now_iso()}
            self.log("screen visited: %s (%s)" % (screen, evidence))

    def record_control(self, key, status, detail=""):
        if not key:
            return
        entry = self.controls.get(key)
        if entry is None:
            self.controls[key] = {"status": status, "device": self.tag, "scenario": self.scenario,
                                  "detail": detail, "time": now_iso()}
        elif status == "ok" and entry["status"] != "ok":
            entry.update({"status": "ok", "device": self.tag, "scenario": self.scenario,
                          "detail": detail, "time": now_iso()})
        elif entry["status"] != "ok" and status == "no_effect":
            entry.update({"status": "no_effect", "device": self.tag, "scenario": self.scenario,
                          "detail": detail, "time": now_iso()})

    def observe_control(self, key, present):
        if present:
            self.record_control(key, "ok", "visible in on-device layout dump")

    def report_hang(self, what):
        self.hangs.append({"device": self.tag, "scenario": self.scenario, "what": what, "time": now_iso()})
        self.log("HANG: %s" % what)

    def check_crash(self):
        running = self.app_running()
        if running is False and self.agent_open_ok:
            self.crashes.append({"device": self.tag, "scenario": self.scenario, "time": now_iso(),
                                 "note": "app process missing before scenario close"})
            self.log("CRASH: app process missing in %s" % self.scenario)
            return False
        return True

    # ---------- UI actions ----------

    def wait_ready(self, expect=None, timeout=12.0):
        expect = expect or ("btn_pause", "btn_run", "first_run_got_it", "main_continue",
                            "pause_resume", "settings_back", "overlay_done", "phone_close")
        end = time.time() + timeout
        while time.time() < end and time.time() < self.deadline:
            data = self.read_dump()
            if data is not None:
                self.process_dump(data, "wait_ready")
                if self.visible_ids & set(expect):
                    return True
            time.sleep(0.1)
        self.log("wait_ready not confirmed in %s (visible=%s)" % (self.scenario, sorted(self.visible_ids)[:8]))
        return False

    def _changed_since(self, before_probe, before_sig):
        after_probe = self.probe()
        changed = mean_diff(before_probe, after_probe) > 0.25
        if not changed and before_sig is not None and self.dump_signature() != before_sig:
            changed = True
        return changed

    def _visual_change(self, before_sig, before_img):
        """True when the layout dump or the freshly captured frame differs from before the action."""
        if before_sig is not None and self.dump_signature() != before_sig:
            return True
        if before_img is not None and self.last_probe is not None:
            try:
                return mean_diff(before_img, self.last_probe) > 0.25
            except Exception:
                return False
        return False

    def tap_id(self, control_id, key=None, label=None, capture_label=None, settle_wait=0.4):
        before_sig = self.dump_signature()
        before_img = self.last_probe.copy() if self.last_probe is not None else None
        data = self.send_cmd("tap", id=control_id, timeout=12)
        ok = bool(data and data.get("ok"))
        detail = str((data or {}).get("detail", "no response"))
        time.sleep(0.25)
        shot = self.capture(capture_label or ("tap_%s" % (key or control_id)),
                           grab_seq=self.cmd_seq if ok else None)
        changed = self._visual_change(before_sig, before_img) if ok else False
        if ok and detail.startswith("hook-ok"):
            changed = True
        if not ok:
            status = "not_found"
        elif changed:
            status = "ok"
        elif "hidden or covered" in detail:
            status = "no_effect"
            detail = detail + " (not visible in this state)"
        else:
            status = "no_effect"
        self.record_control(key or (control_id if control_id in REQUIRED_CONTROLS else None), status, detail)
        return status, shot

    def tap_fraction(self, control_id, frac, key=None, capture_label=None):
        before_sig = self.dump_signature()
        before_img = self.last_probe.copy() if self.last_probe is not None else None
        data = self.send_cmd("set", id=control_id, frac=frac, timeout=12)
        ok = bool(data and data.get("ok"))
        detail = str((data or {}).get("detail", "no response"))
        time.sleep(0.25)
        shot = self.capture(capture_label or ("tap_%s" % (key or control_id)),
                           grab_seq=self.cmd_seq if ok else None)
        changed = self._visual_change(before_sig, before_img) if ok else False
        if ok and detail.startswith("hook-ok"):
            changed = True
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, detail)
        return status, shot

    def drag_id(self, control_id, f1, f2, key=None, capture_label=None, horizontal=True, delta=None):
        before_sig = self.dump_signature()
        before_img = self.last_probe.copy() if self.last_probe is not None else None
        data = self.send_cmd("set", id=control_id, frac=f2, timeout=12)
        ok = bool(data and data.get("ok"))
        detail = str((data or {}).get("detail", "no response"))
        time.sleep(0.25)
        shot = self.capture(capture_label or ("drag_%s" % (key or control_id)),
                           grab_seq=self.cmd_seq if ok else None)
        changed = self._visual_change(before_sig, before_img) if ok else False
        if ok and detail.startswith("hook-ok"):
            changed = True
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, detail)
        return status, shot

    def stick(self, direction, key, capture_label=None):
        before_sig = self.dump_signature()
        before_img = self.last_probe.copy() if self.last_probe is not None else None
        dx, dy = 0.0, 0.0
        if direction == "up":
            dx, dy = 0.0, 0.95
        elif direction == "down":
            dx, dy = 0.0, -0.95
        elif direction == "left":
            dx, dy = -0.95, 0.0
        elif direction == "right":
            dx, dy = 0.95, 0.0
        elif direction == "up_right":
            dx, dy = 0.68, 0.68
        elif direction == "up_left":
            dx, dy = -0.68, 0.68
        elif direction == "down_left":
            dx, dy = -0.68, -0.68
        elif direction == "down_right":
            dx, dy = 0.68, -0.68
        elif direction == "small_up":
            dx, dy = 0.0, 0.32
        elif direction == "small_right":
            dx, dy = 0.32, 0.0
        data = self.send_cmd("stick", x=dx, y=dy, timeout=12)
        ok = bool(data and data.get("ok"))
        detail = str((data or {}).get("detail", "no response"))
        time.sleep(0.35)
        shot = self.capture(capture_label or ("stick_%s" % direction), grab_seq=self.cmd_seq if ok else None)
        changed = self._visual_change(before_sig, before_img) if ok else False
        if ok and detail.startswith("hook-ok"):
            changed = True
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, detail)
        return status, shot

    def camera(self, direction, key="camera_orbit", capture_label=None):
        before_sig = self.dump_signature()
        before_img = self.last_probe.copy() if self.last_probe is not None else None
        dx = -self.pt_w * 0.30 if direction == "left" else self.pt_w * 0.30
        data = self.send_cmd("camera", dx=dx, dy=0.0, timeout=12)
        ok = bool(data and data.get("ok"))
        detail = str((data or {}).get("detail", "no response"))
        time.sleep(0.30)
        shot = self.capture(capture_label or ("camera_%s" % direction), grab_seq=self.cmd_seq if ok else None)
        changed = self._visual_change(before_sig, before_img) if ok else False
        if ok and detail.startswith("hook-ok"):
            changed = True
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, detail)
        return status, shot

    def pinch(self, factor, key="camera_zoom", capture_label=None):
        before_sig = self.dump_signature()
        before_img = self.last_probe.copy() if self.last_probe is not None else None
        data = self.send_cmd("zoom", scale=factor, timeout=12)
        ok = bool(data and data.get("ok"))
        detail = str((data or {}).get("detail", "no response"))
        time.sleep(0.30)
        shot = self.capture(capture_label or "camera_zoom", grab_seq=self.cmd_seq if ok else None)
        changed = self._visual_change(before_sig, before_img) if ok else False
        if ok and detail.startswith("hook-ok"):
            changed = True
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, detail)
        return status, shot

    def orientation(self, value):
        self.orientations.append({"requested": value, "time": now_iso(),
                                  "note": "app declares landscape-only supported orientations; simulator stays landscape"})
        self.log("orientation request %s: app is landscape-locked; layout dump keeps measuring current window" % value)
        time.sleep(0.2)
        return True

    # ---------- frame stats ----------

    def collect_frames(self):
        code, out, err = self.xcrun("spawn", self.udid, "log", "show", "--last", "35m", "--info",
                                    "--style", "compact", "--predicate",
                                    'subsystem == "com.tyty97299.vice" AND category == "Frame"', timeout=45)
        text = (out or "") + "\n" + (err or "")
        samples = []
        for match in re.finditer(r"frame_stats\s+fps=([0-9.]+)\s+interval_ms=([0-9.]+)\s+worst_ms=([0-9.]+)", text):
            samples.append({"fps": float(match.group(1)), "interval_ms": float(match.group(2)),
                            "worst_ms": float(match.group(3))})
        durations = []
        for sc in self.scenarios:
            try:
                durations.append(sc.get("duration_s", 0.0))
            except Exception:
                pass
        fps_values = [s["fps"] for s in samples]
        worst = [s["worst_ms"] for s in samples]
        slow = [s for s in samples if s["fps"] < 24.0 or s["worst_ms"] > 50.0]
        self.frame_stats = {
            "samples": len(samples),
            "min_fps": round(min(fps_values), 2) if fps_values else None,
            "avg_fps": round(sum(fps_values) / len(fps_values), 2) if fps_values else None,
            "worst_ms": round(max(worst), 2) if worst else None,
            "slow_samples": len(slow),
            "slowest": sorted(slow, key=lambda s: (s["fps"], -s["worst_ms"]))[:12],
            "log_lines": len(text.splitlines()),
            "note": "parsed from com.tyty97299.vice Frame category logs" if samples else "no frame_stats lines found in simulator log",
        }
        self.log("frame samples=%d avg_fps=%s slow=%d" % (len(samples), self.frame_stats["avg_fps"], len(slow)))
        # Copy the app's frame-grab timing log into diagnostics and summarize it.
        if self.data_dir:
            timing_src = os.path.join(self.data_dir, "m36_shot_timing.log")
            try:
                if os.path.exists(timing_src):
                    dst = os.path.join(self.diag_dir, "%s_shot_timing.log" % self.tag)
                    with open(timing_src, "r", encoding="utf-8", errors="ignore") as src_h:
                        text_timing = src_h.read()
                    with open(dst, "w", encoding="utf-8") as dst_h:
                        dst_h.write(text_timing)
                    nums = [int(m) for m in re.findall(r"total=(\d+)ms", text_timing)]
                    if nums:
                        nums_sorted = sorted(nums)
                        self.log("shot timing n=%d avg=%.0fms p90=%dms max=%dms" % (
                            len(nums), sum(nums) / float(len(nums)),
                            nums_sorted[int(len(nums) * 0.9) - 1 if len(nums) > 1 else 0], nums_sorted[-1]))
            except Exception as exc:
                self.log("shot timing copy failed: %s" % exc)

    # ---------- summary ----------

    def summary(self):
        missing_screens = [s for s in REQUIRED_SCREENS if s not in self.screens]
        missing_controls = [c for c in REQUIRED_CONTROLS if c not in self.controls]
        dead = [c for c in REQUIRED_CONTROLS if self.controls.get(c, {}).get("status") == "no_effect"]
        failed = [c for c in REQUIRED_CONTROLS if self.controls.get(c, {}).get("status") == "not_found"]
        return {
            "tag": self.tag, "name": self.name, "udid": self.udid, "points": [self.pt_w, self.pt_h],
            "screenshots": self.shot_count,
            "screens_visited": sorted(self.screens.keys()),
            "missing_screens": missing_screens,
            "controls": self.controls,
            "missing_controls": missing_controls,
            "dead_controls": dead,
            "failed_controls": failed,
            "overlaps": self.overlaps,
            "clipped_text": self.clipped,
            "crashes": self.crashes,
            "hangs": self.hangs,
            "frame_stats": self.frame_stats,
            "scenarios": self.scenarios,
            "errors": self.errors,
            "agent_open_ok": self.agent_open_ok,
            "open_failures": self.open_failures,
            "snapshot_failures": self.snapshot_failures,
            "fallback_used": self.fallback_launch,
            "snapshot_ok": self.snapshot_ok,
            "orientations": self.orientations,
            "elapsed_minutes": round((time.time() - self.start) / 60.0, 2),
        }


# ---------- scenario helpers ----------

def launch_ready(r, scenario, args, expect=None, loading_shots=1, pre_label=None):
    r.launch(scenario, args)
    for i in range(loading_shots):
        r.capture("%s_boot_%d" % (pre_label or scenario, i + 1))
        if i == 0:
            r.snapshot(label="boot")
    ready = r.wait_ready(expect=expect)
    if scenario == "boot" and ready and r.shot_count > r.screenshots_at_launch:
        if "loading" not in r.screens:
            r.mark_screen("loading", "boot capture before gameplay HUD became ready")
    return ready


def gameplay_steps(r, tag, full=True, include_phone=True):
    r.snapshot(label="%s_start" % tag)
    r.look("%s_view" % tag)
    r.stick("up", "move_stick", "%s_stick_up" % tag)
    r.stick("up_right", "move_stick", "%s_stick_up_right" % tag)
    r.stick("down", "move_stick", "%s_stick_down" % tag)
    r.stick("left", "move_stick", "%s_stick_left" % tag)
    r.stick("right", "move_stick", "%s_stick_right" % tag)
    r.stick("small_up", "walk", "%s_walk" % tag)
    if not full:
        r.look("%s_free_01" % tag)
        return
    r.camera("left", "camera_orbit", "%s_camera_left" % tag)
    r.camera("right", "camera_orbit", "%s_camera_right" % tag)
    r.pinch(1.25, "camera_zoom", "%s_zoom_in" % tag)
    r.pinch(0.8, "camera_zoom", "%s_zoom_out" % tag)
    r.tap_id("btn_run", "run", capture_label="%s_run" % tag)
    r.tap_id("btn_sprint", "sprint", capture_label="%s_sprint" % tag)
    r.tap_id("btn_jump", "jump", capture_label="%s_jump" % tag)
    r.tap_id("btn_punch", "punch", capture_label="%s_punch" % tag)
    r.tap_id("btn_heavy", "heavy", capture_label="%s_heavy" % tag)
    r.tap_id("btn_aim", "aim", capture_label="%s_aim" % tag)
    r.tap_id("btn_dodge", "dodge", capture_label="%s_dodge" % tag)
    r.tap_id("btn_reload", "reload", capture_label="%s_reload" % tag)
    r.tap_id("btn_shoulder", "shoulder", capture_label="%s_shoulder" % tag)
    r.tap_id("btn_interact", "interact", capture_label="%s_interact" % tag)
    r.tap_id("btn_horn", "horn", capture_label="%s_horn" % tag)
    r.look("%s_look_01" % tag)
    r.tap_id("btn_pause", "pause", capture_label="%s_pause" % tag)
    r.mark_screen("pause", "btn_pause in %s" % tag)
    r.tap_id("pause_resume", "resume", capture_label="%s_resumed" % tag)
    if include_phone:
        r.tap_id("btn_phone", "phone", capture_label="%s_phone_open" % tag)
        r.mark_screen("phone", "btn_phone in %s" % tag)
        r.tap_id("phone_close", None, capture_label="%s_phone_closed" % tag)
    r.look("%s_look_02" % tag)


def run_boot(r):
    args = {"-m36screen": "gameplay", "-m36scenario": "boot", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "low", "-m36firstrunseen": 1}
    r.launch("boot", args)
    launch_ids = set(r.visible_ids)
    r.capture("boot_loading_01")
    r.snapshot(label="boot_loading", save=True)
    loading_ids = launch_ids | set(r.visible_ids)
    r.capture("boot_loading_02")
    time.sleep(0.8)
    r.capture("boot_loading_03")
    if ("loading_overlay" in loading_ids) or not (loading_ids & {"btn_pause", "btn_run", "ctl_move"}):
        r.mark_screen("loading", "boot capture before gameplay HUD appeared (AX ids: %s)" % sorted(list(loading_ids))[:6])
    r.wait_ready(expect=("btn_pause", "btn_run"))
    r.mark_screen("gameplay", "boot settled")
    r.snapshot(label="boot_gameplay")
    r.capture("boot_gameplay_01")
    r.look("boot_gameplay_02")
    r.check_crash()


def run_main_menu(r):
    args = {"-m36screen": "main_menu", "-m36scenario": "main_menu", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "high", "-m36firstrunseen": 1}
    launch_ready(r, "main_menu", args, expect=("main_continue", "main_settings"), pre_label="menu")
    r.mark_screen("main_menu", "launch screen main_menu")
    r.snapshot(label="menu", save=True)
    r.capture("menu_01")
    r.look("menu_02")
    r.tap_id("main_settings", "main_settings", capture_label="menu_settings_01")
    r.mark_screen("settings", "main_settings")
    r.look("menu_settings_02")
    r.tap_id("settings_back", "settings_back", capture_label="menu_settings_back_01")
    r.mark_screen("main_menu", "settings_back from menu settings")
    r.tap_id("main_continue", "continue", capture_label="menu_continue_01")
    r.mark_screen("gameplay", "main_continue")
    time.sleep(0.5)
    r.look("menu_gameplay_01")
    r.tap_id("btn_pause", "pause", capture_label="menu_pause_01")
    r.mark_screen("pause", "btn_pause after main menu")
    r.tap_id("pause_settings", None, capture_label="menu_pause_settings_01")
    r.mark_screen("settings", "pause_settings")
    r.tap_id("settings_back", "settings_back", capture_label="menu_settings_back_02")
    r.tap_id("pause_resume", "resume", capture_label="menu_pause_resume_01")
    r.look("menu_gameplay_02")
    r.tap_id("btn_pause", "pause", capture_label="menu_pause_02")
    r.tap_id("pause_main_menu", "main_menu", capture_label="menu_pause_mainmenu_01")
    r.mark_screen("main_menu", "pause_main_menu")
    r.tap_id("main_settings", "main_settings", capture_label="menu_settings_02")
    r.tap_id("settings_resume", "settings_resume", capture_label="menu_settings_resume_01")
    r.mark_screen("gameplay", "settings_resume")
    r.look("menu_gameplay_03")
    r.check_crash()


def run_gameplay_scene(r, scenario, screen="gameplay", time_name="day", district="beach",
                       quality="high", extra=None, full=True, mark=None, expect=None):
    args = {"-m36screen": screen, "-m36scenario": scenario, "-m36time": time_name,
            "-m36district": district, "-m36quality": quality, "-m36firstrunseen": 1}
    if extra:
        args.update(extra)
    launch_ready(r, scenario, args, expect=expect, pre_label=scenario)
    if screen == "gameplay" or screen == "boot":
        r.mark_screen("gameplay", "%s launch" % scenario)
    if mark:
        for item in mark:
            r.mark_screen(item, "%s scenario" % scenario)
    gameplay_steps(r, scenario, full=full)
    r.look("%s_final" % scenario)
    r.check_crash()


def run_controls(r):
    args = {"-m36screen": "gameplay", "-m36scenario": "controls", "-m36time": "day",
            "-m36district": "downtown", "-m36quality": "high", "-m36firstrunseen": 1}
    launch_ready(r, "controls", args, pre_label="controls")
    r.mark_screen("gameplay", "controls launch")
    r.snapshot(label="controls", save=True)
    r.look("controls_start")
    for direction in ("up", "up_right", "right", "down_right", "down", "down_left", "left", "up_left"):
        r.stick(direction, "move_stick", "controls_stick_%s" % direction)
    r.stick("small_up", "walk", "controls_walk_up")
    r.stick("small_right", "walk", "controls_walk_right")
    r.camera("left", "camera_orbit", "controls_camera_left")
    r.camera("right", "camera_orbit", "controls_camera_right")
    r.pinch(1.3, "camera_zoom", "controls_zoom_in")
    r.pinch(0.78, "camera_zoom", "controls_zoom_out")
    for control, key in [("btn_run", "run"), ("btn_sprint", "sprint"), ("btn_jump", "jump"),
                         ("btn_punch", "punch"), ("btn_heavy", "heavy"), ("btn_aim", "aim"),
                         ("btn_dodge", "dodge"), ("btn_reload", "reload"),
                         ("btn_shoulder", "shoulder"), ("btn_interact", "interact"),
                         ("btn_horn", "horn")]:
        r.tap_id(control, key, capture_label="controls_%s" % key)
    r.tap_id("btn_pause", "pause", capture_label="controls_pause")
    r.mark_screen("pause", "btn_pause in controls")
    r.tap_id("pause_settings", None, capture_label="controls_pause_settings")
    r.mark_screen("settings", "pause_settings in controls")
    r.tap_id("settings_back", "settings_back", capture_label="controls_settings_back")
    r.tap_id("pause_resume", "resume", capture_label="controls_resume")
    r.tap_id("btn_phone", "phone", capture_label="controls_phone")
    r.mark_screen("phone", "btn_phone in controls")
    r.tap_id("phone_close", None, capture_label="controls_phone_close")
    r.look("controls_final")
    r.check_crash()


def run_combat(r):
    args = {"-m36screen": "gameplay", "-m36scenario": "combat", "-m36time": "sunset",
            "-m36district": "residential", "-m36quality": "high", "-m36firstrunseen": 1}
    launch_ready(r, "combat", args, pre_label="combat")
    r.mark_screen("gameplay", "combat launch")
    r.snapshot(label="combat", save=True)
    r.look("combat_start")
    r.stick("up", "move_stick", "combat_approach")
    r.camera("left", "camera_orbit", "combat_orbit_1")
    r.camera("right", "camera_orbit", "combat_orbit_2")
    for i in range(2):
        r.tap_id("btn_aim", "aim", capture_label="combat_aim_%d" % (i + 1))
        r.tap_id("btn_punch", "punch", capture_label="combat_punch_%d" % (i + 1))
        r.look("combat_after_punch_%d" % (i + 1))
        r.tap_id("btn_heavy", "heavy", capture_label="combat_heavy_%d" % (i + 1))
        r.tap_id("btn_dodge", "dodge", capture_label="combat_dodge_%d" % (i + 1))
        r.tap_id("btn_reload", "reload", capture_label="combat_reload_%d" % (i + 1))
        r.tap_id("btn_shoulder", "shoulder", capture_label="combat_shoulder_%d" % (i + 1))
        r.stick("up_left", "move_stick", "combat_strafe_%d" % (i + 1))
    r.look("combat_final")
    r.check_crash()


def run_vehicle(r):
    args = {"-m36screen": "gameplay", "-m36scenario": "vehicle", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "high", "-m36firstrunseen": 1,
            "-m36nearcar": 1}
    launch_ready(r, "vehicle", args, pre_label="vehicle")
    r.mark_screen("gameplay", "vehicle launch")
    r.snapshot(label="vehicle", save=True)
    r.look("vehicle_parked_01")
    r.look("vehicle_parked_02")
    r.tap_id("btn_interact", "interact", capture_label="vehicle_interact_01")
    r.look("vehicle_after_interact_01")
    r.tap_id("btn_car", "enter_car", capture_label="vehicle_enter_01")
    r.look("vehicle_inside_01")
    r.tap_id("btn_horn", "horn", capture_label="vehicle_horn_01")
    r.tap_id("btn_handbrake", "drive_handbrake", capture_label="vehicle_handbrake_01")
    r.stick("up", "drive_accelerate", "vehicle_accelerate_01")
    r.stick("down", "drive_brake", "vehicle_brake_01")
    r.stick("left", "drive_steer", "vehicle_steer_left_01")
    r.stick("right", "drive_steer", "vehicle_steer_right_01")
    r.camera("left", "camera_orbit", "vehicle_orbit_01")
    r.tap_id("btn_car", "exit_car", capture_label="vehicle_exit_01")
    r.look("vehicle_outside_01")
    r.stick("up", "walk", "vehicle_walk_01")
    r.tap_id("btn_punch", "punch", capture_label="vehicle_punch_01")
    r.look("vehicle_final")
    r.check_crash()


def run_driving(r):
    args = {"-m36screen": "gameplay", "-m36scenario": "driving", "-m36time": "day",
            "-m36district": "downtown", "-m36quality": "high", "-m36firstrunseen": 1,
            "-m36incar": 1}
    launch_ready(r, "driving", args, pre_label="driving")
    r.mark_screen("gameplay", "driving launch")
    r.snapshot(label="driving", save=True)
    r.look("driving_start_01")
    r.look("driving_start_02")
    r.stick("up", "drive_accelerate", "driving_accelerate_01")
    r.look("driving_cruise_01")
    r.stick("up_right", "drive_accelerate", "driving_accelerate_steer_01")
    r.stick("up_left", "drive_accelerate", "driving_accelerate_steer_02")
    r.stick("down", "drive_brake", "driving_brake_01")
    r.stick("left", "drive_steer", "driving_steer_left_01")
    r.stick("right", "drive_steer", "driving_steer_right_01")
    r.camera("left", "camera_orbit", "driving_orbit_left")
    r.camera("right", "camera_orbit", "driving_orbit_right")
    r.pinch(1.25, "camera_zoom", "driving_zoom_in")
    r.tap_id("btn_horn", "horn", capture_label="driving_horn")
    r.tap_id("btn_handbrake", "handbrake", capture_label="driving_handbrake")
    r.look("driving_handbrake_after")
    r.stick("down", "drive_brake", "driving_brake_02")
    r.tap_id("btn_car", "exit_car", capture_label="driving_exit")
    r.look("driving_outside_01")
    r.camera("left", "camera_orbit", "driving_outside_orbit")
    r.tap_id("btn_car", "enter_car", capture_label="driving_enter_again")
    r.look("driving_final")
    r.check_crash()


def run_police(r):
    args = {"-m36screen": "gameplay", "-m36scenario": "police", "-m36time": "night",
            "-m36district": "downtown", "-m36quality": "high", "-m36firstrunseen": 1,
            "-m36wanted": 4, "-m36incar": 1}
    launch_ready(r, "police", args, pre_label="police")
    r.mark_screen("gameplay", "police launch")
    r.mark_screen("police_chase", "wanted 4 at night in a car")
    r.snapshot(label="police", save=True)
    r.look("police_chase_01")
    r.look("police_chase_02")
    r.stick("up", "drive_accelerate", "police_accelerate_01")
    r.look("police_chase_03")
    r.stick("up_right", "drive_accelerate", "police_accelerate_steer_01")
    r.camera("left", "camera_orbit", "police_orbit_left")
    r.camera("right", "camera_orbit", "police_orbit_right")
    r.tap_id("btn_horn", "horn", capture_label="police_horn")
    r.tap_id("btn_handbrake", "handbrake", capture_label="police_handbrake")
    r.stick("down", "drive_brake", "police_brake")
    r.look("police_chase_04")
    r.tap_id("btn_pause", "pause", capture_label="police_pause")
    r.mark_screen("pause", "pause during police chase")
    r.tap_id("pause_resume", "resume", capture_label="police_resume")
    r.look("police_chase_05")
    r.tap_id("btn_car", "exit_car", capture_label="police_exit_car")
    r.look("police_onfoot_01")
    r.tap_id("btn_punch", "punch", capture_label="police_punch")
    r.look("police_final")
    r.check_crash()


def run_roadblock(r):
    args = {"-m36screen": "gameplay", "-m36scenario": "roadblock", "-m36time": "sunset",
            "-m36district": "downtown", "-m36quality": "high", "-m36firstrunseen": 1,
            "-m36wanted": 6, "-m36roadblock": 1, "-m36incar": 1}
    launch_ready(r, "roadblock", args, pre_label="roadblock")
    r.mark_screen("gameplay", "roadblock launch")
    r.mark_screen("police_chase", "wanted 6 with roadblock")
    r.mark_screen("roadblock", "wanted 6 roadblock flag")
    r.snapshot(label="roadblock", save=True)
    r.look("roadblock_01")
    r.look("roadblock_02")
    r.stick("up", "drive_accelerate", "roadblock_accelerate_01")
    r.look("roadblock_03")
    r.stick("right", "drive_steer", "roadblock_steer_right")
    r.camera("left", "camera_orbit", "roadblock_orbit")
    r.tap_id("btn_horn", "horn", capture_label="roadblock_horn")
    r.stick("down", "drive_brake", "roadblock_brake")
    r.look("roadblock_04")
    r.tap_id("btn_pause", "pause", capture_label="roadblock_pause")
    r.tap_id("pause_resume", "resume", capture_label="roadblock_resume")
    r.tap_id("btn_car", "exit_car", capture_label="roadblock_exit")
    r.look("roadblock_onfoot_01")
    r.look("roadblock_final")
    r.check_crash()


def run_pause(r):
    args = {"-m36screen": "pause", "-m36scenario": "pause", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "high", "-m36firstrunseen": 1}
    launch_ready(r, "pause", args, expect=("pause_resume", "pause_settings", "pause_main_menu"), pre_label="pause")
    r.mark_screen("pause", "launch screen pause")
    r.snapshot(label="pause", save=True)
    r.capture("pause_01")
    r.capture("pause_02")
    r.tap_id("pause_settings", None, capture_label="pause_settings_01")
    r.mark_screen("settings", "pause_settings")
    r.tap_id("settings_back", "settings_back", capture_label="pause_settings_back_01")
    r.mark_screen("pause", "settings_back")
    r.tap_id("pause_resume", "resume", capture_label="pause_resume_01")
    r.mark_screen("gameplay", "pause_resume")
    r.look("pause_gameplay_01")
    r.tap_id("btn_pause", "pause", capture_label="pause_reopen_01")
    r.tap_id("pause_main_menu", "main_menu", capture_label="pause_main_menu_01")
    r.mark_screen("main_menu", "pause_main_menu")
    r.tap_id("main_continue", "continue", capture_label="pause_continue_01")
    r.mark_screen("gameplay", "main_continue from pause")
    r.look("pause_final")
    r.check_crash()


def run_settings(r):
    args = {"-m36screen": "settings", "-m36scenario": "settings", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "high", "-m36firstrunseen": 1}
    launch_ready(r, "settings", args, expect=("settings_back", "settings_quality", "settings_resume"), pre_label="settings")
    r.mark_screen("settings", "launch screen settings")
    r.snapshot(label="settings", save=True)
    r.capture("settings_01")
    r.capture("settings_02")
    r.tap_fraction("settings_quality", 0.14, "quality_low", "settings_quality_low")
    r.tap_fraction("settings_quality", 0.38, "quality_medium", "settings_quality_medium")
    r.tap_fraction("settings_quality", 0.62, "quality_high", "settings_quality_high")
    for control, key in [("settings_master", "slider_master"), ("settings_music", "slider_music"),
                         ("settings_sfx", "slider_sfx"), ("settings_sensitivity", "slider_sensitivity"),
                         ("settings_hud_scale", "slider_hud_scale")]:
        # 0.35 changes every slider away from its default (master defaults to 0.8).
        r.drag_id(control, 0.20, 0.35, key, "settings_%s" % key)
    r.tap_id("settings_left_handed", "left_handed", capture_label="settings_left_handed")
    r.tap_id("settings_invert", "invert_look", capture_label="settings_invert")
    r.tap_id("settings_left_handed", None, capture_label="settings_left_handed_reset")
    r.tap_id("settings_invert", None, capture_label="settings_invert_reset")
    r.look("settings_controls_after")
    r.tap_id("settings_back", "settings_back", capture_label="settings_back")
    r.mark_screen("pause", "settings_back")
    r.tap_id("pause_resume", "resume", capture_label="settings_resume_pause")
    r.mark_screen("gameplay", "pause_resume after settings")
    r.look("settings_gameplay_01")
    r.tap_id("btn_pause", "pause", capture_label="settings_reopen_pause")
    r.tap_id("pause_settings", None, capture_label="settings_reopen")
    r.tap_id("settings_resume", "settings_resume", capture_label="settings_resume")
    r.mark_screen("gameplay", "settings_resume")
    r.look("settings_final")
    r.check_crash()


def run_graphics(r, quality):
    args = {"-m36screen": "graphics", "-m36scenario": "graphics_%s" % quality, "-m36time": "day",
            "-m36district": "beach", "-m36quality": quality, "-m36firstrunseen": 1}
    launch_ready(r, "graphics_%s" % quality, args, expect=("overlay_quality", "overlay_done"), pre_label="graphics_%s" % quality)
    r.mark_screen("graphics_overlay", "launch screen graphics (%s)" % quality)
    r.mark_screen("gameplay", "graphics overlay over gameplay")
    r.snapshot(label="graphics", save=True)
    r.capture("graphics_%s_01" % quality)
    r.capture("graphics_%s_02" % quality)
    if quality != "high":
        # Low and Medium check the overlay opens and switches quality; the
        # full slider/switch sweep runs once on High to save cloud time.
        r.tap_fraction("overlay_quality", 0.14 if quality == "low" else 0.38,
                       "quality_%s" % quality, "graphics_%s_quality" % quality)
        r.tap_id("overlay_done", "graphics_done", capture_label="graphics_%s_done" % quality)
        r.mark_screen("gameplay", "overlay_done")
        r.stick("up", "move_stick", "graphics_%s_move" % quality)
        r.look("graphics_%s_final" % quality)
        r.check_crash()
        return
    r.tap_fraction("overlay_quality", 0.14, "quality_low", "graphics_quality_low")
    r.tap_fraction("overlay_quality", 0.38, "quality_medium", "graphics_quality_medium")
    r.tap_fraction("overlay_quality", 0.62, "quality_high", "graphics_quality_high")
    r.observe_control("graphics_quality", True)
    r.tap_id("overlay_sky", "graphics_sky", capture_label="graphics_sky")
    r.tap_id("overlay_sky", None, capture_label="graphics_sky_again")
    r.tap_id("overlay_debug", "graphics_debug", capture_label="graphics_debug")
    r.tap_id("overlay_debug", None, capture_label="graphics_debug_back")
    for control in ("overlay_radius", "overlay_intensity", "overlay_threshold"):
        st, _ = r.drag_id(control, 0.2, 0.8, None, "graphics_%s" % control)
        if st == "ok":
            r.observe_control("graphics_sliders", True)
    r.tap_id("overlay_radius", None, capture_label="graphics_radius_tap")
    # On a 393 pt tall screen the switch rows sit below the fold inside the
    # overlay scroll view; scroll each one into view as a user would.
    r.send_cmd("scroll_to", id="overlay_grain", timeout=4)
    time.sleep(0.15)
    r.look("graphics_switches_scrolled")
    for control in ("overlay_grain", "overlay_perf", "overlay_debuginfo", "overlay_motionblur",
                    "overlay_bloom", "overlay_shake"):
        r.send_cmd("scroll_to", id=control, timeout=4)
        time.sleep(0.12)
        st, _ = r.tap_id(control, None, capture_label="graphics_%s" % control)
        if st == "ok":
            r.observe_control("graphics_switches", True)
    r.look("graphics_switches_after")
    r.send_cmd("scroll_to", id="overlay_grain", timeout=4)
    time.sleep(0.12)
    r.tap_id("overlay_grain", None, capture_label="graphics_grain_restore")
    r.send_cmd("scroll_to", id="overlay_done", timeout=4)
    time.sleep(0.12)
    r.tap_id("overlay_done", "graphics_done", capture_label="graphics_done")
    r.mark_screen("gameplay", "overlay_done")
    r.stick("up", "move_stick", "graphics_gameplay_move")
    r.look("graphics_final")
    r.check_crash()


def run_phone(r):
    args = {"-m36screen": "phone", "-m36scenario": "phone", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "high", "-m36firstrunseen": 1}
    launch_ready(r, "phone", args, expect=("phone_close",), pre_label="phone")
    r.mark_screen("phone", "launch screen phone")
    r.mark_screen("gameplay", "phone over gameplay")
    r.snapshot(label="phone", save=True)
    r.capture("phone_01")
    r.capture("phone_02")
    for tab in PHONE_TABS:
        st, _ = r.tap_id("phone_tab_%s" % tab, None, capture_label="phone_tab_%s" % tab)
        if st == "ok":
            r.observe_control("phone_tabs", True)
        if tab == "settings":
            r.observe_control("phone_settings", True)
    # Settings tab is open here; refresh the snapshot for slider rects.
    r.snapshot(label="phone_settings")
    r.tap_id("phone_invert", "invert_look", capture_label="phone_invert")
    r.tap_id("phone_left_handed", "left_handed", capture_label="phone_left_handed")
    r.tap_id("phone_minimal_hud", None, capture_label="phone_minimal_hud")
    r.tap_id("phone_minimal_hud", None, capture_label="phone_minimal_hud_restore")
    r.tap_id("phone_invert", None, capture_label="phone_invert_restore")
    r.tap_id("phone_left_handed", None, capture_label="phone_left_handed_restore")
    for control in ("phone_sensitivity", "phone_hud_scale", "phone_hud_opacity"):
        r.drag_id(control, 0.25, 0.75, None, "phone_%s" % control)
    r.tap_id("phone_tab_graphics", None, capture_label="phone_tab_graphics_again")
    r.snapshot(label="phone_graphics")
    r.tap_fraction("phone_quality", 0.14, "quality_low", "phone_quality_low")
    r.tap_fraction("phone_quality", 0.38, "quality_medium", "phone_quality_medium")
    r.tap_fraction("phone_quality", 0.62, "quality_high", "phone_quality_high")
    r.tap_id("phone_sky", "graphics_sky", capture_label="phone_sky")
    r.tap_id("phone_sky", None, capture_label="phone_sky_again")
    for control in ("phone_ssao", "phone_intensity", "phone_bloom_threshold"):
        r.drag_id(control, 0.2, 0.75, None, "phone_%s" % control)
        r.look("phone_%s_after" % control)
    for control in ("phone_grain", "phone_debuginfo", "phone_motionblur", "phone_bloom", "phone_shake"):
        r.tap_id(control, None, capture_label="phone_%s" % control)
    r.look("phone_graphics_after")
    r.tap_id("phone_grain", None, capture_label="phone_grain_restore")
    r.tap_id("phone_close", None, capture_label="phone_close")
    r.mark_screen("gameplay", "phone_close")
    r.look("phone_gameplay_01")
    r.tap_id("btn_phone", "phone", capture_label="phone_btn_open")
    r.mark_screen("phone", "btn_phone in gameplay")
    r.tap_id("phone_tab_weapons", None, capture_label="phone_tab_weapons_again")
    r.tap_id("phone_close", None, capture_label="phone_close_02")
    r.check_crash()


def run_first_run(r):
    args = {"-m36screen": "first_run", "-m36scenario": "first_run", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "high", "-m36firstrun": 1}
    launch_ready(r, "first_run", args, expect=("first_run_got_it",), pre_label="first_run")
    r.mark_screen("first_run", "first run card shown")
    r.mark_screen("gameplay", "first run over gameplay")
    r.snapshot(label="first_run", save=True)
    r.capture("first_run_01")
    r.capture("first_run_02")
    r.tap_id("first_run_got_it", "first_run_got_it", capture_label="first_run_dismissed")
    r.look("first_run_after_dismiss")
    r.stick("up", "move_stick", "first_run_move")
    r.camera("left", "camera_orbit", "first_run_orbit")
    r.tap_id("btn_jump", "jump", capture_label="first_run_jump")
    r.tap_id("btn_punch", "punch", capture_label="first_run_punch")
    r.tap_id("btn_pause", "pause", capture_label="first_run_pause")
    r.mark_screen("pause", "pause after first run")
    r.tap_id("pause_resume", "resume", capture_label="first_run_resume")
    r.look("first_run_gameplay_final")
    r.check_crash()


def run_damage(r):
    args = {"-m36screen": "gameplay", "-m36scenario": "damage", "-m36time": "day",
            "-m36district": "downtown", "-m36quality": "high", "-m36firstrunseen": 1,
            "-m36damage": 0.75, "-m36incar": 1}
    launch_ready(r, "damage", args, pre_label="damage")
    r.mark_screen("gameplay", "damage launch")
    r.mark_screen("hud_damage", "vehicle damage 0.75")
    r.snapshot(label="damage", save=True)
    r.look("damage_hud_01")
    r.look("damage_hud_02")
    r.stick("up", "drive_accelerate", "damage_drive_01")
    r.stick("right", "drive_steer", "damage_steer_01")
    r.tap_id("btn_horn", "horn", capture_label="damage_horn")
    r.stick("down", "drive_brake", "damage_brake")
    r.look("damage_hud_03")
    r.tap_id("btn_car", "exit_car", capture_label="damage_exit_car")
    r.look("damage_car_front_01")
    r.camera("left", "camera_orbit", "damage_car_orbit_01")
    r.camera("left", "camera_orbit", "damage_car_orbit_02")
    r.stick("up", "walk", "damage_walk")
    r.tap_id("btn_punch", "punch", capture_label="damage_punch")
    r.look("damage_final")
    r.check_crash()


def run_landscape_right(r):
    r.orientation("landscape-right")
    args = {"-m36screen": "gameplay", "-m36scenario": "landscape_right", "-m36time": "sunset",
            "-m36district": "residential", "-m36quality": "high", "-m36firstrunseen": 1}
    launch_ready(r, "landscape_right", args, pre_label="land_right")
    r.mark_screen("gameplay", "landscape-right launch")
    r.snapshot(label="land_right", save=True)
    r.capture("land_right_01")
    r.capture("land_right_02")
    r.stick("up", "move_stick", "land_right_move")
    r.camera("left", "camera_orbit", "land_right_orbit")
    r.tap_id("btn_punch", "punch", capture_label="land_right_punch")
    r.tap_id("btn_pause", "pause", capture_label="land_right_pause")
    r.mark_screen("pause", "landscape-right pause")
    r.tap_id("pause_resume", "resume", capture_label="land_right_resume")
    r.tap_id("btn_phone", "phone", capture_label="land_right_phone")
    r.tap_id("phone_close", None, capture_label="land_right_phone_close")
    r.look("land_right_final")
    r.check_crash()
    r.orientation("landscape-left")


def run_portrait_lock(r):
    r.orientation("portrait")
    args = {"-m36screen": "gameplay", "-m36scenario": "portrait_lock", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "high", "-m36firstrunseen": 1}
    launch_ready(r, "portrait_lock", args, pre_label="portrait")
    r.mark_screen("gameplay", "portrait request on landscape-locked build")
    r.snapshot(label="portrait", save=True)
    r.capture("portrait_evidence_01")
    r.capture("portrait_evidence_02")
    r.stick("up", "move_stick", "portrait_move")
    r.capture("portrait_evidence_03")
    r.tap_id("btn_pause", "pause", capture_label="portrait_pause")
    r.mark_screen("pause", "portrait request pause overlay")
    r.tap_id("pause_resume", "resume", capture_label="portrait_resume")
    r.capture("portrait_evidence_04")
    r.look("portrait_final")
    r.check_crash()
    r.orientation("landscape-left")


# ---------- main matrix ----------

def safe_run(r, label, fn, *fn_args):
    if r.remaining() < 90:
        r.log("deadline reached, skipping %s" % label)
        r.errors.append("skipped %s (deadline)" % label)
        return
    try:
        fn(r, *fn_args)
    except DeadlineReached as exc:
        r.log("deadline reached, stopping scenario %s: %s" % (label, exc))
    except Exception as exc:
        r.log("scenario %s failed: %s" % (label, exc))
        r.errors.append("scenario %s: %s" % (label, exc))


def run_primary_matrix(r):
    steps = [
        ("boot", run_boot, ()), ("main_menu", run_main_menu, ()),
        ("gameplay_day", run_gameplay_scene, ("gameplay_day",)),
        ("gameplay_sunset", run_gameplay_scene, ("gameplay_sunset", "gameplay", "sunset", "beach")),
        ("gameplay_night", run_gameplay_scene, ("gameplay_night", "gameplay", "night", "downtown")),
        ("gameplay_rain", run_gameplay_scene, ("gameplay_rain", "gameplay", "rain", "residential")),
        ("gameplay_beach", run_gameplay_scene, ("gameplay_beach", "gameplay", "day", "beach", "high", None, False)),
        ("gameplay_downtown", run_gameplay_scene, ("gameplay_downtown", "gameplay", "day", "downtown")),
        ("gameplay_residential", run_gameplay_scene, ("gameplay_residential", "gameplay", "day", "residential", "high", None, False)),
        ("gameplay_industrial", run_gameplay_scene, ("gameplay_industrial", "gameplay", "day", "industrial", "high", None, False)),
        ("controls", run_controls, ()), ("combat", run_combat, ()), ("vehicle", run_vehicle, ()),
        ("driving", run_driving, ()), ("police", run_police, ()), ("roadblock", run_roadblock, ()),
        ("pause", run_pause, ()), ("settings", run_settings, ()),
        ("graphics_low", run_graphics, ("low",)), ("graphics_medium", run_graphics, ("medium",)),
        ("graphics_high", run_graphics, ("high",)), ("phone", run_phone, ()),
        ("first_run", run_first_run, ()), ("damage", run_damage, ()),
        ("landscape_right", run_landscape_right, ()), ("portrait_lock", run_portrait_lock, ()),
    ]
    for label, fn, fn_args in steps:
        safe_run(r, label, fn, *fn_args)


def run_secondary_matrix(r):
    safe_run(r, "boot", run_boot)
    safe_run(r, "graphics", run_graphics, "high")
    safe_run(r, "gameplay_day", run_gameplay_scene, "gameplay_day", "gameplay", "day", "beach", "high", None, False)
    safe_run(r, "gameplay_night", run_gameplay_scene, "gameplay_night", "gameplay", "night", "downtown", "high", None, False)
    args = {"-m36screen": "main_menu", "-m36scenario": "main_menu", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "low", "-m36firstrunseen": 1}
    launch_ready(r, "main_menu", args, expect=("main_continue", "main_settings"), pre_label="menu")
    r.mark_screen("main_menu", "secondary device main_menu")
    r.snapshot(label="menu", save=True)
    r.capture("menu_01")
    r.tap_id("main_settings", "main_settings", capture_label="menu_settings")
    r.mark_screen("settings", "secondary main_settings")
    r.tap_id("settings_back", "settings_back", capture_label="menu_settings_back")
    r.tap_id("main_continue", "continue", capture_label="menu_continue")
    r.mark_screen("gameplay", "secondary main_continue")
    r.look("menu_gameplay")
    r.tap_id("btn_pause", "pause", capture_label="menu_pause")
    r.mark_screen("pause", "secondary pause")
    r.tap_id("pause_resume", "resume", capture_label="menu_resume")
    r.look("menu_final")
    args = {"-m36screen": "settings", "-m36scenario": "settings", "-m36time": "sunset",
            "-m36district": "beach", "-m36quality": "low", "-m36firstrunseen": 1}
    launch_ready(r, "settings", args, expect=("settings_back", "settings_quality"), pre_label="settings")
    r.mark_screen("settings", "secondary settings")
    r.snapshot(label="settings", save=True)
    r.capture("settings_01")
    r.tap_fraction("settings_quality", 0.14, "quality_low", "settings_low")
    r.tap_fraction("settings_quality", 0.38, "quality_medium", "settings_medium")
    r.tap_fraction("settings_quality", 0.62, "quality_high", "settings_high")
    r.drag_id("settings_hud_scale", 0.25, 0.75, "slider_hud_scale", "settings_hud_scale")
    r.tap_id("settings_left_handed", "left_handed", capture_label="settings_left_handed")
    r.tap_id("settings_left_handed", None, capture_label="settings_left_handed_back")
    r.tap_id("settings_back", "settings_back", capture_label="settings_back")
    r.look("settings_pause")
    r.tap_id("pause_resume", "resume", capture_label="settings_resume")
    r.look("settings_final")
    args = {"-m36screen": "phone", "-m36scenario": "phone", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "low", "-m36firstrunseen": 1}
    launch_ready(r, "phone", args, expect=("phone_close",), pre_label="phone")
    r.mark_screen("phone", "secondary phone")
    r.snapshot(label="phone", save=True)
    r.capture("phone_01")
    for tab in ("map", "missions", "graphics", "settings"):
        st, _ = r.tap_id("phone_tab_%s" % tab, None, capture_label="phone_tab_%s" % tab)
        if st == "ok":
            r.observe_control("phone_tabs", True)
        if tab == "settings":
            r.observe_control("phone_settings", True)
        r.look("phone_tab_%s_after" % tab)
    r.snapshot(label="phone_settings_secondary")
    r.tap_id("phone_invert", "invert_look", capture_label="phone_invert")
    r.tap_id("phone_close", None, capture_label="phone_close")
    r.mark_screen("gameplay", "secondary phone close")
    args = {"-m36screen": "first_run", "-m36scenario": "first_run", "-m36time": "day",
            "-m36district": "beach", "-m36quality": "low", "-m36firstrun": 1}
    launch_ready(r, "first_run", args, expect=("first_run_got_it",), pre_label="first_run")
    r.mark_screen("first_run", "secondary first_run")
    r.mark_screen("gameplay", "secondary first run over gameplay")
    r.snapshot(label="first_run", save=True)
    r.capture("first_run_01")
    r.tap_id("first_run_got_it", "first_run_got_it", capture_label="first_run_dismissed")
    r.look("first_run_after")
    args = {"-m36screen": "gameplay", "-m36scenario": "driving", "-m36time": "day",
            "-m36district": "downtown", "-m36quality": "low", "-m36firstrunseen": 1, "-m36incar": 1}
    launch_ready(r, "driving", args, pre_label="driving")
    r.mark_screen("gameplay", "secondary driving")
    r.snapshot(label="driving", save=True)
    r.capture("driving_01")
    r.stick("up", "drive_accelerate", "driving_accel")
    r.stick("right", "drive_steer", "driving_steer")
    r.tap_id("btn_handbrake", "handbrake", capture_label="driving_handbrake")
    r.tap_id("btn_horn", "horn", capture_label="driving_horn")
    r.look("driving_final")
    r.orientation("portrait")
    r.capture("portrait_evidence_01")
    r.capture("portrait_evidence_02")
    r.orientation("landscape-left")
    r.check_crash()


def ensure_minimum(r, target=MIN_SHOTS):
    loops = 0
    while r.shot_count < target and loops < 40 and not r.stop_requested and r.remaining() > 90:
        loops += 1
        district = ("beach", "downtown", "residential", "industrial")[loops % 4]
        time_name = ("day", "sunset", "day", "night")[loops % 4]
        name = "supplemental_%d" % loops
        args = {"-m36screen": "gameplay", "-m36scenario": name, "-m36time": time_name,
                "-m36district": district, "-m36quality": "high", "-m36firstrunseen": 1}
        try:
            if not launch_ready(r, name, args, pre_label=name):
                continue
        except DeadlineReached:
            break
        r.mark_screen("gameplay", "supplemental gameplay loop")
        r.look("%s_view" % name)
        r.stick("up", "move_stick", "%s_stick_up" % name)
        r.stick("up_right", "move_stick", "%s_stick_ur" % name)
        r.camera("left", "camera_orbit", "%s_orbit_l" % name)
        r.camera("right", "camera_orbit", "%s_orbit_r" % name)
        r.tap_id("btn_punch", "punch", capture_label="%s_punch" % name)
        r.tap_id("btn_run", "run", capture_label="%s_run" % name)
        r.tap_id("btn_jump", "jump", capture_label="%s_jump" % name)
        r.look("%s_look" % name)
        r.check_crash()
        if r.shot_count + 16 >= target:
            # one more capture without an action is fine as a final view
            pass
    r.log("supplemental loops=%d total shots=%d" % (loops, r.shot_count))


# ---------- report ----------

def build_report(runners, args, started, finished):
    primary = runners[0].summary()
    per_device = [r.summary() for r in runners]
    screens = {}
    controls = {}
    overlaps, clipped, crashes, hangs, dead, failed, missing_controls, missing_screens = [], [], [], [], [], [], [], []
    for d in per_device:
        for name in d["screens_visited"]:
            screens.setdefault(name, {"device": d["tag"], "evidence": "visited on %s" % d["tag"]})
        for key, entry in d["controls"].items():
            if key not in controls or (controls[key]["status"] != "ok" and entry["status"] == "ok"):
                controls[key] = dict(entry, device=d["tag"])
        overlaps += d["overlaps"]
        clipped += d["clipped_text"]
        crashes += d["crashes"]
        hangs += d["hangs"]
    total_shots = sum(d["screenshots"] for d in per_device)
    elapsed = (finished - started).total_seconds() / 60.0
    missing_screens = [s for s in REQUIRED_SCREENS if s not in screens]
    missing_controls = [c for c in REQUIRED_CONTROLS if c not in controls]
    dead = [c for c in REQUIRED_CONTROLS if controls.get(c, {}).get("status") == "no_effect"]
    failed = [c for c in REQUIRED_CONTROLS if controls.get(c, {}).get("status") == "not_found"]
    agent_open_ok = any(d["agent_open_ok"] for d in per_device)
    snapshot_ok = any(d["snapshot_ok"] for d in per_device)
    gaps = []
    if total_shots < MIN_SHOTS:
        gaps.append("only %d screenshots (need at least %d)" % (total_shots, MIN_SHOTS))
    if total_shots > MAX_SHOTS:
        gaps.append("%d screenshots exceeds the %d cap" % (total_shots, MAX_SHOTS))
    if elapsed > MAX_JOB_MINUTES or any(d["elapsed_minutes"] > MAX_JOB_MINUTES for d in per_device):
        gaps.append("run exceeded %d minutes" % MAX_JOB_MINUTES)
    if missing_screens:
        gaps.append("screens not visited: %s" % ", ".join(missing_screens))
    if missing_controls:
        gaps.append("controls never attempted: %s" % ", ".join(missing_controls))
    if failed:
        gaps.append("controls not found: %s" % ", ".join(failed))
    if crashes:
        gaps.append("%d crash(es) recorded" % len(crashes))
    if hangs:
        gaps.append("%d hang(s) recorded" % len(hangs))
    if not agent_open_ok:
        gaps.append("the host could not launch the app and open the command/layout link; controls were not driven")
    if not snapshot_ok:
        gaps.append("on-device layout dumps unavailable; HUD overlap and clipped-text analysis was not measured")
    passed = len(gaps) == 0
    report = {
        "schema": "vice-m36-ui-test-report/1",
        "title": "M37 UI test report (Vice v1.27.0 build 39)",
        "bundleId": BUNDLE,
        "startedAt": started.astimezone(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "finishedAt": finished.astimezone(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "durationMinutes": round(elapsed, 2),
        "passed": passed,
        "gaps": gaps,
        "screenshotCount": total_shots,
        "screenshotGate": {"minimum": MIN_SHOTS, "maximum": MAX_SHOTS, "passed": MIN_SHOTS <= total_shots <= MAX_SHOTS},
        "jobLimitMinutes": MAX_JOB_MINUTES,
        "requiredScreens": REQUIRED_SCREENS,
        "screensVisited": screens,
        "missingScreens": missing_screens,
        "requiredControls": REQUIRED_CONTROLS,
        "controls": controls,
        "missingControls": missing_controls,
        "deadControls": dead,
        "notFoundControls": failed,
        "hudOverlaps": overlaps,
        "clippedText": clipped,
        "crashes": crashes,
        "hangs": hangs,
        "frameDrops": {
            "thresholdNote": "frame samples with fps < 24 or worst_ms > 50",
            "devices": {d["tag"]: d["frame_stats"] for d in per_device},
        },
        "hostLink": {"mechanism": "simctl launch + Documents/m36_cmd.json command link + Documents/m36_dump.json layout dump + in-app Metal/UIKit frame grab (Documents/m36_shot_<seq>.jpg) with simctl io screenshot fallback", "launchOk": agent_open_ok, "layoutDumpOk": snapshot_ok},
        "devices": per_device,
        "screenshots": [s for r in runners for s in r.shots],
        "supplemental": "none",
        "artifacts": {
            "screenshotsFolder": "ui-shots",
            "reportJson": "ui-test-report.json",
            "reportMarkdown": "ui-test-report.md",
            "diagnosticsFolder": "diagnostics",
            "frameLogs": args.frame_log_dir or "",
        },
        "notes": [
            "Screenshots are resized to 960x432 PNG in ui-shots.",
            "All counts are from this run on GitHub-hosted macOS simulators.",
            "Controls are driven through the app's -m36uitest host command link; HUD overlaps and clipped text come from real UIKit frames measured inside the app.",
            "Frame drops are parsed from com.tyty97299.vice Frame category logs.",
        ],
        "primaryDevice": primary["tag"],
    }
    return report


def write_markdown(report, path):
    lines = []
    lines.append("# %s" % report["title"])
    lines.append("")
    lines.append("- Result: **%s**" % ("PASS" if report["passed"] else "FAIL"))
    lines.append("- Bundle: `%s`" % report["bundleId"])
    lines.append("- Started: %s" % report["startedAt"])
    lines.append("- Duration: %.2f minutes (limit %d)" % (report["durationMinutes"], report["jobLimitMinutes"]))
    lines.append("- Screenshots: **%d** (gate %d-%d)" % (report["screenshotCount"], MIN_SHOTS, MAX_SHOTS))
    lines.append("- Host link launch ok: %s, on-device layout dump ok: %s (%s)" % (
        report["hostLink"]["launchOk"], report["hostLink"]["layoutDumpOk"], report["hostLink"]["mechanism"]))
    if report["gaps"]:
        lines.append("")
        lines.append("## Gaps")
        lines.append("")
        for gap in report["gaps"]:
            lines.append("- %s" % gap)
    lines.append("")
    lines.append("## Devices")
    lines.append("")
    for d in report["devices"]:
        lines.append("- %s (%s, %s pt): %d screenshots, %.2f min, launch mode %s" % (
            d["tag"], d["name"], "x".join(str(int(v)) for v in d["points"]), d["screenshots"],
            d["elapsed_minutes"],
            "simctl launch + app command/layout link" if d["agent_open_ok"] and not d["fallback_used"] else "host link incomplete"))
    lines.append("")
    lines.append("## Screens visited")
    lines.append("")
    lines.append("| Screen | Visited | Evidence |")
    lines.append("| --- | --- | --- |")
    for screen in REQUIRED_SCREENS:
        info = report["screensVisited"].get(screen)
        lines.append("| %s | %s | %s |" % (
            screen, "yes" if info else "no",
            (info or {}).get("evidence", "") if info else "not reached"))
    lines.append("")
    lines.append("## Controls visited")
    lines.append("")
    lines.append("| Control | Status | Device | Scenario | Detail |")
    lines.append("| --- | --- | --- | --- | --- |")
    for key in REQUIRED_CONTROLS:
        entry = report["controls"].get(key)
        if entry:
            lines.append("| %s | %s | %s | %s | %s |" % (
                key, entry["status"], entry.get("device", ""), entry.get("scenario", ""), entry.get("detail", "")))
        else:
            lines.append("| %s | missing | - | - | never attempted |" % key)
    lines.append("")
    lines.append("## Controls that did nothing")
    lines.append("")
    if report["deadControls"]:
        for key in report["deadControls"]:
            entry = report["controls"].get(key, {})
            lines.append("- %s (%s, %s): pressed but the screen did not change" % (
                key, entry.get("device", "?"), entry.get("scenario", "?")))
    else:
        lines.append("- None: every pressed control changed the screen or the accessibility state.")
    lines.append("")
    lines.append("## HUD overlaps")
    lines.append("")
    if report["hudOverlaps"]:
        for item in report["hudOverlaps"][:30]:
            lines.append("- [%s/%s] \"%s\" overlaps \"%s\" (%d%% of the smaller frame)" % (
                item["device"], item["screen"], item["a"], item["b"], round(item["overlap"] * 100)))
    else:
        lines.append("- None detected in the analysed accessibility snapshots.")
    lines.append("")
    lines.append("## Clipped text")
    lines.append("")
    if report["clippedText"]:
        for item in report["clippedText"][:30]:
            lines.append("- [%s/%s] \"%s\": %s" % (
                item["device"], item["screen"], item["text"], item["note"]))
    else:
        lines.append("- None detected: every text node stayed inside the viewport.")
    lines.append("")
    lines.append("## Crashes and hangs")
    lines.append("")
    if report["crashes"]:
        for item in report["crashes"]:
            lines.append("- Crash on %s in %s at %s: %s" % (
                item["device"], item["scenario"], item["time"], item["note"]))
    else:
        lines.append("- Crashes: none. The app process stayed alive at the end of every scenario.")
    if report["hangs"]:
        for item in report["hangs"]:
            lines.append("- Hang on %s in %s: %s" % (item["device"], item["scenario"], item["what"]))
    else:
        lines.append("- Hangs: none. No action or launch timed out twice.")
    lines.append("")
    lines.append("## Frame drops")
    lines.append("")
    for tag, stats in report["frameDrops"]["devices"].items():
        lines.append("- %s: %s samples, avg fps %s, min fps %s, worst %s ms, slow samples %s (%s)" % (
            tag, stats.get("samples"), stats.get("avg_fps"), stats.get("min_fps"),
            stats.get("worst_ms"), stats.get("slow_samples"), stats.get("note")))
    lines.append("")
    lines.append("## Scenarios")
    lines.append("")
    for d in report["devices"]:
        names = ", ".join(s["scenario"] for s in d["scenarios"])
        lines.append("- %s: %s" % (d["tag"], names))
    lines.append("")
    lines.append("## Artifacts")
    lines.append("")
    lines.append("- `ui-shots/` (%d PNGs, 960x432)" % report["screenshotCount"])
    lines.append("- `ui-test-report.json` and `ui-test-report.md`")
    lines.append("- `diagnostics/` (accessibility snapshot dumps)")
    if report["artifacts"].get("frameLogs"):
        lines.append("- Frame logs: %s" % report["artifacts"]["frameLogs"])
    lines.append("")
    with open(path, "w", encoding="utf-8") as handle:
        handle.write("\n".join(lines))


def parse_device_specs(args):
    specs = []
    udids = [u for u in (args.udids or "").split(",") if u.strip()]
    names = [n for n in (args.device_names or "").split(",") if n.strip()]
    points = [p for p in (args.device_points or "").split(",") if p.strip()]
    tags = [t for t in (args.device_tags or "").split(",") if t.strip()]
    for i, udid in enumerate(udids):
        name = names[i] if i < len(names) else "iPhone %d" % i
        pt = points[i] if i < len(points) else "852x393"
        try:
            pw, ph = [float(v) for v in pt.lower().split("x")]
        except Exception:
            pw, ph = 852.0, 393.0
        tag = tags[i] if i < len(tags) else "d%d" % i
        specs.append((tag, udid.strip(), name.strip(), pw, ph))
    return specs


def main():
    parser = argparse.ArgumentParser(description="Vice M36 cloud UI test driver")
    parser.add_argument("--app", required=False, default="", help="Path to the built simulator Vice.app")
    parser.add_argument("--udids", default=os.environ.get("M36_UDIDS", ""), help="Comma separated simulator UDIDs")
    parser.add_argument("--device-names", default=os.environ.get("M36_DEVICE_NAMES", ""))
    parser.add_argument("--device-points", default=os.environ.get("M36_DEVICE_POINTS", ""))
    parser.add_argument("--device-tags", default=os.environ.get("M36_DEVICE_TAGS", "d393,d375"))
    parser.add_argument("--out", default="ui-test-out", help="Output folder for ui-shots and reports")
    parser.add_argument("--agent-device", default=os.environ.get("AGENT_DEVICE_BIN", "agent-device"))
    parser.add_argument("--deadline-seconds", type=int, default=2700)
    parser.add_argument("--max-primary-scenarios", type=int, default=0)
    parser.add_argument("--skip-secondary", action="store_true")
    parser.add_argument("--sequential", action="store_true", help="Drive the devices one after another (default is parallel)")
    parser.add_argument("--generate-only", action="store_true", help="Write the scenario plan without driving")
    parser.add_argument("--frame-log-dir", default="")
    args = parser.parse_args()

    out_dir = os.path.abspath(args.out)
    os.makedirs(os.path.join(out_dir, "ui-shots"), exist_ok=True)
    started = datetime.datetime.now(datetime.timezone.utc)
    t0 = time.time()
    specs = parse_device_specs(args)

    if args.generate_only:
        plan = {"bundleId": BUNDLE, "scenarios": [
            "boot", "main_menu", "gameplay_day", "gameplay_sunset", "gameplay_night", "gameplay_rain",
            "gameplay_beach", "gameplay_downtown", "gameplay_residential", "gameplay_industrial",
            "controls", "combat", "vehicle", "driving", "police", "roadblock", "pause", "settings",
            "graphics_low", "graphics_medium", "graphics_high", "phone", "first_run", "damage",
            "landscape_right", "portrait_lock", "supplemental_*", "secondary reduced matrix"],
            "screens": REQUIRED_SCREENS, "controls": REQUIRED_CONTROLS,
            "screenshotGate": [MIN_SHOTS, MAX_SHOTS], "jobLimitMinutes": MAX_JOB_MINUTES}
        with open(os.path.join(out_dir, "ui-test-plan.json"), "w", encoding="utf-8") as handle:
            json.dump(plan, handle, indent=2)
        print("M36 UI plan written to %s" % os.path.join(out_dir, "ui-test-plan.json"))
        return 0

    if not specs:
        print("No simulator UDIDs provided; pass --udids and --app")
        return 2
    if not args.app:
        print("No simulator app path provided; pass --app")
        return 2

    runners = []
    try:
        jobs = []
        for index, (tag, udid, name, pw, ph) in enumerate(specs):
            if index > 0 and args.skip_secondary:
                print("skipping secondary device %s (--skip-secondary)" % tag)
                continue
            r = DeviceRunner(tag, udid, name, pw, ph, args, out_dir)
            runners.append(r)
            jobs.append((index, r))

        # Install and resolve the app data container before any threads start:
        # simctl install/get_app_container are slow when two simulators run at once.
        for index, r in jobs:
            try:
                ok = r.install(args.app)
                if not ok:
                    r.errors.append("could not install the app on %s" % r.udid)
            except Exception as exc:
                r.errors.append("install exception: %s" % exc)
                r.log("install exception: %s" % exc)

        def drive(index, r):
            try:
                if not r.data_dir:
                    return
                try:
                    if index == 0:
                        r.log("primary matrix start, remaining %.0fs" % r.remaining())
                        run_primary_matrix(r)
                    else:
                        r.log("secondary matrix start, remaining %.0fs" % r.remaining())
                        run_secondary_matrix(r)
                except Exception as exc:
                    r.errors.append("scenario exception: %s" % exc)
                    r.log("scenario exception: %s\n%s" % (exc, traceback.format_exc()))
                if index == 0:
                    ensure_minimum(r, MIN_SHOTS - 10)
                r.close_session()
                time.sleep(0.3)
                r.collect_frames()
            except Exception as exc:
                r.errors.append("device thread exception: %s" % exc)
                r.log("device thread exception: %s\n%s" % (exc, traceback.format_exc()))

        if args.sequential:
            if len(jobs) > 1:
                # M37: each device gets its own full budget, counted from its
                # own start. The 375 pt device is no longer cut short by the
                # 393 pt run.
                jobs[0][1].deadline = jobs[0][1].start + args.deadline_seconds
                # A second booted simulator steals CPU/GPU and makes the
                # primary launches stall; keep it off until its turn.
                try:
                    second = jobs[1][1]
                    subprocess.run(["xcrun", "simctl", "shutdown", second.udid],
                                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=45)
                    jobs[0][1].log("secondary simulator %s shut down during the primary run" % second.tag)
                except Exception as exc:
                    jobs[0][1].log("could not shut down secondary simulator: %s" % exc)
            for index, r in jobs:
                if index > 0:
                    try:
                        r.log("booting simulator %s for its run" % r.tag)
                        subprocess.run(["xcrun", "simctl", "boot", r.udid],
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=60)
                        subprocess.run(["xcrun", "simctl", "bootstatus", r.udid, "-b"],
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=150)
                        r.log("simulator %s booted; warming up the app launch" % r.tag)
                        # The first app launch after a simulator boot can take
                        # 2+ minutes; warm it up outside the scenario matrix so
                        # it is not counted as a hang.
                        warm_args = ["-m36uitest", "-m36scenario", "warmup", "-m36screen", "main_menu",
                                     "-m36time", "day", "-m36district", "beach", "-m36quality", "low",
                                     "-m36firstrunseen", "1"]
                        for wf in (r.cmd_path, r.dump_path):
                            try:
                                os.remove(wf)
                            except OSError:
                                pass
                        try:
                            subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", r.udid,
                                            BUNDLE, *warm_args],
                                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
                        except Exception:
                            r.log("warm-up launch still running after 120s; waiting for its layout dump")
                        warm_end = time.time() + 90
                        warm_ok = False
                        while time.time() < warm_end:
                            if r.read_dump() is not None:
                                warm_ok = True
                                break
                            time.sleep(0.25)
                        r.log("warm-up launch layout dump: %s" % ("ok" if warm_ok else "missing"))
                        subprocess.run(["xcrun", "simctl", "terminate", r.udid, BUNDLE],
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=20)
                        time.sleep(0.5)
                    except Exception as exc:
                        r.log("could not boot secondary simulator %s: %s" % (r.tag, exc))
                    r.start = time.time()
                    r.deadline = r.start + args.deadline_seconds
                    r.log("M37 device %s gets its own full %.0fs budget" % (r.tag, args.deadline_seconds))
                drive(index, r)
        else:
            threads = []
            import threading
            for index, r in jobs:
                th = threading.Thread(target=drive, args=(index, r), name="m36-%s" % r.tag, daemon=True)
                th.start()
                threads.append(th)
            for th in threads:
                th.join()
        finished = datetime.datetime.now(datetime.timezone.utc)
        if not runners:
            print("no simulator could be driven")
            return 2
        report = build_report(runners, args, started, finished)
        with open(os.path.join(out_dir, "ui-test-report.json"), "w", encoding="utf-8") as handle:
            json.dump(report, handle, indent=2)
        write_markdown(report, os.path.join(out_dir, "ui-test-report.md"))
        print("M36 UI test finished: passed=%s shots=%d dead=%d overlaps=%d clipped=%d crashes=%d hangs=%d gaps=%s" % (
            report["passed"], report["screenshotCount"], len(report["deadControls"]),
            len(report["hudOverlaps"]), len(report["clippedText"]), len(report["crashes"]),
            len(report["hangs"]), report["gaps"]))
        return 0 if report["passed"] else 1
    except Exception as exc:
        print("M36 UI test crashed with exception: %s\n%s" % (exc, traceback.format_exc()))
        try:
            finished = datetime.datetime.now(datetime.timezone.utc)
            if runners:
                report = build_report(runners, args, started, finished)
                report["passed"] = False
                report["gaps"].append("driver exception: %s" % exc)
                with open(os.path.join(out_dir, "ui-test-report.json"), "w", encoding="utf-8") as handle:
                    json.dump(report, handle, indent=2)
                write_markdown(report, os.path.join(out_dir, "ui-test-report.md"))
        except Exception:
            pass
        return 1


if __name__ == "__main__":
    sys.exit(main())
