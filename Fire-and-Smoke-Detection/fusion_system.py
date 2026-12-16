import cv2
import time
import os
import threading
import joblib
import numpy as np
import pandas as pd
import pygame
import warnings
warnings.filterwarnings('ignore')

from ultralytics import YOLO
from datetime import datetime
from collections import deque
from flask import Flask, Response, jsonify, request
from flask_cors import CORS

import firebase_admin
from firebase_admin import credentials, firestore

from fusion_logic_v3 import FireRiskFusionEngine, SENSOR_LOW_THRESHOLD, SENSOR_HIGH_THRESHOLD

# ============================================================
# CONFIGURATION
# ============================================================
CAMERA_MODEL_PATH  = 'fire_smoke_spark_detector.pt'
SENSOR_MODEL_PATH  = 'baseline_xgb_final.pkl'
SOUND_PATH         = 'alert_sound.mp3'
SCREENSHOT_DIR     = 'detections'
os.makedirs(SCREENSHOT_DIR, exist_ok=True)

# Camera detection settings
FIRE_CONFIDENCE    = 0.55   # also used for spark (cls 2)
SMOKE_CONFIDENCE   = 0.65
SIZE_THRESHOLD     = 0.02
GROWTH_THRESHOLD   = 1.25

# ============================================================
# SIMULATED SENSOR SCENARIOS
# Placeholder values for the new 14-channel room air-quality schema —
# no real hardware feed yet, tune these once real sensor ranges are known.
# ============================================================
RAW_FEATURES = [
    'CO2_Room', 'CO_Room', 'H2_Room', 'Humidity_Room',
    'PM05_Room', 'PM100_Room', 'PM10_Room', 'PM25_Room', 'PM40_Room',
    'PM_Room_Typical_Size', 'PM_Total_Room',
    'Temperature_Room', 'UV_Room', 'VOC_Room_RAW',
]

# These values were NOT guessed blind — they were calibrated by probing the
# actual trained model (baseline_xgb_final.pkl), because the model's learned
# "Fire" signature turned out to *not* match naive physical intuition (e.g.
# PM_Room_Typical_Size >= ~1.0 hard-locks the prediction into the Nuisance
# class regardless of anything else; raw magnitude alone tops out around
# fire_prob=0.56 even at extreme values). early_fire/electrical/fire were
# built as calibrated steps toward the model's actual highest-scoring point
# found via coordinate-ascent search, so Normal < Early Fire < Electrical <
# Fire holds by construction against the real model, not by guesswork.
SENSOR_SCENARIOS = {
    'normal': {
        'CO2_Room': 450.0, 'CO_Room': 0.5, 'H2_Room': 0.0, 'Humidity_Room': 45.0,
        'PM05_Room': 5.0, 'PM100_Room': 5.0, 'PM10_Room': 5.0, 'PM25_Room': 5.0, 'PM40_Room': 5.0,
        'PM_Room_Typical_Size': 0.4, 'PM_Total_Room': 15.0,
        'Temperature_Room': 22.0, 'UV_Room': 0.0, 'VOC_Room_RAW': 50.0,
    },
    'early_fire': {
        'CO2_Room': 697.5, 'CO_Room': 0.5, 'H2_Room': 0.5, 'Humidity_Room': 40.0,
        'PM05_Room': 16.2, 'PM100_Room': 25.2, 'PM10_Room': 14.0, 'PM25_Room': 25.2, 'PM40_Room': 25.2,
        'PM_Room_Typical_Size': 0.3, 'PM_Total_Room': 10.1,
        'Temperature_Room': 21.1, 'UV_Room': 0.2, 'VOC_Room_RAW': 252.5,
    },
    'fire': {
        'CO2_Room': 1000.0, 'CO_Room': 0.4, 'H2_Room': 1.0, 'Humidity_Room': 33.8,
        'PM05_Room': 30.0, 'PM100_Room': 50.0, 'PM10_Room': 25.0, 'PM25_Room': 50.0, 'PM40_Room': 50.0,
        'PM_Room_Typical_Size': 0.2, 'PM_Total_Room': 4.1,
        'Temperature_Room': 20.0, 'UV_Room': 0.5, 'VOC_Room_RAW': 500.0,
    },
    # No dedicated electrical-fault features in the retrained model anymore
    # (Va/Vb/Vc/Ia/Ic are gone) — simulated as an overheating-wiring profile:
    # heat/CO/VOC off-gassing elevated, but low PM/UV since there's no
    # open-flame particulate plume yet. Reads seriously (~0.74) because a
    # real electrical fault genuinely is a high-urgency hazard on its own.
    'electrical': {
        'CO2_Room': 700.0, 'CO_Room': 5.0, 'H2_Room': 0.5, 'Humidity_Room': 38.0,
        'PM05_Room': 15.0, 'PM100_Room': 20.0, 'PM10_Room': 12.0, 'PM25_Room': 20.0, 'PM40_Room': 20.0,
        'PM_Room_Typical_Size': 0.3, 'PM_Total_Room': 10.0,
        'Temperature_Room': 55.0, 'UV_Room': 0.1, 'VOC_Room_RAW': 300.0,
    },
}

