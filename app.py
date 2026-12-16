# app.py
import streamlit as st
import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
from sklearn.preprocessing import StandardScaler
from sklearn.ensemble import RandomForestClassifier
import time
from streamlit_autorefresh import st_autorefresh
st_autorefresh(interval=60 * 1000, key="refresh")

st.set_page_config(page_title="Smart Risk Monitoring", layout="wide")
st.title("🔴 Smart Risk Monitoring Dashboard")

# =========================
# Load Data
# =========================
import os

BASE_DIR = os.path.dirname(__file__)

@st.cache_data
def load_data():
    
    electric_path = os.path.join(BASE_DIR, "detect_dataset.csv")
    fire_path = os.path.join(BASE_DIR, "Indoor Fire Dataset with Distributed Multi-Sensor Nodes.csv")
    electric_df = pd.read_csv(electric_path)
    fire_df = pd.read_csv(fire_path)
    
    # Clean electrical dataset
    electric_df = electric_df.loc[:, ~electric_df.columns.str.contains('^Unnamed')]
    electric_df = electric_df.drop_duplicates().dropna().reset_index(drop=True)
    
    # Clean fire dataset
    fire_df = fire_df.drop_duplicates().dropna().reset_index(drop=True)
    
    return electric_df, fire_df

electric_df, fire_df = load_data()

# =========================
# Feature Engineering - Electrical
# =========================
electric_df['rms_current'] = np.sqrt(electric_df['Ia']**2 + electric_df['Ib']**2 + electric_df['Ic']**2)
electric_df['voltage_magnitude'] = np.sqrt(electric_df['Va']**2 + electric_df['Vb']**2 + electric_df['Vc']**2)
electric_df['power_estimate'] = electric_df['rms_current'] * electric_df['voltage_magnitude']
electric_df['current_unbalance'] = electric_df[['Ia','Ib','Ic']].std(axis=1)

# =========================
# Sidebar - Number of samples to display
# =========================
num_samples = st.sidebar.slider("Select number of rows to display", min_value=10, max_value=200, value=50)

# =========================
# Display Dataset Tables
# =========================
st.subheader("⚡ Electrical Dataset (Cleaned & Feature-Engineered)")
st.dataframe(electric_df.head(num_samples))

st.subheader("🔥 Fire/Environmental Dataset (Cleaned)")
st.dataframe(fire_df.head(num_samples))

# =========================
# Simulate Risk Scores for Dashboard Visualization
# =========================
st.subheader("📊 Simulated Risk Scores")

# For demonstration purposes
electrical_risk = np.random.rand(num_samples)
fire_risk = np.random.rand(num_samples)
w_elec = 0.5
w_fire = 0.5
final_risk = w_elec * electrical_risk + w_fire * fire_risk

def risk_level(score):
    if score < 0.3:
        return "Low Risk"
    elif score < 0.6:
        return "Medium Risk"
    else:
        return "High Risk"

risk_levels = [risk_level(x) for x in final_risk]

st.table(pd.DataFrame({
    "Electrical Risk": electrical_risk,
    "Fire Risk": fire_risk,
    "Final Risk Score": final_risk,
    "Risk Level": risk_levels
}))

# =========================
# Alerts Simulation (live)
# =========================
st.subheader("⚠ Alerts")

# display only the current (latest) risk level
current_score = final_risk[-1]
current_label = risk_level(current_score)
st.markdown(f"**Current risk level:** {current_label} ({current_score:.2f})")

# show a warning banner if it's high
if current_label == "High Risk":
    st.warning("🚨 Current risk is HIGH!")
elif current_label == "Medium Risk":
    st.info("⚠️ Current risk is MEDIUM.")
else:
    st.success("✔️ Current risk is LOW.")

# =========================
# Feature Importance (Mock)
# =========================
st.subheader("📈 Feature Importance (Electrical)")
features = ['rms_current', 'voltage_magnitude', 'power_estimate', 'current_unbalance']
importances = np.random.rand(len(features))

fig, ax = plt.subplots(figsize=(6,4))
ax.barh(features, importances)
ax.set_xlabel("Importance Score")
ax.set_title("Feature Importance")
st.pyplot(fig)

# =========================
# Risk Trend Chart
# =========================
st.subheader("📉 Risk Trend")
st.line_chart(final_risk)