"""
PyroSight Flask Backend Server
Runs YOLOv8m + sensor fusion pipeline on the laptop webcam and serves:

  GET  /current-risk           -> JSON  { risk_level, risk_score, scenario, detections }
  GET  /video-feed             -> MJPEG stream with full detection HUD
  GET  /frame                  -> single JPEG (for frame-polling clients)
  GET  /alerts                 -> JSON  { alerts: [...] }  last 50 events
  GET  /set-scenario/<name>    -> switch sensor scenario
  GET  /status                 -> { status, scenarios }

Run from inside the Fire-and-Smoke-Detection folder:
    python server.py
"""

import os
import threading
import time
import warnings
from collections import deque
from datetime import datetime

import cv2
import joblib
import numpy as np
import pandas as pd
from flask import Flask, Response, jsonify
from flask_cors import CORS
from ultralytics import YOLO

warnings.filterwarnings('ignore')

# ── Paths (relative to this file's location) ──────────────────────────────────
BASE_DIR   = os.path.dirname(os.path.abspath(__file__))
MODEL_PATH = os.path.join(BASE_DIR, 'final_best.pt')
PIPE_PATH  = os.path.join(BASE_DIR, 'fire_fusion_pipeline.joblib')

# ── Detection thresholds ──────────────────────────────────────────────────────
FIRE_CONF        = 0.55
SMOKE_CONF       = 0.65
SIZE_THRESH      = 0.02
SENSOR_THRESH    = 0.5
FUSION_EMERGENCY = 0.75
FUSION_WARNING   = 0.40

# ── Sensor scenarios (simulated — no real hardware needed) ───────────────────
SCENARIOS = {
    'normal': {
        'temperature': 22.0, 'humidity': 45.0, 'gas': 50.0,  'smoke': 10.0,  'flame': 0,
        'Va': 220.0, 'Vb': 220.0, 'Vc': 220.0, 'Ia': 2.0,  'Ib': 2.0,  'Ic': 2.0,  'source': 0,
    },
    'early_fire': {
        'temperature': 45.0, 'humidity': 65.0, 'gas': 250.0, 'smoke': 150.0, 'flame': 0,
        'Va': 215.0, 'Vb': 215.0, 'Vc': 215.0, 'Ia': 3.5,  'Ib': 3.5,  'Ic': 3.5,  'source': 0,
    },
    'fire': {
        'temperature': 70.0, 'humidity': 80.0, 'gas': 500.0, 'smoke': 400.0, 'flame': 1,
        'Va': 200.0, 'Vb': 200.0, 'Vc': 200.0, 'Ia': 8.0,  'Ib': 8.0,  'Ic': 8.0,  'source': 0,
    },
    'electrical': {
        'temperature': 35.0, 'humidity': 40.0, 'gas': 100.0, 'smoke': 50.0,  'flame': 0,
        'Va': 180.0, 'Vb': 250.0, 'Vc': 220.0, 'Ia': 15.0, 'Ib': 15.0, 'Ic': 15.0, 'source': 1,
    },
}

# ── OpenCV colours (BGR) ──────────────────────────────────────────────────────
C_SAFE  = (80, 200, 80)
C_WARN  = (0, 180, 255)
C_HIGH  = (0, 100, 255)
C_EMER  = (0, 0, 255)
C_WHITE = (240, 240, 240)
C_GRAY  = (120, 120, 130)
C_DARK  = (25, 25, 35)
C_PANEL = (18, 20, 28)
C_ACCNT = (0, 180, 255)

# ── Shared state (all writes/reads guarded by _lock) ──────────────────────────
_lock          = threading.Lock()
_current_frame = None          # latest annotated frame as JPEG bytes
_current_risk  = {
    'risk_level': 'Loading...',
    'risk_score': 0.0,
    'scenario':   'normal',
    'detections': {'fire': 0, 'smoke': 0},
}
_alerts   = deque(maxlen=50)   # ring buffer of detection events
_scenario = 'normal'