HISTORY_LEN     = 10     # rolling window length (readings)
SAMPLE_INTERVAL = 1.0    # seconds between simulated sensor samples
JITTER_PCT      = 0.03   # +/- gaussian noise applied to simulated readings

# ============================================================
# COLORS (BGR)
# ============================================================
COLOR_SAFE      = (80, 200, 80)
COLOR_WARNING   = (0, 180, 255)
COLOR_DANGER    = (0, 100, 255)
COLOR_EMERGENCY = (0, 0, 255)
COLOR_WHITE     = (240, 240, 240)
COLOR_GRAY      = (120, 120, 130)
COLOR_DARK      = (25, 25, 35)
COLOR_ACCENT    = (0, 180, 255)
COLOR_PANEL     = (18, 20, 28)

# ============================================================
# LOAD MODELS
# ============================================================
print('=' * 55)
print('  AI FIRE RISK PREDICTION & DETECTION SYSTEM')
print('  Fusion Mode: Sensor + Camera')
print('=' * 55)

print('\n[1/2] Loading camera detection model...')
camera_model = YOLO(CAMERA_MODEL_PATH)
print('      fire_smoke_spark_detector.pt loaded (fire/smoke/spark)')

print('[2/2] Loading sensor prediction model...')
sensor_model    = joblib.load(SENSOR_MODEL_PATH)
SENSOR_FEATURES = list(sensor_model.feature_names_in_)
print('      baseline_xgb_final.pkl loaded (Background/Fire/Nuisance)')
print('\nBoth models ready! Starting fusion system...\n')

# ============================================================
# FIREBASE (optional) -- persists alerts to Firestore, per-account.
# Missing key file just disables Firestore logging; the rest of the
# system (Flask /alerts, HUD, alarm) works exactly as before either way.
# ============================================================
FIREBASE_KEY_PATH = 'firebase-service-account.json'
firestore_db = None
try:
    if os.path.exists(FIREBASE_KEY_PATH):
        _fb_cred = credentials.Certificate(FIREBASE_KEY_PATH)
        firebase_admin.initialize_app(_fb_cred)
        firestore_db = firestore.client()
        print(f'Firestore logging: enabled ({FIREBASE_KEY_PATH} found)')
    else:
        print(f'Firestore logging: disabled ({FIREBASE_KEY_PATH} not found)')
except Exception as e:
    print(f'Firestore logging: disabled (init failed: {e})')

pygame.mixer.init()
fusion_engine = FireRiskFusionEngine()

# ============================================================
# STATE VARIABLES
# ============================================================
alarm_active       = False
current_scenario   = 'normal'
sensor_readings    = SENSOR_SCENARIOS['normal'].copy()
frame_count        = 0
fps_time           = time.time()
current_fps        = 0
sensor_prob        = 0.0
fusion_score       = 0.0

_history          = {f: deque(maxlen=HISTORY_LEN) for f in RAW_FEATURES}
_last_sample_time = 0.0

# ============================================================
# FLASK SHARED STATE  (guarded by _flask_lock)
# ============================================================
_flask_lock    = threading.Lock()
_flask_frame   = None
_flask_alerts  = deque(maxlen=50)
_flask_risk    = {
    'risk_level': 'Loading...',
    'risk_score': 0.0,
    'scenario':   'normal',
    'detections': {'fire': 0, 'smoke': 0},
}
_current_viewer_uid = None   # Firebase UID of whoever last logged into the app
_prev_risk_lvl = 'Low Risk'

# ============================================================
# SIMULATED SENSOR HISTORY  (rolling window feeding the ML model)
# ============================================================

