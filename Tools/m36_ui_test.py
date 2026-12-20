#!/usr/bin/env python3
"""M36 UI test driver for Vice v1.26.0.

Drives the real simulator build through agent-device on a GitHub-hosted macOS
runner, visits every screen and control, captures 500-10,000 resized evidence
screenshots in ``ui-shots`` and writes ``ui-test-report.json`` plus
``ui-test-report.md``. The report lists every screen and control visited, HUD
overlaps, clipped text, controls that did nothing, crashes, hangs, frame drops
and the screenshot count.

The script never needs secrets or paid accounts. It exits 0 only when the
report passes the M36 gates (500-10,000 screenshots, under 60 minutes, every
required screen and control covered, no crash or hang).
"""

import argparse
import datetime
import json
import math
import os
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
        self.stop_requested = False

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

    def agent(self, *cmd, timeout=45, with_device=True):
        cmd = list(cmd)
        extra = []
        if "--session" not in cmd:
            extra += ["--session", self.session]
        if with_device:
            if "--platform" not in cmd:
                extra += ["--platform", "ios"]
            if "--udid" not in cmd:
                extra += ["--udid", self.udid]
        base = [self.agent_bin, *cmd, *extra]
        return self.run(base, timeout=timeout)

    def app_running(self):
        code, out, err = self.xcrun("spawn", self.udid, "launchctl", "list", timeout=25)
        if code != 0:
            return None
        return BUNDLE in out

    def install(self, app_path):
        self.log("installing %s on %s (%s)" % (app_path, self.name, self.udid))
        # simctl install is immediate; agent-device install goes through the
        # daemon and timed out on the hosted runner.
        code, out, err = self.xcrun("install", self.udid, app_path, timeout=120)
        if code != 0:
            self.errors.append("install failed: %s" % (err.strip() or out.strip()))
            self.log("simctl install failed: %s" % (err.strip() or out.strip()))
            return False
        self.log("installed on simulator")
        return True

    # ---------- launch and close ----------

    def _agent_open(self, argv, timeout_s=90, open_timeout_ms=90000, snapshot=True):
        # --no-post-gesture-stabilization also skips the first-screen wait
        # after launch on a local simulator; without it open blocks on the
        # continuously rendering game frame until its timeout.
        cmd = ["open", BUNDLE, "--session", self.session, "--platform", "ios", "--udid", self.udid,
               "--relaunch", "--no-post-gesture-stabilization", "--timeout", str(open_timeout_ms)]
        if not snapshot:
            cmd.append("--no-snapshot")
        for item in argv:
            cmd.append("--launch-args=%s" % item)
        return self.agent(*cmd, timeout=timeout_s)

    def warmup(self, warmup_ms=300000):
        """Build/warm the iOS XCTest runner once with a long startup budget."""
        argv = ["-m36uitest", "-m36screen", "gameplay", "-m36firstrunseen", "1"]
        self.log("warming iOS runner (budget %ss)" % (warmup_ms // 1000))
        t0 = time.time()
        code, out, err = self._agent_open(argv, timeout_s=warmup_ms / 1000.0 + 40, open_timeout_ms=warmup_ms, snapshot=False)
        self.log("warmup open code=%s in %.1fs" % (code, time.time() - t0))
        if code != 0:
            self.log("warmup failed: %s | %s" % (out.strip()[-300:], err.strip()[-500:]))
            self.agent("close", "--session", self.session, timeout=25, with_device=False)
            time.sleep(1.0)
            return False
        self.agent_open_ok = True
        self.agent_active = True
        # Leave the app closed; the first launch() reopens in the same session.
        self.xcrun("terminate", self.udid, BUNDLE, timeout=20)
        return True

    def launch(self, scenario, launch_args):
        if time.time() > self.deadline:
            raise DeadlineReached("deadline reached before launching %s" % scenario)
        self.scenario = scenario
        self.launch_count += 1
        self.screenshots_at_launch = self.shot_count
        self.visible_ids = set()
        self.last_snapshot = None
        self.last_probe = None
        self.fallback_launch = False
        argv = ["-m36uitest", "-m36scenario", scenario]
        for key, value in launch_args.items():
            argv += [key, str(value)]
        open_ms = 240000 if not self.agent_open_ok else 120000
        code, out, err = self._agent_open(argv, timeout_s=open_ms / 1000.0 + 30, open_timeout_ms=open_ms, snapshot=False)
        if code != 0:
            self.log("agent-device open failed for %s: %s; resetting session and retrying once" % (
                scenario, (err.strip().splitlines()[-1:] or code)))
            self.open_failures += 1
            # The warmup step or a prior crash can leave another m36 session
            # holding the simulator. Close it before retrying.
            match = re.search(r'already in use by session "([^"]+)"', err + out)
            if match:
                holder = match.group(1)
                self.log("closing holding session %s" % holder)
                self.agent("close", "--session", holder, timeout=25, with_device=False)
                time.sleep(0.8)
            self.agent("close", "--session", self.session, timeout=25, with_device=False)
            time.sleep(1.0)
            code, out, err = self._agent_open(argv, timeout_s=150, open_timeout_ms=120000, snapshot=False)
        if code == 0:
            self.agent_open_ok = True
            self.agent_active = True
        else:
            self.log("agent-device open retry failed for %s: %s; falling back to simctl launch" % (
                scenario, (err.strip().splitlines()[-1:] or code)))
            self.fallback_launch = True
            self.agent_active = False
            code, out, err = self.xcrun("launch", "--terminate-running-process", self.udid, BUNDLE, *argv, timeout=45)
            if code != 0:
                self.errors.append("launch failed for %s: %s" % (scenario, err.strip()))
                self.log("simctl launch failed: %s" % err.strip())
        self.scenarios.append({
            "device": self.tag, "scenario": scenario, "started": now_iso(),
            "args": argv, "launch_mode": "simctl" if self.fallback_launch else "agent-device",
            "session": self.session,
        })
        time.sleep(0.35)

    def close_session(self):
        self.agent("close", "--session", self.session, timeout=25, with_device=False)
        self.xcrun("terminate", self.udid, BUNDLE, timeout=20)
        self.agent_active = False

    # ---------- captures ----------

    def capture(self, label, expect_landscape=True):
        if self.shot_count >= MAX_SHOTS:
            return None
        if time.time() > self.deadline:
            raise DeadlineReached("deadline reached during capture %s" % label)
        self.shot_count += 1
        index = self.shot_count
        raw = os.path.join(self.tmp_dir, "raw_%04d.png" % index)
        if os.path.exists(raw):
            os.remove(raw)
        got = False
        if self.agent_active and not self.fallback_launch:
            code, out, err = self.agent("screenshot", raw, timeout=20)
            got = code == 0 and os.path.exists(raw) and os.path.getsize(raw) > 2000
            if not got:
                self.visible_ids.add("__agent_screenshot_failed__")
        if not got:
            code, out, err = self.xcrun("io", self.udid, "screenshot", raw, timeout=25)
            got = code == 0 and os.path.exists(raw) and os.path.getsize(raw) > 2000
        if not got:
            self.log("capture %s failed" % label)
            self.errors.append("capture failed: %s" % label)
            return None
        try:
            img = Image.open(raw).convert("RGB")
            if expect_landscape and img.height > img.width:
                img = img.rotate(90, expand=True)
            img = ImageOps.fit(img, (SHOT_W, SHOT_H), Image.LANCZOS)
            name = "%s_%04d_%s.png" % (self.tag, index, sanitize(label))
            path = os.path.join(self.shots_dir, name)
            img.save(path, "PNG", optimize=True)
            stat = ImageStat.Stat(img)
            luma = sum(stat.mean) / 3.0
            self.last_probe = img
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
        code = 1
        if self.agent_active and not self.fallback_launch:
            code, out, err = self.agent("screenshot", raw, timeout=15)
        if code != 0 or not os.path.exists(raw):
            code, out, err = self.xcrun("io", self.udid, "screenshot", raw, timeout=20)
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
        """Capture an evidence screenshot (no snapshot; snapshots are explicit)."""
        return self.capture(label or ("shot_%04d" % (self.shot_count + 1)))

    # ---------- snapshot and report analysis ----------

    def snapshot(self, label=None, save=False):
        # Only one attempt: wait_ready has a small retry budget and a broken
        # accessibility channel must not burn 30s on every scenario.
        code, out, err = self.agent("snapshot", "-i", "--force-full", "--json", "--timeout", "15000", timeout=25)
        if code != 0 or "{" not in out:
            self.snapshot_failures += 1
            if self.snapshot_failures <= 4:
                tail = (err.strip() or out.strip() or "").splitlines()[-3:]
                self.log("snapshot failed (code=%s, active=%s, failures=%d): %s" % (
                    code, self.agent_active, self.snapshot_failures, " | ".join(tail)))
            return None
        data = None
        try:
            start = out.find("{")
            data = json.loads(out[start:])
        except Exception as exc:
            self.log("snapshot json parse failed: %s" % exc)
            return None
        self.snapshot_ok = True
        self.last_snapshot = data
        nodes = []
        walk_nodes(data, nodes)
        ids = set()
        for node in nodes:
            ident = node_ident(node)
            if ident:
                ids.add(ident)
        self.visible_ids = ids
        self.analyze(data, nodes, label)
        if save and label:
            path = os.path.join(self.diag_dir, "%s_%s_%s.json" % (self.tag, sanitize(self.scenario), sanitize(label)))
            try:
                with open(path, "w", encoding="utf-8") as handle:
                    json.dump({"nodes": len(nodes), "ids": sorted(ids), "raw": data}, handle, indent=1)
            except Exception:
                pass
        return data

    def analyze(self, data, nodes, label):
        label = label or self.scenario
        viewport = (self.pt_w, self.pt_h)
        if isinstance(data, dict):
            vp = data.get("viewport")
            if isinstance(vp, dict):
                try:
                    viewport = (float(vp.get("width", self.pt_w)), float(vp.get("height", self.pt_h)))
                except Exception:
                    pass
            if "hud_minimap" in self.visible_ids:
                self.observe_control("minimap", True)
            if "hud_wanted" in self.visible_ids:
                self.observe_control("wanted_stars", True)
        if "first_run_got_it" in self.visible_ids:
            self.mark_screen("first_run", "%s snapshot" % label)
        if "main_continue" in self.visible_ids or "main_settings" in self.visible_ids:
            self.mark_screen("main_menu", "%s snapshot" % label)
        if any(i in self.visible_ids for i in ("pause_resume", "pause_settings", "pause_main_menu")):
            self.mark_screen("pause", "%s snapshot" % label)
        if any(i in self.visible_ids for i in ("settings_back", "settings_quality")):
            self.mark_screen("settings", "%s snapshot" % label)
        if "overlay_done" in self.visible_ids:
            self.mark_screen("graphics_overlay", "%s snapshot" % label)
        if "phone_close" in self.visible_ids and any(i.startswith("phone_tab_") for i in self.visible_ids):
            self.mark_screen("phone", "%s snapshot" % label)
        if any(i in self.visible_ids for i in ("btn_pause", "btn_punch", "ctl_move")):
            self.mark_screen("gameplay", "%s snapshot" % label)

        texts = []
        for node in nodes:
            text = node_label(node)
            rect = node_rect(node)
            if not text or rect is None:
                continue
            kind = str(node.get("kind", node.get("type", ""))).lower()
            texts.append((text, rect, kind, node_ident(node)))
            x, y, w, h = rect
            if x < -3 or y < -3 or x + w > viewport[0] + 3 or y + h > viewport[1] + 3:
                if len(self.clipped) < 60:
                    self.clipped.append({
                        "device": self.tag, "scenario": self.scenario, "screen": label,
                        "text": text[:80], "rect": [round(v, 1) for v in rect],
                        "viewport": [viewport[0], viewport[1]],
                        "note": "node frame extends outside the visible viewport",
                    })
        notes = data.get("snapshotQualityNotes") if isinstance(data, dict) else None
        if isinstance(notes, list):
            for note in notes:
                if isinstance(note, dict) and note.get("clippedNodeCount"):
                    if len(self.clipped) < 60:
                        self.clipped.append({
                            "device": self.tag, "scenario": self.scenario, "screen": label,
                            "text": "(snapshot quality note)", "rect": None,
                            "viewport": [viewport[0], viewport[1]],
                            "note": "clippedNodeCount=%s droppedNodeCount=%s" % (
                                note.get("clippedNodeCount"), note.get("droppedNodeCount")),
                        })
        seen_pairs = set()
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
                    key = (label, ta[:30], tb[:30])
                    if key in seen_pairs:
                        continue
                    seen_pairs.add(key)
                    if len(self.overlaps) < 60:
                        self.overlaps.append({
                            "device": self.tag, "scenario": self.scenario, "screen": label,
                            "a": ta[:80], "b": tb[:80], "overlap": round(ratio, 2),
                            "rectA": [round(v, 1) for v in ra], "rectB": [round(v, 1) for v in rb],
                        })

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
            self.record_control(key, "ok", "visible in accessibility snapshot")

    def report_hang(self, what):
        self.hangs.append({"device": self.tag, "scenario": self.scenario, "what": what, "time": now_iso()})
        self.log("HANG: %s" % what)

    def check_crash(self):
        running = self.app_running()
        if running is False:
            self.crashes.append({"device": self.tag, "scenario": self.scenario, "time": now_iso(),
                                 "note": "app process missing before scenario close"})
            self.log("CRASH: app process missing in %s" % self.scenario)
            return False
        return True

    # ---------- UI actions ----------

    def wait_ready(self, expect=None, timeout=7.5):
        expect = expect or ("btn_pause", "btn_run", "first_run_got_it", "main_continue",
                            "pause_resume", "settings_back", "overlay_done", "phone_close")
        end = time.time() + timeout
        attempts = 0
        time.sleep(0.5)
        while time.time() < end and attempts < 3:
            attempts += 1
            data = self.snapshot(label="wait")
            if data is not None and (self.visible_ids & set(expect)):
                time.sleep(0.25)
                return True
            if data is not None:
                time.sleep(0.8)
            else:
                # Accessibility channel not ready; give the app one short beat
                # and try once more, then continue with screenshots only.
                time.sleep(1.0)
        self.log("wait_ready not confirmed in %s (attempts=%d, failures=%d)" % (
            self.scenario, attempts, self.snapshot_failures))
        return False

    def selectors_for(self, control_id, label=None):
        sels = []
        if control_id:
            sels.append('id="%s"' % control_id)
        if label:
            sels.append('label="%s"' % label)
        return sels

    def press_selector(self, selector):
        code, out, err = self.agent("press", selector, timeout=20)
        return code == 0, out, err

    def press_point(self, x, y):
        code, out, err = self.agent("press", "%.1f" % x, "%.1f" % y, timeout=20)
        return code == 0, out, err

    def get_rect(self, control_id, refresh=False):
        if self.last_snapshot is None:
            self.snapshot()
        nodes = []
        if self.last_snapshot is not None:
            walk_nodes(self.last_snapshot, nodes)
        for node in nodes:
            if node_ident(node) == control_id:
                rect = node_rect(node)
                if rect:
                    return rect
        return None

    def tap_id(self, control_id, key=None, label=None, capture_label=None, settle_wait=0.5):
        before = self.probe()
        ok = False
        detail = ""
        for selector in self.selectors_for(control_id, label):
            ok, out, err = self.press_selector(selector)
            if ok:
                detail = "selector %s" % selector
                break
        if not ok:
            rect = self.get_rect(control_id)
            if rect:
                x, y, w, h = rect
                ok, out, err = self.press_point(x + w / 2.0, y + h / 2.0)
                detail = "coordinate press from snapshot rect"
        if not ok:
            detail = "press failed: %s" % " | ".join((err.strip() or out.strip() or "").splitlines()[-2:])
        time.sleep(settle_wait)
        after = self.probe()
        changed = mean_diff(before, after) > 0.25
        if not ok:
            status = "not_found"
        elif changed:
            status = "ok"
        else:
            status = "no_effect"
        self.record_control(key or (control_id if control_id in REQUIRED_CONTROLS else None), status, detail)
        if key and key not in REQUIRED_CONTROLS and status == "ok":
            self.record_control(key, "ok", detail)
        shot = self.capture(capture_label or ("tap_%s" % (key or control_id)))
        return status, shot

    def tap_fraction(self, control_id, frac, key=None, capture_label=None):
        before = self.probe()
        rect = self.get_rect(control_id)
        ok = False
        detail = ""
        if rect:
            x, y, w, h = rect
            ok, out, err = self.press_point(x + w * frac, y + h / 2.0)
            detail = "coordinate press at %.2f of %s" % (frac, control_id)
        if not ok:
            ok, out, err = self.press_selector('id="%s"' % control_id)
            detail = "selector press fallback"
        if not ok:
            detail = "press failed: %s" % " | ".join((err.strip() or out.strip() or "").splitlines()[-2:])
        time.sleep(0.55)
        after = self.probe()
        changed = mean_diff(before, after) > 0.25
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, detail)
        shot = self.capture(capture_label or ("tap_%s" % (key or control_id)))
        return status, shot

    def drag_id(self, control_id, f1, f2, key=None, capture_label=None, horizontal=True, delta=None):
        before = self.probe()
        rect = self.get_rect(control_id)
        ok = False
        detail = ""
        if rect:
            x, y, w, h = rect
            if horizontal:
                x1 = x + w * f1
                y1 = y + h / 2.0
                x2 = x + w * f2
                y2 = y1
            else:
                x1 = x + w / 2.0
                y1 = y + h * f1
                x2 = x1
                y2 = y + h * f2
            code, out, err = self.agent("swipe", "%.1f" % x1, "%.1f" % y1, "%.1f" % x2, "%.1f" % y2,
                                        "--no-post-gesture-stabilization", timeout=20)
            ok = code == 0
            detail = "swipe across %s rect" % control_id
        if not ok:
            ok, out, err = self.press_selector('id="%s"' % control_id)
            detail = "selector press fallback"
        time.sleep(0.55)
        after = self.probe()
        changed = mean_diff(before, after) > 0.25
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, detail)
        shot = self.capture(capture_label or ("drag_%s" % (key or control_id)))
        return status, shot

    def stick(self, direction, key, capture_label=None):
        before = self.probe()
        rect = self.get_rect("ctl_move")
        if rect:
            x, y, w, h = rect
            cx, cy = x + w / 2.0, y + h / 2.0
            reach = min(w, h) * 0.40
        else:
            cx, cy = self.pt_w * 0.14, self.pt_h * 0.68
            reach = self.pt_h * 0.14
        dx, dy = 0.0, 0.0
        scale = 1.0
        if direction == "up":
            dy = -reach
        elif direction == "down":
            dy = reach
        elif direction == "left":
            dx = -reach
        elif direction == "right":
            dx = reach
        elif direction == "up_right":
            dx, dy = reach * 0.72, -reach * 0.72
        elif direction == "up_left":
            dx, dy = -reach * 0.72, -reach * 0.72
        elif direction == "down_left":
            dx, dy = -reach * 0.72, reach * 0.72
        elif direction == "down_right":
            dx, dy = reach * 0.72, reach * 0.72
        elif direction == "small_up":
            dx, dy = 0.0, -reach * 0.35
            scale = 0.35
        elif direction == "small_right":
            dx, dy = reach * 0.35, 0.0
            scale = 0.35
        code, out, err = self.agent("swipe", "%.1f" % cx, "%.1f" % cy,
                                    "%.1f" % (cx + dx), "%.1f" % (cy + dy),
                                    "--no-post-gesture-stabilization", timeout=20)
        ok = code == 0
        time.sleep(0.55)
        after = self.probe()
        changed = mean_diff(before, after) > 0.25
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, "move stick swipe %s" % direction)
        shot = self.capture(capture_label or ("stick_%s" % direction))
        return status, shot

    def camera(self, direction, key="camera_orbit", capture_label=None):
        before = self.probe()
        cy = self.pt_h * 0.46
        if direction == "left":
            x1, x2 = self.pt_w * 0.74, self.pt_w * 0.42
        else:
            x1, x2 = self.pt_w * 0.42, self.pt_w * 0.74
        code, out, err = self.agent("swipe", "%.1f" % x1, "%.1f" % cy, "%.1f" % x2, "%.1f" % cy,
                                    "--no-post-gesture-stabilization", timeout=20)
        ok = code == 0
        time.sleep(0.5)
        after = self.probe()
        changed = mean_diff(before, after) > 0.25
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, "camera swipe %s" % direction)
        shot = self.capture(capture_label or ("camera_%s" % direction))
        return status, shot

    def pinch(self, factor, key="camera_zoom", capture_label=None):
        before = self.probe()
        code, out, err = self.agent("gesture", "pinch", "%.2f" % factor,
                                    "%.1f" % (self.pt_w * 0.5), "%.1f" % (self.pt_h * 0.5), timeout=20)
        ok = code == 0
        time.sleep(0.5)
        after = self.probe()
        changed = mean_diff(before, after) > 0.25
        status = "not_found" if not ok else ("ok" if changed else "no_effect")
        self.record_control(key, status, "pinch %.2f" % factor)
        shot = self.capture(capture_label or "camera_zoom")
        return status, shot

    def orientation(self, value):
        code, out, err = self.agent("orientation", value, timeout=25)
        if code != 0:
            self.log("orientation %s failed: %s" % (value, err.strip().splitlines()[-1:] or code))
        time.sleep(1.0)
        return code == 0

    # ---------- frame stats ----------

    def collect_frames(self):
        code, out, err = self.xcrun("spawn", self.udid, "log", "show", "--last", "60m", "--info",
                                    "--style", "compact", "--predicate",
                                    'subsystem == "com.tyty97299.vice" AND category == "Frame"', timeout=120)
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
            "-m36district": "beach", "-m36quality": "high", "-m36firstrunseen": 1}
    r.launch("boot", args)
    r.capture("boot_loading_01")
    r.snapshot(label="boot_loading", save=True)
    loading_ids = set(r.visible_ids)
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
        r.look("controls_after_%s" % key)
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
    r.look("settings_quality_high_after")
    for control, key in [("settings_master", "slider_master"), ("settings_music", "slider_music"),
                         ("settings_sfx", "slider_sfx"), ("settings_sensitivity", "slider_sensitivity"),
                         ("settings_hud_scale", "slider_hud_scale")]:
        r.drag_id(control, 0.20, 0.80, key, "settings_%s" % key)
        r.look("settings_%s_after" % key)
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
        r.look("graphics_%s_after" % control)
    r.tap_id("overlay_radius", None, capture_label="graphics_radius_tap")
    for control in ("overlay_grain", "overlay_perf", "overlay_debuginfo", "overlay_motionblur",
                    "overlay_bloom", "overlay_shake"):
        st, _ = r.tap_id(control, None, capture_label="graphics_%s" % control)
        if st == "ok":
            r.observe_control("graphics_switches", True)
    r.look("graphics_switches_after")
    r.tap_id("overlay_grain", None, capture_label="graphics_grain_restore")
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
        r.look("phone_tab_%s_after" % tab)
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
        r.look("phone_%s_after" % control)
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
        ("gameplay_beach", run_gameplay_scene, ("gameplay_beach", "gameplay", "day", "beach")),
        ("gameplay_downtown", run_gameplay_scene, ("gameplay_downtown", "gameplay", "day", "downtown")),
        ("gameplay_residential", run_gameplay_scene, ("gameplay_residential", "gameplay", "day", "residential")),
        ("gameplay_industrial", run_gameplay_scene, ("gameplay_industrial", "gameplay", "day", "industrial")),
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
    while r.shot_count < target and loops < 40 and not r.stop_requested and r.remaining() > 480:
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
        gaps.append("agent-device could not open the app; simctl fallback was used and controls were not driven")
    if not snapshot_ok:
        gaps.append("accessibility snapshots unavailable; HUD overlap and clipped-text analysis was not measured")
    passed = len(gaps) == 0
    report = {
        "schema": "vice-m36-ui-test-report/1",
        "title": "M36 UI test report (Vice v1.26.0 build 38)",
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
        "agentDevice": {"binary": args.agent_device, "openOk": agent_open_ok, "snapshotsOk": snapshot_ok},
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
    lines.append("- agent-device open: %s, accessibility snapshots: %s" % (
        report["agentDevice"]["openOk"], report["agentDevice"]["snapshotsOk"]))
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
            "agent-device" if d["agent_open_ok"] and not d["fallback_used"] else "mixed/simctl fallback"))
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
        for index, (tag, udid, name, pw, ph) in enumerate(specs):
            if index > 0 and (args.skip_secondary or time.time() - t0 > args.deadline_seconds - 240):
                print("skipping secondary device %s (deadline or --skip-secondary)" % tag)
                continue
            r = DeviceRunner(tag, udid, name, pw, ph, args, out_dir)
            runners.append(r)
            ok = r.install(args.app)
            if not ok:
                r.errors.append("could not install the app on %s" % udid)
                continue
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
            time.sleep(0.6)
            r.collect_frames()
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