# ── Load models ───────────────────────────────────────────────────────────────
print('=' * 55)
print('  PyroSight Backend Server')
print('=' * 55)
print('\n[1/2] Loading camera model (YOLOv8m)...')
_camera_model = YOLO(MODEL_PATH)
print('      final_best.pt  — ready')

print('[2/2] Loading sensor fusion pipeline...')
_pipe    = joblib.load(PIPE_PATH)
_imputer = _pipe['imputer']
_scaler  = _pipe['scaler']
_router  = _pipe['router']
_feats   = _pipe['feat_order']
_limits  = _pipe['limits']
print('      fire_fusion_pipeline.joblib  — ready\n')

# ── Sensor ML prediction ──────────────────────────────────────────────────────
def _predict_sensor(readings: dict) -> float:
    try:
        row = pd.DataFrame([{c: readings.get(c, np.nan) for c in _feats}])
        Xr  = _scaler.transform(_imputer.transform(row.values))
        try:
            return float(_router.predict_proba(Xr)[0, 1])
        except Exception:
            pass
        probs = [float(m.predict_proba(Xr)[0, 1])
                 for m in _pipe.get('base_models', {}).values()
                 if hasattr(m, 'predict_proba')]
        if probs:
            return float(np.mean(probs))
    except Exception:
        pass
    # Rule-based fallback
    t = readings.get('temperature', 0)
    g = readings.get('gas', 0)
    s = readings.get('smoke', 0)
    f = readings.get('flame', 0)
    return min((0.3 if t >= 50 else 0) + (0.3 if g >= 400 else 0) +
               (0.2 if s >= 300 else 0) + (0.2 if f >= 1 else 0), 1.0)

# ── CLAHE frame enhancement ───────────────────────────────────────────────────
def _enhance(frame):
    lab = cv2.cvtColor(frame, cv2.COLOR_BGR2LAB)
    l, a, b = cv2.split(lab)
    l = cv2.createCLAHE(clipLimit=3.0, tileGridSize=(8, 8)).apply(l)
    return cv2.cvtColor(cv2.merge([l, a, b]), cv2.COLOR_LAB2BGR)