def reset_sensor_history():
    """Reset the rolling window to the current scenario's base readings.
    Pre-fills with jittered (not identical-repeat) samples -- the model
    weighs rollstd/rate heavily, and a perfectly flat window (rollstd=0)
    is a degenerate input it wasn't calibrated against."""
    global _last_sample_time
    for f in RAW_FEATURES:
        _history[f].clear()
        for _ in range(HISTORY_LEN):
            jittered = sensor_readings[f] * (1 + np.random.normal(0, JITTER_PCT))
            _history[f].append(max(jittered, 0.0))
    _last_sample_time = time.time()

def _maybe_sample_new_reading():
    """Append a freshly jittered reading to the rolling window, throttled
    to SAMPLE_INTERVAL so rollstd/rate reflect believable variation."""
    global _last_sample_time
    now = time.time()
    if now - _last_sample_time < SAMPLE_INTERVAL:
        return
    _last_sample_time = now
    for f in RAW_FEATURES:
        jittered = sensor_readings[f] * (1 + np.random.normal(0, JITTER_PCT))
        _history[f].append(max(jittered, 0.0))

def _build_feature_row() -> pd.DataFrame:
    data = {}
    for f in RAW_FEATURES:
        vals = np.array(_history[f], dtype=float)
        data[f]              = vals[-1]
        data[f + '_rollmean'] = float(vals.mean())
        data[f + '_rollstd']  = float(vals.std())
        data[f + '_rate']     = float(vals[-1] - vals[-2]) if len(vals) >= 2 else 0.0
    row = pd.DataFrame([data])
    return row.reindex(columns=SENSOR_FEATURES, fill_value=0.0)

reset_sensor_history()

# ============================================================
# SENSOR PREDICTION
# ============================================================

def predict_sensor():
    """Run the rolling sensor window through the ML model.
    Returns (fire_prob, is_nuisance_dominant)."""
    _maybe_sample_new_reading()
    row = _build_feature_row()
    try:
        # classes_ = [Background, Fire, Nuisance] -> indices 0, 1, 2
        proba = sensor_model.predict_proba(row)[0]
        fire_prob    = float(proba[1])
        is_nuisance  = bool(np.argmax(proba) == 2)
        return fire_prob, is_nuisance
    except Exception:
        return 0.0, False

# ============================================================
# CAMERA DETECTION
# ============================================================

def is_false_alarm_size(box, frame_shape):
    frame_area = frame_shape[0] * frame_shape[1]
    x1, y1, x2, y2 = box.xyxy[0].tolist()
    return ((x2-x1)*(y2-y1)) / frame_area < SIZE_THRESHOLD

def get_box_size_ratio(box, frame_shape):
    frame_area = frame_shape[0] * frame_shape[1]
    x1, y1, x2, y2 = box.xyxy[0].tolist()
    return ((x2-x1)*(y2-y1)) / frame_area

def enhance_frame(frame):
    lab = cv2.cvtColor(frame, cv2.COLOR_BGR2LAB)
    l, a, b = cv2.split(lab)
    clahe = cv2.createCLAHE(clipLimit=3.0, tileGridSize=(8,8))
    l = clahe.apply(l)
    return cv2.cvtColor(cv2.merge([l,a,b]), cv2.COLOR_LAB2BGR)

# ============================================================
# FUSION ENGINE
# ============================================================

def get_fusion_status(tier: str, sensor_fire_prob: float,
                       camera_fire: bool, camera_smoke: bool, camera_spark: bool,
                       is_nuisance: bool):
    """Map a fuse_decision() risk tier onto the app's status vocabulary."""
    if tier == 'Confirmed':
        status, color = 'CONFIRMED FIRE', COLOR_EMERGENCY
        reason = ('Spark detected — high-confidence visual alarm' if camera_spark
                   else 'Sensor & camera confirm fire')
    elif tier == 'High':
        status, color = 'HIGH ALERT', COLOR_DANGER
        reason = f'Sensor fire probability persistently high ({sensor_fire_prob:.0%})'
    elif tier == 'Medium':
        status, color = 'MEDIUM ALERT', COLOR_WARNING
        reason = ('Camera sees fire — sensor moderately elevated' if camera_fire
                   else f'Sensor reading rising ({sensor_fire_prob:.0%})')
    else:
        status, color = 'SAFE', COLOR_SAFE
        cam_txt = 'Fire' if camera_fire else 'Spark' if camera_spark else 'Smoke' if camera_smoke else 'Clear'
        reason = f'Sensor: {sensor_fire_prob:.0%} | Camera: {cam_txt}'

    if tier in ('Low', 'Medium') and is_nuisance:
        reason += ' — Nuisance suspected'

    return status, color, reason

# ============================================================
# BEAUTIFUL UI
# ============================================================

