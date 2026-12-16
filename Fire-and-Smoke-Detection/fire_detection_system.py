import cv2
import time
import os
import smtplib
import pygame
import glob
import numpy as np
from collections import deque
from email.mime.multipart import MIMEMultipart
from email.mime.text import MIMEText
from email.mime.image import MIMEImage
from ultralytics import YOLO
from datetime import datetime

# ============================================================
# CONFIGURATION
# ============================================================
MODEL_PATH       = 'final_best.pt'
SOUND_PATH       = 'alert_sound.mp3'
EMAIL_SENDER     = ''        # your gmail e.g. 'yourmail@gmail.com'
EMAIL_PASSWORD   = ''        # your gmail app password
EMAIL_RECEIVER   = ''        # receiver email

# Detection confidence thresholds
FIRE_CONFIDENCE  = 0.55
SMOKE_CONFIDENCE = 0.65

# Size filter — ignore detections smaller than this % of frame
SIZE_THRESHOLD   = 0.02      # 2% of frame (filters cigarette/candle)

# Growth rate — fire must grow by this % to be considered real
GROWTH_THRESHOLD = 1.25      # 25% bigger than initial size

# Time to confirm alarm after growth detected
CONFIRM_SECS     = 5         # 5 seconds after growth confirmed

# Smoke + Fire combined = instant alarm (no growth check needed)
INSTANT_ALARM_BOTH = True    # True = alarm immediately if BOTH fire+smoke detected

# History window for growth tracking (frames)
HISTORY_FRAMES   = 30        # track last 30 frames (~3 seconds)

SCREENSHOT_DIR   = 'detections'
EMAIL_COOLDOWN   = 60
os.makedirs(SCREENSHOT_DIR, exist_ok=True)

# ============================================================
# COLORS (BGR)
# ============================================================
COLOR_SAFE    = (80, 200, 80)
COLOR_FIRE    = (30, 60, 255)
COLOR_SMOKE   = (40, 140, 255)
COLOR_WARNING = (0, 180, 255)
COLOR_WHITE   = (240, 240, 240)
COLOR_GRAY    = (120, 120, 130)
COLOR_DARK    = (30, 30, 40)
COLOR_ACCENT  = (0, 180, 255)
COLOR_PANEL   = (20, 22, 30)
COLOR_GREEN   = (50, 180, 50)

# ============================================================
# SETUP
# ============================================================
print('Loading AI Fire Detection System v3...')
model = YOLO(MODEL_PATH)
pygame.mixer.init()
print('System ready!')

# State variables
alarm_active      = False
last_email_time   = 0
frame_count       = 0
fps_time          = time.time()
current_fps       = 0
confirm_start     = None

# Fire size history for growth tracking
fire_size_history  = deque(maxlen=HISTORY_FRAMES)
smoke_size_history = deque(maxlen=HISTORY_FRAMES)

# Initial fire size (captured when fire first detected)
initial_fire_size  = None
fire_first_seen    = None

# ============================================================
# ALARM FUNCTIONS
# ============================================================

def play_alarm():
    try:
        if os.path.exists(SOUND_PATH):
            pygame.mixer.music.load(SOUND_PATH)
            pygame.mixer.music.play(-1)
    except Exception as e:
        print(f'Sound error: {e}')

def stop_alarm():
    try:
        pygame.mixer.music.stop()
    except:
        pass

def send_email_alert(screenshot_path, detection_type):
    global last_email_time
    if not EMAIL_SENDER or not EMAIL_PASSWORD or not EMAIL_RECEIVER:
        return
    if time.time() - last_email_time < EMAIL_COOLDOWN:
        return
    try:
        msg = MIMEMultipart()
        msg['From']    = EMAIL_SENDER
        msg['To']      = EMAIL_RECEIVER
        msg['Subject'] = f'FIRE ALERT: {detection_type} Detected at Home!'
        body = f"""
FIRE RISK ALERT

{detection_type} has been detected at your home!
Time: {datetime.now().strftime('%Y-%m-%d %H:%M:%S')}

Please check immediately!

-- AI Fire Detection System v3
        """
        msg.attach(MIMEText(body, 'plain'))
        if os.path.exists(screenshot_path):
            with open(screenshot_path, 'rb') as f:
                img = MIMEImage(f.read())
                img.add_header('Content-Disposition', 'attachment',
                               filename=os.path.basename(screenshot_path))
                msg.attach(img)
        server = smtplib.SMTP('smtp.gmail.com', 587)
        server.starttls()
        server.login(EMAIL_SENDER, EMAIL_PASSWORD)
        server.sendmail(EMAIL_SENDER, EMAIL_RECEIVER, msg.as_string())
        server.quit()
        last_email_time = time.time()
        print('Email alert sent!')
    except Exception as e:
        print(f'Email error: {e}')