# ── HUD drawing ───────────────────────────────────────────────────────────────
def _draw_hud(frame, status, reason, s_col, sensor_prob, cam_fire, cam_smoke,
              fusion_scr, n_fire, n_smoke, boxes_info, scenario):
    h, w = frame.shape[:2]

    def _bar(label, val, bx, by, bw=130, bh=9, col=C_SAFE):
        cv2.putText(frame, label, (bx, by - 4),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.30, C_GRAY, 1, cv2.LINE_AA)
        cv2.rectangle(frame, (bx, by), (bx + bw, by + bh), C_DARK, -1)
        cv2.rectangle(frame, (bx, by),
                      (bx + int(bw * min(max(val, 0.0), 1.0)), by + bh), col, -1)
        cv2.putText(frame, f'{val:.0%}', (bx + bw + 4, by + bh),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.32, col, 1, cv2.LINE_AA)

    # ── Header ──
    ov = frame.copy()
    cv2.rectangle(ov, (0, 0), (w, 68), C_PANEL, -1)
    cv2.addWeighted(ov, 0.88, frame, 0.12, 0, frame)
    cv2.putText(frame, 'PyroSight  |  AI Fire & Smoke Detection',
                (12, 24), cv2.FONT_HERSHEY_DUPLEX, 0.58, C_WHITE, 1, cv2.LINE_AA)
    cv2.putText(frame,
                f'Fusion: Sensor ML + YOLOv8m  |  Scenario: {scenario.upper()}  |  {datetime.now().strftime("%H:%M:%S")}',
                (12, 48), cv2.FONT_HERSHEY_SIMPLEX, 0.32, C_GRAY, 1, cv2.LINE_AA)
    cv2.line(frame, (0, 68), (w, 68), C_ACCNT, 1)

    # ── Emergency red pulse ──
    if status == 'EMERGENCY':
        pulse = int(abs(np.sin(time.time() * 5)) * 60)
        p_ov = frame.copy()
        cv2.rectangle(p_ov, (0, 68), (w, h - 128), (0, 0, pulse + 30), -1)
        cv2.addWeighted(p_ov, 0.20, frame, 0.80, 0, frame)

    # ── Bottom panel ──
    ov2 = frame.copy()
    cv2.rectangle(ov2, (0, h - 128), (w, h), C_PANEL, -1)
    cv2.addWeighted(ov2, 0.90, frame, 0.10, 0, frame)
    cv2.line(frame, (0, h - 128), (w, h - 128), C_ACCNT, 1)

    py = h - 128

    # Status text
    ts = cv2.getTextSize(status, cv2.FONT_HERSHEY_DUPLEX, 0.88, 2)[0]
    cv2.putText(frame, status, (w // 2 - ts[0] // 2, py + 28),
                cv2.FONT_HERSHEY_DUPLEX, 0.88, s_col, 2, cv2.LINE_AA)
    rs = cv2.getTextSize(reason, cv2.FONT_HERSHEY_SIMPLEX, 0.33, 1)[0]
    cv2.putText(frame, reason, (w // 2 - rs[0] // 2, py + 46),
                cv2.FONT_HERSHEY_SIMPLEX, 0.33, C_GRAY, 1, cv2.LINE_AA)

    # ── Progress bars ──
    by = py + 62
    sen_col = (C_EMER if sensor_prob > 0.75 else
               C_HIGH if sensor_prob > 0.5  else
               C_WARN if sensor_prob > 0.25 else C_SAFE)
    _bar('SENSOR', sensor_prob, 12, by, col=sen_col)

    cam_val = (1.0 if (cam_fire and cam_smoke) else
               0.7 if cam_fire else
               0.5 if cam_smoke else 0.0)
    cam_col = (C_EMER if cam_val >= 0.9 else
               C_HIGH if cam_val >= 0.6 else
               C_WARN if cam_val >= 0.4 else C_SAFE)
    _bar('CAMERA', cam_val, 12, by + 22, col=cam_col)

    fus_col = (C_EMER if fusion_scr >= 0.75 else
               C_HIGH if fusion_scr >= 0.5  else
               C_WARN if fusion_scr >= 0.25 else C_SAFE)
    fx = w // 2 - 65
    _bar('FUSION SCORE', fusion_scr, fx, by, col=fus_col)
    # Threshold markers on fusion bar
    cv2.line(frame, (fx + int(130 * FUSION_WARNING),   by - 2),
                    (fx + int(130 * FUSION_WARNING),   by + 11), C_WARN, 1)
    cv2.line(frame, (fx + int(130 * FUSION_EMERGENCY), by - 2),
                    (fx + int(130 * FUSION_EMERGENCY), by + 11), C_EMER, 1)

    # ── Live sensor readings (right side) ──
    rx, ry = w - 180, py + 54
    cv2.putText(frame, 'LIVE SENSORS', (rx, ry),
                cv2.FONT_HERSHEY_SIMPLEX, 0.30, C_ACCNT, 1, cv2.LINE_AA)
    rd = SCENARIOS[scenario]
    for i, (k, lim, unit) in enumerate([
            ('temperature', 50, 'C'), ('gas', 400, ''),
            ('smoke', 300, ''),       ('flame', 1, '')]):
        v   = rd.get(k, 0)
        col = C_HIGH if v >= lim else C_SAFE
        cv2.putText(frame, f'{k.title()}: {v:.0f}{unit}',
                    (rx, ry + (i + 1) * 16),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.28, col, 1, cv2.LINE_AA)

    # ── Fire / smoke counters ──
    cnt_col = C_EMER if n_fire > 0 else C_WARN if n_smoke > 0 else C_GRAY
    cv2.putText(frame, f'Fire: {n_fire}   Smoke: {n_smoke}',
                (w // 2 - 60, py + 70),
                cv2.FONT_HERSHEY_SIMPLEX, 0.38, cnt_col, 1, cv2.LINE_AA)

    # ── Bounding boxes ──
    for x1, y1, x2, y2, lbl, conf, cls in boxes_info:
        col = C_EMER if cls == 0 else C_WARN
        cv2.rectangle(frame, (x1, y1), (x2, y2), col, 2)
        txt = f'{lbl} {conf:.0%}'
        tw, th = cv2.getTextSize(txt, cv2.FONT_HERSHEY_SIMPLEX, 0.45, 1)[0]
        cv2.rectangle(frame, (x1, y1 - th - 8), (x1 + tw + 6, y1), col, -1)
        cv2.putText(frame, txt, (x1 + 3, y1 - 4),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.45, C_WHITE, 1, cv2.LINE_AA)

    return frame

# ── Main detection loop (background thread) ───────────────────────────────────
def _detection_loop():
    cap = cv2.VideoCapture(0)
    if not cap.isOpened():
        print('ERROR: Cannot open webcam. Check that no other app is using it.')
        return

    cap.set(cv2.CAP_PROP_FRAME_WIDTH,  1280)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 720)
    print('Webcam opened. Detection running...\n')

    prev_risk = 'Low Risk'

    while True:
        ret, frame = cap.read()
        if not ret:
            time.sleep(0.05)
            continue

        with _lock:
            scenario = _scenario
        readings = SCENARIOS[scenario]

        # ── Sensor prediction ──
        sensor_prob = _predict_sensor(readings)

        # ── Camera detection ──
        enhanced    = _enhance(frame)
        results     = _camera_model.predict(enhanced, conf=0.3, verbose=False, imgsz=416)[0]

        cam_fire = cam_smoke = False
        n_fire = n_smoke = 0
        boxes_info = []
        frame_area = frame.shape[0] * frame.shape[1]

        if results.boxes is not None and len(results.boxes) > 0:
            for box in results.boxes:
                cls  = int(box.cls)
                conf = float(box.conf)
                x1, y1, x2, y2 = [int(v) for v in box.xyxy[0].tolist()]
                if ((x2 - x1) * (y2 - y1)) / frame_area < SIZE_THRESH:
                    continue  # ignore tiny detections (candles, reflections)
                lbl = 'FIRE' if cls == 0 else 'SMOKE'
                boxes_info.append((x1, y1, x2, y2, lbl, conf, cls))
                if cls == 0 and conf >= FIRE_CONF:
                    cam_fire = True
                    n_fire  += 1
                elif cls == 1 and conf >= SMOKE_CONF:
                    cam_smoke = True
                    n_smoke  += 1

        # ── Fusion (50% sensor + 50% camera) ──
        cam_score  = (1.0 if (cam_fire and cam_smoke) else
                      0.7 if cam_fire else
                      0.5 if cam_smoke else 0.0)
        fusion_scr = sensor_prob * 0.5 + cam_score * 0.5

        # ── Risk classification ──
        if fusion_scr >= FUSION_EMERGENCY:
            risk_level = 'High Risk'
            status, reason, s_col = 'EMERGENCY', 'Both sensor & camera confirm fire!', C_EMER
        elif fusion_scr >= FUSION_WARNING:
            if sensor_prob >= SENSOR_THRESH and (cam_fire or cam_smoke):
                risk_level = 'High Risk'
                status, reason, s_col = 'HIGH ALERT', 'Sensor prediction + visual detection', C_HIGH
            elif sensor_prob >= SENSOR_THRESH:
                risk_level = 'Medium Risk'
                status, reason, s_col = 'SENSOR ALERT', f'Sensor predicts fire ({sensor_prob:.0%})', C_WARN
            else:
                risk_level = 'Medium Risk'
                status, reason, s_col = 'VISUAL ALERT', 'Camera detected fire/smoke', C_WARN
        else:
            risk_level = 'Low Risk'
            status, reason, s_col = 'SAFE', f'Sensor: {sensor_prob:.0%} | Camera: Clear', C_SAFE

        # ── Log alert on risk transition (Low → Medium/High) ──
        if risk_level != prev_risk and risk_level != 'Low Risk':
            alert = {
                'title':      f'{"Fire" if risk_level == "High Risk" else "Smoke / Heat"} Detected'
                              f' — {scenario.replace("_", " ").title()}',
                'time':       datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
                'status':     'critical' if risk_level == 'High Risk' else 'warning',
                'risk_level': risk_level,
                'score':      round(float(fusion_scr), 2),
            }
            with _lock:
                _alerts.appendleft(alert)
            print(f'ALERT: {risk_level} | fusion={fusion_scr:.2f} | scenario={scenario}')
        prev_risk = risk_level

        # ── Draw HUD and encode to JPEG ──
        annotated = _draw_hud(
            frame.copy(), status, reason, s_col,
            sensor_prob, cam_fire, cam_smoke,
            fusion_scr, n_fire, n_smoke, boxes_info, scenario,
        )

        # Local preview window on laptop
        cv2.imshow('PyroSight - Live Detection (press Q to quit)', annotated)
        if cv2.waitKey(1) & 0xFF == ord('q'):
            break

        _, buf = cv2.imencode('.jpg', annotated, [cv2.IMWRITE_JPEG_QUALITY, 80])

        with _lock:
            _current_frame = buf.tobytes()
            _current_risk  = {
                'risk_level': risk_level,
                'risk_score': round(float(fusion_scr), 2),
                'scenario':   scenario,
                'detections': {'fire': n_fire, 'smoke': n_smoke},
            }

    cap.release()
    cv2.destroyAllWindows()

# ── Flask app ─────────────────────────────────────────────────────────────────
app = Flask(__name__)
CORS(app)


@app.route('/current-risk')
def current_risk():
    with _lock:
        return jsonify(_current_risk)


@app.route('/frame')
def get_frame():
    with _lock:
        data = _current_frame
    if data is None:
        return '', 503
    return Response(data, mimetype='image/jpeg',
                    headers={'Cache-Control': 'no-cache, no-store'})


def _mjpeg_stream():
    while True:
        with _lock:
            data = _current_frame
        if data:
            yield (b'--frame\r\nContent-Type: image/jpeg\r\n\r\n' + data + b'\r\n')
        time.sleep(0.04)   # ~25 fps


@app.route('/video-feed')
def video_feed():
    return Response(_mjpeg_stream(),
                    mimetype='multipart/x-mixed-replace; boundary=frame')


@app.route('/alerts')
def get_alerts():
    with _lock:
        return jsonify({'alerts': list(_alerts)})


@app.route('/set-scenario/<name>', methods=['GET', 'POST'])
def set_scenario(name):
    global _scenario
    if name not in SCENARIOS:
        return jsonify({'error': f'Unknown scenario. Use: {list(SCENARIOS.keys())}'}), 400
    with _lock:
        _scenario = name
    print(f'Scenario switched to: {name}')
    return jsonify({'status': 'ok', 'scenario': name})


@app.route('/status')
def status():
    return jsonify({'status': 'running', 'scenarios': list(SCENARIOS.keys())})


# ── Entry point ───────────────────────────────────────────────────────────────
if __name__ == '__main__':
    print('=' * 55)
    print('  Endpoints:')
    print('    GET  /current-risk           -> risk JSON')
    print('    GET  /video-feed             -> MJPEG stream')
    print('    GET  /frame                  -> single JPEG')
    print('    GET  /alerts                 -> detection history')
    print('    GET  /set-scenario/<name>    -> switch scenario')
    print('    GET  /status                 -> server info')
    print('  Scenarios: normal | early_fire | fire | electrical')
    print('=' * 55)
    print('\n  Open on phone:  http://<YOUR-WIFI-IP>:5000/status\n')

    # Flask runs in background thread; detection+display runs on main thread
    flask_thread = threading.Thread(
        target=lambda: app.run(host='0.0.0.0', port=5000, debug=False, threaded=True),
        daemon=True,
    )
    flask_thread.start()

    _detection_loop()  # blocks main thread (owns the OpenCV window)