def draw_fusion_ui(frame, status, reason, status_color,
                   sensor_prob, camera_fire, camera_smoke, camera_spark,
                   fusion_scr, n_fire, n_smoke, n_spark, fps,
                   boxes_info, scenario):
    h, w = frame.shape[:2]

    # Top header
    overlay = frame.copy()
    cv2.rectangle(overlay, (0, 0), (w, 80), COLOR_PANEL, -1)
    cv2.addWeighted(overlay, 0.88, frame, 0.12, 0, frame)
    cv2.putText(frame, 'AI FIRE RISK PREDICTION & DETECTION SYSTEM',
                (15, 28), cv2.FONT_HERSHEY_DUPLEX, 0.68, COLOR_WHITE, 1, cv2.LINE_AA)
    cv2.putText(frame, 'Fusion Mode: Sensor ML + Camera YOLOv8m',
                (15, 52), cv2.FONT_HERSHEY_SIMPLEX, 0.38, COLOR_GRAY, 1, cv2.LINE_AA)
    time_str = datetime.now().strftime('%H:%M:%S')
    cv2.putText(frame, time_str,
                (w-105, 28), cv2.FONT_HERSHEY_DUPLEX, 0.6, COLOR_ACCENT, 1, cv2.LINE_AA)
    cv2.putText(frame, f'FPS:{fps:.0f} | {scenario.upper()}',
                (w-130, 52), cv2.FONT_HERSHEY_SIMPLEX, 0.35, COLOR_GRAY, 1, cv2.LINE_AA)
    cv2.line(frame, (0, 80), (w, 80), COLOR_ACCENT, 1)

    # Emergency pulsing
    if status in ('EMERGENCY', 'CONFIRMED FIRE'):
        pulse = int(abs(np.sin(time.time() * 6)) * 80)
        em_ov = frame.copy()
        cv2.rectangle(em_ov, (0, 80), (w, h-155), (0, 0, pulse+20), -1)
        cv2.addWeighted(em_ov, 0.22, frame, 0.78, 0, frame)

    # Bottom panel
    overlay2 = frame.copy()
    cv2.rectangle(overlay2, (0, h-155), (w, h), COLOR_PANEL, -1)
    cv2.addWeighted(overlay2, 0.88, frame, 0.12, 0, frame)
    cv2.line(frame, (0, h-155), (w, h-155), COLOR_ACCENT, 1)

    # ── Status ──
    text_size = cv2.getTextSize(status, cv2.FONT_HERSHEY_DUPLEX, 0.95, 2)[0]
    cv2.putText(frame, status,
                (w//2 - text_size[0]//2, h-155+32),
                cv2.FONT_HERSHEY_DUPLEX, 0.95, status_color, 2, cv2.LINE_AA)

    # ── Reason ──
    r_size = cv2.getTextSize(reason, cv2.FONT_HERSHEY_SIMPLEX, 0.38, 1)[0]
    cv2.putText(frame, reason,
                (w//2 - r_size[0]//2, h-155+52),
                cv2.FONT_HERSHEY_SIMPLEX, 0.38, COLOR_GRAY, 1, cv2.LINE_AA)

    # ── Sensor probability bar (left side) ──
    bar_x  = 15
    bar_y  = h-155+68
    bar_w  = 150
    bar_h  = 10
    sensor_col = COLOR_EMERGENCY if sensor_prob > 0.75 else \
                 COLOR_DANGER    if sensor_prob > 0.5  else \
                 COLOR_WARNING   if sensor_prob > 0.25 else COLOR_SAFE

    cv2.putText(frame, 'SENSOR MODEL',
                (bar_x, bar_y-5), cv2.FONT_HERSHEY_SIMPLEX,
                0.35, COLOR_GRAY, 1, cv2.LINE_AA)
    cv2.rectangle(frame, (bar_x, bar_y), (bar_x+bar_w, bar_y+bar_h), COLOR_DARK, -1)
    cv2.rectangle(frame, (bar_x, bar_y),
                  (bar_x+int(bar_w*sensor_prob), bar_y+bar_h), sensor_col, -1)
    cv2.putText(frame, f'{sensor_prob:.0%}',
                (bar_x+bar_w+5, bar_y+bar_h),
                cv2.FONT_HERSHEY_SIMPLEX, 0.38, sensor_col, 1, cv2.LINE_AA)

    # ── Camera detection bar (left side) ──
    cam_y   = bar_y + 28
    cam_val = 1.0 if camera_spark else 0.7 if camera_fire else 0.5 if camera_smoke else 0.0
    cam_col = COLOR_EMERGENCY if cam_val >= 0.9 else \
              COLOR_DANGER    if cam_val >= 0.6 else \
              COLOR_WARNING   if cam_val >= 0.4 else COLOR_SAFE

    cv2.putText(frame, 'CAMERA MODEL',
                (bar_x, cam_y-5), cv2.FONT_HERSHEY_SIMPLEX,
                0.35, COLOR_GRAY, 1, cv2.LINE_AA)
    cv2.rectangle(frame, (bar_x, cam_y), (bar_x+bar_w, cam_y+bar_h), COLOR_DARK, -1)
    cv2.rectangle(frame, (bar_x, cam_y),
                  (bar_x+int(bar_w*cam_val), cam_y+bar_h), cam_col, -1)
    cam_label = 'Spark' if camera_spark else 'Fire' if camera_fire else 'Smoke' if camera_smoke else 'Clear'
    cv2.putText(frame, cam_label,
                (bar_x+bar_w+5, cam_y+bar_h),
                cv2.FONT_HERSHEY_SIMPLEX, 0.35, cam_col, 1, cv2.LINE_AA)

    # ── Fusion score bar (center) ──
    fx      = w//2 - 75
    fy      = bar_y
    fw      = 150
    fus_col = COLOR_EMERGENCY if fusion_scr >= 0.75 else \
              COLOR_DANGER    if fusion_scr >= 0.5  else \
              COLOR_WARNING   if fusion_scr >= 0.25 else COLOR_SAFE

    cv2.putText(frame, 'FUSION SCORE',
                (fx, fy-5), cv2.FONT_HERSHEY_SIMPLEX,
                0.35, COLOR_ACCENT, 1, cv2.LINE_AA)
    cv2.rectangle(frame, (fx, fy), (fx+fw, fy+bar_h), COLOR_DARK, -1)
    cv2.rectangle(frame, (fx, fy),
                  (fx+int(fw*fusion_scr), fy+bar_h), fus_col, -1)
    cv2.putText(frame, f'{fusion_scr:.0%}',
                (fx+fw+5, fy+bar_h),
                cv2.FONT_HERSHEY_SIMPLEX, 0.38, fus_col, 1, cv2.LINE_AA)

    # Threshold markers (reference lines from fusion_logic_v3's sensor tiers)
    warn_x = fx + int(fw * SENSOR_LOW_THRESHOLD)
    emer_x = fx + int(fw * SENSOR_HIGH_THRESHOLD)
    cv2.line(frame, (warn_x, fy-3), (warn_x, fy+bar_h+3), COLOR_WARNING, 1)
    cv2.line(frame, (emer_x, fy-3), (emer_x, fy+bar_h+3), COLOR_EMERGENCY, 1)

    # ── Sensor readings (right side) ──
    rx = w - 200
    ry = h - 155 + 62
    cv2.putText(frame, 'LIVE SENSORS',
                (rx, ry-5), cv2.FONT_HERSHEY_SIMPLEX,
                0.35, COLOR_ACCENT, 1, cv2.LINE_AA)

    sensor_display = [
        ('Temp',   sensor_readings.get('Temperature_Room', 0), 'C', 50),
        ('CO2',    sensor_readings.get('CO2_Room', 0),         '',  1000),
        ('VOC',    sensor_readings.get('VOC_Room_RAW', 0),     '',  400),
        ('PM Tot', sensor_readings.get('PM_Total_Room', 0),    '',  300),
    ]
    for i, (name, val, unit, limit) in enumerate(sensor_display):
        sy     = ry + i * 18
        s_col  = COLOR_DANGER if val >= limit else COLOR_SAFE
        cv2.putText(frame, f'{name}: {val:.0f}{unit}',
                    (rx, sy+12), cv2.FONT_HERSHEY_SIMPLEX,
                    0.33, s_col, 1, cv2.LINE_AA)

    # ── Camera counters ──
    fire_col  = COLOR_EMERGENCY if n_fire > 0 else COLOR_GRAY
    smoke_col = COLOR_WARNING   if n_smoke > 0 else COLOR_GRAY
    spark_col = COLOR_EMERGENCY if n_spark > 0 else COLOR_GRAY
    cv2.putText(frame, f'Fire:{n_fire}',
                (w//2-90, h-155+80),
                cv2.FONT_HERSHEY_SIMPLEX, 0.42, fire_col, 1, cv2.LINE_AA)
    cv2.putText(frame, f'Smoke:{n_smoke}',
                (w//2-15, h-155+80),
                cv2.FONT_HERSHEY_SIMPLEX, 0.42, smoke_col, 1, cv2.LINE_AA)
    cv2.putText(frame, f'Spark:{n_spark}',
                (w//2+65, h-155+80),
                cv2.FONT_HERSHEY_SIMPLEX, 0.42, spark_col, 1, cv2.LINE_AA)

    # ── Scenario selector hint ──
    cv2.putText(frame,
                'Scenario: 1=Normal  2=Early Fire  3=Fire  4=Electrical  |  Q=Quit  S=Screenshot',
                (w//2-260, h-8),
                cv2.FONT_HERSHEY_SIMPLEX, 0.30, COLOR_GRAY, 1, cv2.LINE_AA)

    # ── Bounding boxes ──
    for info in boxes_info:
        x1, y1, x2, y2, label, conf, cls = info
        box_color = COLOR_EMERGENCY if cls in (0, 2) else COLOR_WARNING
        cv2.rectangle(frame, (x1, y1), (x2, y2), box_color, 2)
        label_text = f'{label} {conf:.0%}'
        (tw, th), _ = cv2.getTextSize(label_text, cv2.FONT_HERSHEY_SIMPLEX, 0.5, 1)
        cv2.rectangle(frame, (x1, y1-th-10), (x1+tw+8, y1), box_color, -1)
        cv2.putText(frame, label_text, (x1+4, y1-5),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.5, COLOR_WHITE, 1, cv2.LINE_AA)

    return frame

# ============================================================
# ALARM
# ============================================================

def play_alarm():
    try:
        if os.path.exists(SOUND_PATH):
            pygame.mixer.music.load(SOUND_PATH)
            pygame.mixer.music.play(-1)
    except:
        pass

def stop_alarm():
    try:
        pygame.mixer.music.stop()
    except:
        pass

def save_screenshot(frame, label):
    ts   = datetime.now().strftime('%Y%m%d_%H%M%S')
    path = f'{SCREENSHOT_DIR}/{label}_{ts}.jpg'
    cv2.imwrite(path, frame)
    print(f'Screenshot: {path}')
    return path

def _write_alert_to_firestore(alert: dict):
    """Persist an alert to Firestore, tagged to whichever account is
    currently registered as the viewer. No-op if Firestore isn't
    configured or nobody's logged in yet -- never raises, so a network
    hiccup can't break the live detection loop."""
    if firestore_db is None or _current_viewer_uid is None:
        return
    try:
        firestore_db.collection('Alerts').add({
            **alert,
            'userId':    _current_viewer_uid,
            'createdAt': firestore.SERVER_TIMESTAMP,
        })
    except Exception as e:
        print(f'Firestore alert write failed (non-fatal): {e}')

# ============================================================
# MAIN PROCESS FRAME
# ============================================================

def process_frame(frame):
    global alarm_active, frame_count
    global fps_time, current_fps, sensor_prob, fusion_score

    # FPS
    frame_count += 1
    if frame_count % 15 == 0:
        current_fps = 15 / (time.time() - fps_time + 1e-5)
        fps_time = time.time()

    # ── 1. Sensor prediction ──
    sensor_prob, is_nuisance = predict_sensor()

    # ── 2. Camera detection ──
    enhanced = enhance_frame(frame)
    results  = camera_model.predict(enhanced, conf=0.3, verbose=False, imgsz=416)[0]

    camera_fire = camera_smoke = camera_spark = False
    visual_fire_conf = visual_spark_conf = 0.0
    n_fire = n_smoke = n_spark = 0
    boxes_info = []

    if results.boxes is not None and len(results.boxes) > 0:
        for box in results.boxes:
            cls  = int(box.cls)
            conf = float(box.conf)
            if is_false_alarm_size(box, frame.shape):
                continue
            x1, y1, x2, y2 = [int(v) for v in box.xyxy[0].tolist()]
            label = 'FIRE' if cls == 0 else 'SMOKE' if cls == 1 else 'SPARK'
            boxes_info.append((x1, y1, x2, y2, label, conf, cls))
            if cls == 0 and conf >= FIRE_CONFIDENCE:
                camera_fire = True
                n_fire += 1
                visual_fire_conf = max(visual_fire_conf, conf)
            elif cls == 1 and conf >= SMOKE_CONFIDENCE:
                camera_smoke = True
                n_smoke += 1
            elif cls == 2 and conf >= FIRE_CONFIDENCE:
                camera_spark = True
                n_spark += 1
                visual_spark_conf = max(visual_spark_conf, conf)

    # ── 3. Fusion ──
    result = fusion_engine.update(sensor_prob, visual_fire_conf, visual_spark_conf)
    tier   = result['risk_tier']
    status, status_color, reason = get_fusion_status(
        tier, sensor_prob, camera_fire, camera_smoke, camera_spark, is_nuisance)

    camera_score = 1.0 if camera_spark else 0.7 if camera_fire else 0.5 if camera_smoke else 0.0
    fusion_score = (sensor_prob * 0.5) + (camera_score * 0.5)

    # Keep the displayed Fusion Score consistent with the documented risk
    # bands (High >= 75%, Medium >= 40-74%, Low < 40%, per the app's Sensor
    # Thresholds page). The raw blend above can undershoot/overlap those
    # bands when the camera doesn't corroborate a high-confidence sensor
    # reading (e.g. sensor alone at 0.85 blends down to ~42%), which made
    # High and Medium alerts show the same percentage. Clamp into the
    # decided tier's band instead so the number always matches the label.
    if tier in ('High', 'Confirmed'):
        fusion_score = max(fusion_score, 0.75)
    elif tier == 'Medium':
        fusion_score = min(max(fusion_score, 0.40), 0.74)
    else:  # Low
        fusion_score = min(fusion_score, 0.39)

    # ── 3b. Update Flask risk state ──
    global _prev_risk_lvl, _flask_risk, _flask_alerts
    _risk_level = {'Low': 'Low Risk', 'Medium': 'Medium Risk',
                   'High': 'High Risk', 'Confirmed': 'High Risk'}[tier]
    if _risk_level != _prev_risk_lvl and _risk_level != 'Low Risk':
        _alert = {
            'title':      f'{"Fire" if _risk_level == "High Risk" else "Smoke / Heat"} Detected'
                          f' — {current_scenario.replace("_", " ").title()}',
            'time':       datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
            'status':     'critical' if _risk_level == 'High Risk' else 'warning',
            'risk_level': _risk_level,
            'score':      round(float(fusion_score), 2),
        }
        with _flask_lock:
            _flask_alerts.appendleft(_alert)
        _write_alert_to_firestore(_alert)
    _prev_risk_lvl = _risk_level
    with _flask_lock:
        _flask_risk = {
            'risk_level': _risk_level,
            'risk_score': round(float(fusion_score), 2),
            'scenario':   current_scenario,
            'detections': {'fire': n_fire, 'smoke': n_smoke, 'spark': n_spark},
        }

    # ── 4. Alarm ──
    should_alarm = tier in ('High', 'Confirmed')

    if should_alarm and not alarm_active:
        alarm_active = True
        play_alarm()
        save_screenshot(frame, status.replace(' ', '_'))
        print(f'\nALARM! Status: {status} | Fusion: {fusion_score:.0%} | Sensor: {sensor_prob:.0%}')

    elif not should_alarm and alarm_active:
        alarm_active = False
        stop_alarm()
        print('All clear!')

    # ── 5. Draw UI ──
    return draw_fusion_ui(
        frame, status, reason, status_color,
        sensor_prob, camera_fire, camera_smoke, camera_spark,
        fusion_score, n_fire, n_smoke, n_spark, current_fps,
        boxes_info, current_scenario
    )

# ============================================================
# RUN WEBCAM
# ============================================================

def _switch_scenario(name):
    global current_scenario, sensor_readings
    current_scenario = name
    sensor_readings  = SENSOR_SCENARIOS[name].copy()
    reset_sensor_history()
    fusion_engine.reset()

def run():
    global alarm_active

    cap = cv2.VideoCapture(0)
    if not cap.isOpened():
        print('No webcam — running in image test mode')
        run_image_test()
        return

    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1280)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 720)

    print('\nControls:')
    print('  1 = Normal scenario')
    print('  2 = Early fire scenario')
    print('  3 = Fire scenario')
    print('  4 = Electrical scenario')
    print('  S = Screenshot')
    print('  R = Reset alarm')
    print('  Q = Quit\n')

    while True:
        ret, frame = cap.read()
        if not ret:
            break

        annotated = process_frame(frame)

        # Share frame with Flask mobile clients
        _, buf = cv2.imencode('.jpg', annotated, [cv2.IMWRITE_JPEG_QUALITY, 80])
        with _flask_lock:
            global _flask_frame
            _flask_frame = buf.tobytes()

        cv2.imshow('AI Fire Risk Fusion System', annotated)

        key = cv2.waitKey(1) & 0xFF

        if key == ord('q'):
            break
        elif key == ord('1'):
            _switch_scenario('normal')
            print('Scenario: NORMAL')
        elif key == ord('2'):
            _switch_scenario('early_fire')
            print('Scenario: EARLY FIRE')
        elif key == ord('3'):
            _switch_scenario('fire')
            print('Scenario: FIRE')
        elif key == ord('4'):
            _switch_scenario('electrical')
            print('Scenario: ELECTRICAL')
        elif key == ord('s'):
            save_screenshot(annotated, 'manual')
        elif key == ord('r'):
            alarm_active = False
            stop_alarm()
            print('Reset!')

    cap.release()
    cv2.destroyAllWindows()
    stop_alarm()

def run_image_test():
    """Test mode using images when no webcam available"""
    import glob
    images = (glob.glob('test_images/*.jpg') +
              glob.glob('test_images/*.png'))

    if not images:
        print('No test images found in test_images/ folder')
        print('Create test_images/ folder and add some fire/smoke images')
        return

    for img_path in images:
        frame = cv2.imread(img_path)
        if frame is None:
            continue
        annotated = process_frame(frame)
        cv2.imwrite(f'{SCREENSHOT_DIR}/fusion_{os.path.basename(img_path)}', annotated)
        cv2.imshow('AI Fire Risk Fusion System', annotated)
        print(f'Image: {img_path} | Sensor: {sensor_prob:.0%} | Fusion: {fusion_score:.0%}')
        if cv2.waitKey(2000) & 0xFF == ord('q'):
            break

    cv2.destroyAllWindows()
    stop_alarm()

# ============================================================
# FLASK SERVER  (runs in background thread)
# ============================================================
flask_app = Flask(__name__)
CORS(flask_app)

@flask_app.route('/current-risk')
def _r_risk():
    with _flask_lock:
        return jsonify(_flask_risk)

@flask_app.route('/frame')
def _r_frame():
    with _flask_lock:
        data = _flask_frame
    if data is None:
        return '', 503
    return Response(data, mimetype='image/jpeg',
                    headers={'Cache-Control': 'no-cache, no-store'})

def _mjpeg_gen():
    while True:
        with _flask_lock:
            data = _flask_frame
        if data:
            yield b'--frame\r\nContent-Type: image/jpeg\r\n\r\n' + data + b'\r\n'
        time.sleep(0.04)

@flask_app.route('/video-feed')
def _r_video():
    return Response(_mjpeg_gen(), mimetype='multipart/x-mixed-replace; boundary=frame')

@flask_app.route('/alerts')
def _r_alerts():
    with _flask_lock:
        return jsonify({'alerts': list(_flask_alerts)})

@flask_app.route('/set-scenario/<name>')
def _r_scenario(name):
    if name not in SENSOR_SCENARIOS:
        return jsonify({'error': 'Unknown scenario'}), 400
    _switch_scenario(name)
    print(f'Scenario switched to: {name.upper()}')
    return jsonify({'status': 'ok', 'scenario': name})

@flask_app.route('/status')
def _r_status():
    return jsonify({'status': 'running', 'scenarios': list(SENSOR_SCENARIOS.keys())})

@flask_app.route('/register-viewer', methods=['POST'])
def _r_register_viewer():
    """Called by the phone app right after login so subsequent alerts get
    tagged to the correct Firebase account in Firestore."""
    global _current_viewer_uid
    data = request.get_json(silent=True) or {}
    uid = data.get('uid')
    if not uid:
        return jsonify({'error': 'missing uid'}), 400
    with _flask_lock:
        _current_viewer_uid = uid
    print(f'Registered viewer UID: {uid}')
    return jsonify({'status': 'ok'})

# ============================================================
# ENTRY POINT
# ============================================================

if __name__ == '__main__':
    print('\n' + '='*55)
    print('  FUSION SYSTEM READY')
    print('  Sensor model  : baseline_xgb_final.pkl (Background/Fire/Nuisance)')
    print('  Camera model  : fire_smoke_spark_detector.pt (fire/smoke/spark)')
    print('  Fusion logic  : fusion_logic_v3.py')
    print('='*55)

    # Start Flask in background — mobile app connects here
    _t = threading.Thread(
        target=lambda: flask_app.run(host='0.0.0.0', port=5000, debug=False, threaded=True),
        daemon=True,
    )
    _t.start()
    print('\n  Mobile API running at: http://192.168.152.98:5000')
    print('  Open on phone browser: http://192.168.152.98:5000/status\n')

    print('Starting...')
    run()