def save_screenshot(frame, label):
    timestamp = datetime.now().strftime('%Y%m%d_%H%M%S')
    path = f'{SCREENSHOT_DIR}/{label}_{timestamp}.jpg'
    cv2.imwrite(path, frame)
    print(f'Screenshot saved: {path}')
    return path

# ============================================================
# DETECTION HELPERS
# ============================================================

def is_false_alarm_size(box, frame_shape):
    """Filter out very small detections like cigarette/candle"""
    frame_area = frame_shape[0] * frame_shape[1]
    x1, y1, x2, y2 = box.xyxy[0].tolist()
    box_area = (x2 - x1) * (y2 - y1)
    return (box_area / frame_area) < SIZE_THRESHOLD

def get_box_size_ratio(box, frame_shape):
    """Get bounding box size as ratio of frame"""
    frame_area = frame_shape[0] * frame_shape[1]
    x1, y1, x2, y2 = box.xyxy[0].tolist()
    box_area = (x2 - x1) * (y2 - y1)
    return box_area / frame_area

def is_fire_growing(current_size):
    """
    Check if fire is growing compared to when it was first detected.
    Returns True if fire grew by GROWTH_THRESHOLD.
    Cooking flame stays same size. Real fire grows.
    """
    global initial_fire_size
    if initial_fire_size is None or initial_fire_size == 0:
        return False
    growth_ratio = current_size / initial_fire_size
    return growth_ratio >= GROWTH_THRESHOLD

def enhance_hazy_frame(frame):
    """Enhance visibility in smoky/hazy conditions"""
    lab = cv2.cvtColor(frame, cv2.COLOR_BGR2LAB)
    l, a, b = cv2.split(lab)
    clahe = cv2.createCLAHE(clipLimit=3.0, tileGridSize=(8, 8))
    l = clahe.apply(l)
    enhanced = cv2.merge([l, a, b])
    return cv2.cvtColor(enhanced, cv2.COLOR_LAB2BGR)

# ============================================================
# BEAUTIFUL UI
# ============================================================

