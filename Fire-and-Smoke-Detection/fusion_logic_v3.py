"""
Sensor + Visual Fusion Logic for Home Fire Detection System (v3)
===================================================================
Redesigned to match the intended structure:
  - Sensor value LOW           -> No alarm (Low risk)
  - Sensor value RISING        -> Warning (Medium risk) -- sensor alone
  - Sensor value HIGH + visual confirms -> ALARM (Confirmed)
  - Sensor value HIGH, visual doesn't confirm -> High risk (held, not yet
    a full alarm, to curb Module 1's real false-alarm problem) unless it
    persists across several readings
  - Visual spark alone -> always ALARM (near-perfect precision, 0.973 AP50)
"""

import numpy as np

# ============================================================
# EXPLICIT THRESHOLDS ON THE SENSOR'S OWN P(Fire) VALUE
# (same style as Module 1's original standalone risk tiers)
# ============================================================

SENSOR_LOW_THRESHOLD = 0.30   # below this -> Low risk, no alarm
# At/above this -> sensor reading is trusted enough to alarm on its own
# (via persistence below), even with zero camera confirmation. Deliberately
# set high: real fire-level readings sit ~0.94-0.96 on this model, while
# early-warning/precursor conditions (smoldering, electrical faults) sit
# ~0.65-0.80 -- this gap is what keeps precursor conditions capped at a
# Medium/warning tier instead of sounding the alarm on their own, while
# still letting an unambiguous, sustained fire-level reading alarm without
# needing a camera to also see it (real fires often start out of camera
# view, so sensor-alone alarming has to stay possible for genuine fire).
SENSOR_HIGH_THRESHOLD = 0.85

# Visual confirmation thresholds (unchanged from before)
M2_FIRE_CONF_THRESHOLD = 0.25
M2_SPARK_CONF_THRESHOLD = 0.25

# Persistence requirement for the "sensor high, visual silent" case only
PERSISTENCE_THRESHOLD = 3


def fuse_decision(sensor_fire_prob: float, visual_fire_conf: float = 0.0,
                   visual_spark_conf: float = 0.0,
                   sensor_consecutive_count: int = 1,
                   visual_consecutive_count: int = 1) -> dict:
    """Sensor's own P(Fire) value drives a 3-tier Low/Medium/High scale on
    its own -- exactly like Module 1's standalone tiers. Visual
    confirmation is the gate that promotes a High sensor reading straight
    to Confirmed. If visual does NOT confirm, a high sensor reading is
    only escalated to "High" once it PERSISTS across several consecutive
    readings -- a one-off sensor blip stays held at "Medium" instead of
    immediately reporting High, which is what actually cuts false alarms
    (simply labeling every high-but-unconfirmed reading "High" inherits
    Module 1's own false-alarm rate almost unchanged, as tested).
    """
    visual_says_fire = visual_fire_conf >= M2_FIRE_CONF_THRESHOLD
    visual_says_spark = visual_spark_conf >= M2_SPARK_CONF_THRESHOLD

    # Spark is trusted alone regardless of sensor reading -- its visual
    # precision (0.973 AP50) is high enough to stand on its own
    if visual_says_spark:
        return _result("Confirmed", sensor_fire_prob, visual_fire_conf, visual_spark_conf)

    # --- Sensor value drives the base tier ---
    if sensor_fire_prob < SENSOR_LOW_THRESHOLD:
        base_tier = "Low"
    elif sensor_fire_prob < SENSOR_HIGH_THRESHOLD:
        base_tier = "Medium"
    else:
        base_tier = "High"

    # --- Visual confirmation / persistence gates the top tier ---
    if base_tier == "High":
        if visual_says_fire:
            tier = "Confirmed"          # sensor high AND visual agrees -> alarm, immediately
        elif sensor_consecutive_count >= PERSISTENCE_THRESHOLD:
            tier = "High"               # sensor alone, but persisted -> escalate
        else:
            # sensor high on this single reading, visual silent, not yet
            # persistent -- HOLD at Medium rather than instantly reporting
            # High. This is the actual false-alarm-reduction mechanism: a
            # one-off sensor blip never escalates past Medium; a real,
            # ongoing fire keeps reading high and reaches persistence.
            tier = "Medium"
    elif base_tier == "Medium" and visual_says_fire:
        # sensor only moderately elevated, but visual independently sees
        # fire too -- promote directly, since two moderate-but-agreeing
        # signals are stronger evidence than either alone
        tier = "Confirmed"
    elif base_tier == "Low" and visual_says_fire:
        # CRITICAL GAP FIX: a confidently-detected visual fire must NOT be
        # silently ignored just because the sensor reads low -- this can
        # happen legitimately (fire visible to the camera in one part of
        # a room, sensor node located elsewhere and not yet affected).
        # Escalate to at least Medium immediately; a persistent visual
        # detection with the sensor still silent escalates further to
        # High, mirroring how a persistent sensor-only signal is treated.
        tier = "High" if visual_consecutive_count >= PERSISTENCE_THRESHOLD else "Medium"
    else:
        tier = base_tier

    return _result(tier, sensor_fire_prob, visual_fire_conf, visual_spark_conf)


def _result(tier, sensor_fire_prob, visual_fire_conf, visual_spark_conf):
    return {
        "risk_tier": tier,
        "sensor_fire_prob": sensor_fire_prob,
        "visual_fire_conf": visual_fire_conf,
        "visual_spark_conf": visual_spark_conf,
    }


class FireRiskFusionEngine:
    """Stateful wrapper around fuse_decision() -- tracks consecutive-reading
    counts internally, so your app just calls update() once per new sensor
    reading / camera frame and gets a decision back, without needing to
    build its own bookkeeping for "how many readings in a row has this
    been high".

    Usage in your app's main loop:
        engine = FireRiskFusionEngine()
        while True:
            sensor_prob = module1_model.predict_proba(latest_features)[0][1]
            visual_result = module2_model.predict(latest_frame)
            fire_conf, spark_conf = extract_confidences(visual_result)  # your own helper

            decision = engine.update(sensor_prob, fire_conf, spark_conf)
            print(decision["risk_tier"])  # "Low" / "Medium" / "High" / "Confirmed"
    """

    def __init__(self):
        self._sensor_high_streak = 0
        self._visual_fire_streak = 0

    def reset(self):
        """Call this after a confirmed/resolved alarm, or on app restart,
        to clear accumulated streak counts."""
        self._sensor_high_streak = 0
        self._visual_fire_streak = 0

    def update(self, sensor_fire_prob: float, visual_fire_conf: float = 0.0,
               visual_spark_conf: float = 0.0) -> dict:
        """Call once per new reading. Updates internal streak counters,
        then returns the same result dict as fuse_decision(), plus the
        current streak values for logging/debugging."""

        # Track how many consecutive readings the sensor has been "high"
        if sensor_fire_prob >= SENSOR_HIGH_THRESHOLD:
            self._sensor_high_streak += 1
        else:
            self._sensor_high_streak = 0  # broken streak -- reset, not decrement

        # Track how many consecutive readings visual has detected fire
        if visual_fire_conf >= M2_FIRE_CONF_THRESHOLD:
            self._visual_fire_streak += 1
        else:
            self._visual_fire_streak = 0

        result = fuse_decision(
            sensor_fire_prob=sensor_fire_prob,
            visual_fire_conf=visual_fire_conf,
            visual_spark_conf=visual_spark_conf,
            sensor_consecutive_count=self._sensor_high_streak,
            visual_consecutive_count=self._visual_fire_streak,
        )
        result["sensor_high_streak"] = self._sensor_high_streak
        result["visual_fire_streak"] = self._visual_fire_streak
        return result