def draw_ui(frame, status, reason, fire_detected, smoke_detected,
            current_fire_size, fps, n_fire, n_smoke,
            alarm_on, growing, boxes_info):
    h, w = frame.shape[:2]

    # ── Top header panel ──
    overlay = frame.copy()
    cv2.rectangle(overlay, (0, 0), (w, 75), COLOR_PANEL, -1)
    cv2.addWeighted(overlay, 0.85, frame, 0.15, 0, frame)
    cv2.putText(frame, 'AI FIRE RISK DETECTION SYSTEM  v3.0',
                (15, 28), cv2.FONT_HERSHEY_DUPLEX, 0.7, COLOR_WHITE, 1, cv2.LINE_AA)
    cv2.putText(frame, 'Smart False Alarm Filter  |  YOLOv8m  |  94.8% mAP',
                (15, 52), cv2.FONT_HERSHEY_SIMPLEX, 0.38, COLOR_GRAY, 1, cv2.LINE_AA)
    time_str = datetime.now().strftime('%H:%M:%S')
    cv2.putText(frame, time_str,
                (w - 105, 28), cv2.FONT_HERSHEY_DUPLEX, 0.6, COLOR_ACCENT, 1, cv2.LINE_AA)
    cv2.putText(frame, f'FPS: {fps:.0f}',
                (w - 90, 52), cv2.FONT_HERSHEY_SIMPLEX, 0.4, COLOR_GRAY, 1, cv2.LINE_AA)
    cv2.line(frame, (0, 75), (w, 75), COLOR_ACCENT, 1)

    # ── Alarm pulsing overlay ──
    if alarm_on:
        pulse = int(abs(np.sin(time.time() * 5)) * 70)
        alarm_overlay = frame.copy()
        cv2.rectangle(alarm_overlay, (0, 75), (w, h - 130), (0, 0, pulse + 20), -1)
        cv2.addWeighted(alarm_overlay, 0.2, frame, 0.8, 0, frame)

    # ── Bottom panel ──
    overlay2 = frame.copy()
    cv2.rectangle(overlay2, (0, h - 130), (w, h), COLOR_PANEL, -1)
    cv2.addWeighted(overlay2, 0.88, frame, 0.12, 0, frame)
    cv2.line(frame, (0, h - 130), (w, h - 130), COLOR_ACCENT, 1)

    # ── Status color ──
    if alarm_on:
        status_color = COLOR_FIRE
    elif fire_detected or smoke_detected:
        status_color = COLOR_WARNING
    else:
        status_color = COLOR_SAFE

    # ── Status text ──
    text_size = cv2.getTextSize(status, cv2.FONT_HERSHEY_DUPLEX, 0.85, 2)[0]
    cv2.putText(frame, status,
                (w // 2 - text_size[0] // 2, h - 130 + 32),
                cv2.FONT_HERSHEY_DUPLEX, 0.85, status_color, 2, cv2.LINE_AA)

    # ── Reason text (why alarm or why not) ──
    reason_size = cv2.getTextSize(reason, cv2.FONT_HERSHEY_SIMPLEX, 0.38, 1)[0]
    cv2.putText(frame, reason,
                (w // 2 - reason_size[0] // 2, h - 130 + 52),
                cv2.FONT_HERSHEY_SIMPLEX, 0.38, COLOR_GRAY, 1, cv2.LINE_AA)

    # ── Fire counter (left) ──
    fire_col = COLOR_FIRE if n_fire > 0 else COLOR_GRAY
    cv2.putText(frame, 'FIRE', (20, h - 130 + 30),
                cv2.FONT_HERSHEY_SIMPLEX, 0.45, fire_col, 1, cv2.LINE_AA)
    cv2.putText(frame, str(n_fire), (20, h - 130 + 62),
                cv2.FONT_HERSHEY_DUPLEX, 1.3, fire_col, 2, cv2.LINE_AA)

    # ── Smoke counter (right) ──
    smoke_col = COLOR_SMOKE if n_smoke > 0 else COLOR_GRAY
    cv2.putText(frame, 'SMOKE', (w - 100, h - 130 + 30),
                cv2.FONT_HERSHEY_SIMPLEX, 0.45, smoke_col, 1, cv2.LINE_AA)
    cv2.putText(frame, str(n_smoke), (w - 72, h - 130 + 62),
                cv2.FONT_HERSHEY_DUPLEX, 1.3, smoke_col, 2, cv2.LINE_AA)

    # ── Smart filter indicators ──
    bar_y = h - 130 + 72
    bw    = 120
    bh    = 7

    # Growth rate bar
    growth_prog = min(current_fire_size / (initial_fire_size * GROWTH_THRESHOLD), 1.0) \
                  if (initial_fire_size and initial_fire_size > 0 and fire_detected) else 0
    growth_color = COLOR_FIRE if growing else COLOR_WARNING if fire_detected else COLOR_DARK
    cv2.rectangle(frame, (15, bar_y), (15 + bw, bar_y + bh), COLOR_DARK, -1)
    if growth_prog > 0:
        cv2.rectangle(frame, (15, bar_y),
                      (15 + int(bw * growth_prog), bar_y + bh), growth_color, -1)
    grow_label = 'GROWING!' if growing else f'Growth: {growth_prog*100:.0f}%'
    cv2.putText(frame, grow_label,
                (15, bar_y + 20), cv2.FONT_HERSHEY_SIMPLEX,
                0.32, growth_color if fire_detected else COLOR_GRAY, 1, cv2.LINE_AA)

    # Confirm timer bar
    confirm_prog = 0
    if confirm_start is not None:
        confirm_prog = min((time.time() - confirm_start) / CONFIRM_SECS, 1.0)
    cv2.rectangle(frame, (w - 145, bar_y), (w - 15, bar_y + bh), COLOR_DARK, -1)
    if confirm_prog > 0:
        cv2.rectangle(frame, (w - 145, bar_y),
                      (w - 145 + int(bw * confirm_prog), bar_y + bh), COLOR_FIRE, -1)
    cv2.putText(frame, f'Confirm: {confirm_prog*CONFIRM_SECS:.1f}s / {CONFIRM_SECS}s',
                (w - 145, bar_y + 20), cv2.FONT_HERSHEY_SIMPLEX,
                0.32, COLOR_GRAY, 1, cv2.LINE_AA)

    # ── Filter status row ──
    filter_y = h - 130 + 100
    filters = [
        ('SIZE', not (n_fire == 0 and n_smoke == 0), COLOR_GREEN),
        ('GROWTH', growing, COLOR_FIRE),
        ('SMOKE+FIRE', n_fire > 0 and n_smoke > 0, COLOR_WARNING),
    ]
    fx = w // 2 - 160
    for fname, active, fcolor in filters:
        col = fcolor if active else COLOR_GRAY
        cv2.putText(frame, f'[{fname}]',
                    (fx, filter_y), cv2.FONT_HERSHEY_SIMPLEX,
                    0.32, col, 1, cv2.LINE_AA)
        fx += 115

    # ── Bottom hint ──
    cv2.putText(frame, 'Q = Quit   S = Screenshot   R = Reset',
                (w // 2 - 145, h - 8),
                cv2.FONT_HERSHEY_SIMPLEX, 0.33, COLOR_GRAY, 1, cv2.LINE_AA)

    # ── Custom bounding boxes ──
    for info in boxes_info:
        x1, y1, x2, y2, label, conf, cls = info
        box_color = COLOR_FIRE if cls == 0 else COLOR_SMOKE
        cv2.rectangle(frame, (x1, y1), (x2, y2), box_color, 2)
        label_text = f'{label} {conf:.0%}'
        (tw, th), _ = cv2.getTextSize(label_text, cv2.FONT_HERSHEY_SIMPLEX, 0.5, 1)
        cv2.rectangle(frame, (x1, y1 - th - 10), (x1 + tw + 8, y1), box_color, -1)
        cv2.putText(frame, label_text, (x1 + 4, y1 - 5),
                    cv2.FONT_HERSHEY_SIMPLEX, 0.5, COLOR_WHITE, 1, cv2.LINE_AA)

    return frame

# ============================================================
# MAIN PROCESS FRAME
# ============================================================

def process_frame(frame):
    global alarm_active, last_email_time
    global frame_count, fps_time, current_fps
    global initial_fire_size, fire_first_seen, confirm_start
    global fire_size_history, smoke_size_history

    # FPS
    frame_count += 1
    if frame_count % 15 == 0:
        current_fps = 15 / (time.time() - fps_time + 1e-5)
        fps_time = time.time()

    # Enhance hazy frame
    enhanced = enhance_hazy_frame(frame)

    # Run detection
    results = model.predict(enhanced, conf=0.3, verbose=False, imgsz=416)[0]

    fire_detected  = False
    smoke_detected = False
    n_fire = n_smoke = 0
    boxes_info = []
    current_fire_size  = 0
    current_smoke_size = 0

    if results.boxes is not None and len(results.boxes) > 0:
        for box in results.boxes:
            cls  = int(box.cls)
            conf = float(box.conf)

            # Skip size false alarms
            if is_false_alarm_size(box, frame.shape):
                continue

            size_ratio = get_box_size_ratio(box, frame.shape)
            x1, y1, x2, y2 = [int(v) for v in box.xyxy[0].tolist()]
            label = 'FIRE' if cls == 0 else 'SMOKE'
            boxes_info.append((x1, y1, x2, y2, label, conf, cls))

            if cls == 0 and conf >= FIRE_CONFIDENCE:
                fire_detected = True
                n_fire += 1
                current_fire_size = max(current_fire_size, size_ratio)

            elif cls == 1 and conf >= SMOKE_CONFIDENCE:
                smoke_detected = True
                n_smoke += 1
                current_smoke_size = max(current_smoke_size, size_ratio)

    # ── Track fire size history ──
    if fire_detected:
        fire_size_history.append(current_fire_size)
        if initial_fire_size is None:
            initial_fire_size = current_fire_size
            fire_first_seen   = time.time()
            print(f'Fire first detected! Initial size: {initial_fire_size:.3f}')
    else:
        # Reset fire tracking when fire disappears
        fire_size_history.clear()
        initial_fire_size = None
        fire_first_seen   = None

    if not smoke_detected:
        smoke_size_history.clear()

    # ── Growth detection ──
    growing = False
    if fire_detected and initial_fire_size and initial_fire_size > 0:
        growing = is_fire_growing(current_fire_size)

    # ============================================================
    # SMART ALARM LOGIC
    # ============================================================

    trigger_alarm = False
    alarm_reason  = ''

    # Rule 1: BOTH fire AND smoke detected simultaneously → instant alarm
    if INSTANT_ALARM_BOTH and fire_detected and smoke_detected:
        trigger_alarm = True
        alarm_reason  = 'FIRE + SMOKE detected simultaneously!'

    # Rule 2: Fire is GROWING → real fire, not cooking
    elif fire_detected and growing:
        if confirm_start is None:
            confirm_start = time.time()
        confirm_elapsed = time.time() - confirm_start
        if confirm_elapsed >= CONFIRM_SECS:
            trigger_alarm = True
            alarm_reason  = f'Fire growing! Confirmed after {CONFIRM_SECS}s'
    else:
        # Reset confirm timer if fire stops growing
        if not fire_detected:
            confirm_start = None

    # ── Trigger or clear alarm ──
    if trigger_alarm:
        if not alarm_active:
            alarm_active = True
            play_alarm()
            shot = save_screenshot(frame, 'ALARM')
            send_email_alert(shot, alarm_reason)
            print(f'ALARM TRIGGERED: {alarm_reason}')
    else:
        if alarm_active and not fire_detected and not smoke_detected:
            alarm_active  = False
            confirm_start = None
            stop_alarm()
            print('All clear! Alarm stopped.')

    # ── Status text ──
    if alarm_active:
        status = 'FIRE ALARM! EVACUATE NOW!'
        reason = alarm_reason
    elif fire_detected and smoke_detected:
        status = 'WARNING: Fire + Smoke Detected!'
        reason = 'Alarm will trigger immediately'
    elif fire_detected and growing:
        elapsed = time.time() - confirm_start if confirm_start else 0
        status = f'WARNING: Fire Growing! ({elapsed:.1f}s / {CONFIRM_SECS}s)'
        reason = 'Confirming... alarm soon'
    elif fire_detected:
        status = 'Fire Detected - Monitoring...'
        reason = 'Checking if cooking or real fire (watching growth rate)'
    elif smoke_detected:
        status = 'Smoke Detected - Monitoring...'
        reason = 'Watching for fire + smoke combination'
    else:
        status = 'All Clear - Monitoring Active'
        reason = f'Size filter: {SIZE_THRESHOLD*100:.0f}% | Growth: {GROWTH_THRESHOLD*100:.0f}% | Instant: Fire+Smoke'

    return draw_ui(
        frame, status, reason,
        fire_detected, smoke_detected,
        current_fire_size, current_fps,
        n_fire, n_smoke, alarm_active,
        growing, boxes_info
    )

# ============================================================
# RUN MODES
# ============================================================

def run_on_webcam():
    global alarm_active, initial_fire_size, fire_first_seen, confirm_start
    cap = cv2.VideoCapture(0)
    if not cap.isOpened():
        print('No webcam found!')
        return
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 1280)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 720)
    print('Webcam started. Press Q to quit, S to screenshot, R to reset.')
    while True:
        ret, frame = cap.read()
        if not ret:
            break
        annotated = process_frame(frame)
        cv2.imshow('AI Fire Risk Detection System v3', annotated)
        key = cv2.waitKey(1) & 0xFF
        if key == ord('q'):
            break
        elif key == ord('s'):
            save_screenshot(annotated, 'manual')
        elif key == ord('r'):
            alarm_active = False
            initial_fire_size = fire_first_seen = confirm_start = None
            fire_size_history.clear()
            smoke_size_history.clear()
            stop_alarm()
            print('System reset!')
    cap.release()
    cv2.destroyAllWindows()
    stop_alarm()

def run_on_video(video_path):
    global alarm_active, initial_fire_size, fire_first_seen, confirm_start
    cap = cv2.VideoCapture(video_path)
    if not cap.isOpened():
        print(f'Cannot open: {video_path}')
        return
    fw  = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
    fh  = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
    fps = int(cap.get(cv2.CAP_PROP_FPS))
    total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
    out = cv2.VideoWriter(
        f'{SCREENSHOT_DIR}/detected_{os.path.basename(video_path)}',
        cv2.VideoWriter_fourcc(*'mp4v'), fps, (fw, fh))
    cnt = 0
    while True:
        ret, frame = cap.read()
        if not ret:
            break
        annotated = process_frame(frame)
        out.write(annotated)
        cv2.imshow('AI Fire Risk Detection System v3', annotated)
        cnt += 1
        if cnt % 100 == 0:
            print(f'  {cnt}/{total} frames')
        key = cv2.waitKey(1) & 0xFF
        if key == ord('q'):
            break
        elif key == ord('s'):
            save_screenshot(annotated, 'manual')
        elif key == ord('r'):
            alarm_active = False
            initial_fire_size = fire_first_seen = confirm_start = None
            fire_size_history.clear()
            stop_alarm()
    cap.release()
    out.release()
    cv2.destroyAllWindows()
    stop_alarm()
    print(f'Saved to {SCREENSHOT_DIR}/')

def run_on_images(folder):
    global alarm_active, initial_fire_size, fire_first_seen, confirm_start
    images = (glob.glob(f'{folder}/*.jpg') +
              glob.glob(f'{folder}/*.png') +
              glob.glob(f'{folder}/*.jpeg'))
    if not images:
        print(f'No images in {folder}')
        return
    print(f'Processing {len(images)} images...')
    for img_path in images:
        frame = cv2.imread(img_path)
        if frame is None:
            continue
        annotated = process_frame(frame)
        cv2.imwrite(f'{SCREENSHOT_DIR}/detected_{os.path.basename(img_path)}', annotated)
        cv2.imshow('AI Fire Risk Detection System v3', annotated)
        if cv2.waitKey(2000) & 0xFF == ord('q'):
            break
    cv2.destroyAllWindows()
    stop_alarm()
    print(f'Done! Saved to {SCREENSHOT_DIR}/')

# ============================================================
# ENTRY POINT
# ============================================================

if __name__ == '__main__':
    print('\n' + '=' * 55)
    print('   AI FIRE RISK DETECTION SYSTEM  v3.0')
    print('   Model: final_best.pt  |  94.8% mAP')
    print('   Smart False Alarm Filtering:')
    print(f'   - Size filter: >{SIZE_THRESHOLD*100:.0f}% of frame')
    print(f'   - Growth rate: >{GROWTH_THRESHOLD*100:.0f}% growth = real fire')
    print(f'   - Fire+Smoke: instant alarm')
    print(f'   - Confirm time: {CONFIRM_SECS}s after growth detected')
    print('=' * 55)
    print('\n  1. Webcam (live detection)')
    print('  2. Video file')
    print('  3. Images folder')
    choice = input('\n  Enter choice (1/2/3): ').strip()
    if choice == '1':
        run_on_webcam()
    elif choice == '2':
        path = input('  Video path (Enter = test_video.mp4): ').strip() or 'test_video.mp4'
        run_on_video(path)
    elif choice == '3':
        folder = input('  Folder path (Enter = test_images): ').strip() or 'test_images'
        run_on_images(folder)
    else:
        print('Invalid choice!')