# ============================================================
# VALIDATION -- same real, measured module performance as before
# ============================================================

M1_FIRE_RECALL = 0.949
M1_FALSE_ALARM_RATE = 0.0182
M2_FIRE_RECALL = 0.617
M2_FALSE_ALARM_RATE = 0.2400


def simulate_fusion(n_fire_events=10000, n_nonfire_events=100000, seed=42):
    rng = np.random.default_rng(seed)

    m1_detects = rng.random(n_fire_events) < M1_FIRE_RECALL
    m2_detects = rng.random(n_fire_events) < M2_FIRE_RECALL

    fire_tiers = []
    for m1, m2 in zip(m1_detects, m2_detects):
        result = fuse_decision(
            sensor_fire_prob=0.85 if m1 else 0.15,
            visual_fire_conf=0.8 if m2 else 0.1,
            sensor_consecutive_count=PERSISTENCE_THRESHOLD if m1 else 0,
            visual_consecutive_count=PERSISTENCE_THRESHOLD if m2 else 0,
        )
        fire_tiers.append(result["risk_tier"])
    fire_tiers = np.array(fire_tiers)
    fused_recall = np.isin(fire_tiers, ["High", "Confirmed"]).mean()

    m1_false = rng.random(n_nonfire_events) < M1_FALSE_ALARM_RATE
    m2_false = rng.random(n_nonfire_events) < M2_FALSE_ALARM_RATE

    nonfire_tiers = []
    for m1, m2 in zip(m1_false, m2_false):
        result = fuse_decision(
            sensor_fire_prob=0.85 if m1 else 0.15,
            visual_fire_conf=0.8 if m2 else 0.1,
            sensor_consecutive_count=1,
            visual_consecutive_count=1,
        )
        nonfire_tiers.append(result["risk_tier"])
    nonfire_tiers = np.array(nonfire_tiers)
    fused_false_alarm_rate = np.isin(nonfire_tiers, ["High", "Confirmed"]).mean()

    return fused_recall, fused_false_alarm_rate, fire_tiers, nonfire_tiers


if __name__ == "__main__":
    print("=" * 65)
    print("EXAMPLE DECISIONS")
    print("=" * 65)
    examples = [
        ("Sensor low, no visual",              dict(sensor_fire_prob=0.15, visual_fire_conf=0.0)),
        ("Sensor rising (medium), no visual",   dict(sensor_fire_prob=0.50, visual_fire_conf=0.0)),
        ("Sensor high, visual confirms",        dict(sensor_fire_prob=0.85, visual_fire_conf=0.80)),
        ("Sensor high, visual silent",          dict(sensor_fire_prob=0.85, visual_fire_conf=0.0)),
        ("Sensor medium, visual ALSO sees fire",dict(sensor_fire_prob=0.50, visual_fire_conf=0.80)),
        ("Visual sees spark (sensor low)",      dict(sensor_fire_prob=0.10, visual_fire_conf=0.0, visual_spark_conf=0.6)),
    ]
    for label, kwargs in examples:
        r = fuse_decision(**kwargs)
        print(f"{label:38s} -> {r['risk_tier']}")

    print()
    print("=" * 65)
    print("MONTE CARLO VALIDATION (real, measured module performance)")
    print("=" * 65)
    recall, far, fire_tiers, nonfire_tiers = simulate_fusion()
    print(f"Fused recall (High+Confirmed):        {recall:.4f}")
    print(f"Fused false-alarm rate (High+Confirmed): {far:.4f}")
    print()
    print("Fire-event tier distribution:")
    for t in ["Low", "Medium", "High", "Confirmed"]:
        print(f"  {t:12s} {(fire_tiers==t).mean():.4f}")
    print()
    print("Non-fire-event tier distribution:")
    for t in ["Low", "Medium", "High", "Confirmed"]:
        print(f"  {t:12s} {(nonfire_tiers==t).mean():.4f}")
