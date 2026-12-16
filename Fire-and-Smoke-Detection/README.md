# 🔥 PyroSight – AI-Powered Residential Home Fire Safety System

**PyroSight** is an AI-powered fire safety system specifically designed for residential homes. It combines computer vision, machine learning and sensor-based analysis to support early fire-risk prediction and real-time detection of fire, smoke and sparks.

The system integrates custom-trained AI models, sensor fusion, a Python Flask backend and a Flutter mobile application to provide a unified home fire-safety solution.

**Developed by:** Hafsah Akhtar 
**Project Type:** Final Year Project (FYP)  
**Domain:** Artificial Intelligence | Machine Learning | Computer Vision | Smart Home Safety

---

## 🏠 Project Overview

Fire incidents in residential homes can cause serious damage to property and threaten human lives. Early identification of potential fire hazards is important for improving home safety.

PyroSight aims to address this challenge through two complementary approaches:

- **Fire Risk Prediction:** Analyzes sensor readings using machine-learning techniques to identify potentially dangerous conditions.
- **Real-Time Visual Detection:** Uses a custom-trained YOLOv8m computer-vision model to detect fire, smoke and sparks from visual input.

The system combines these components through a backend and mobile application to support home monitoring and fire-safety alerts.

## ✨ Key Features

### 1. AI-Based Fire Risk Prediction
- Processes sensor readings to assess potential fire risks.
- Uses trained machine-learning models for predictive analysis.
- Supports risk assessment through the sensor-fusion pipeline.

### 2. Real-Time Fire, Smoke and Spark Detection
- Uses a custom-trained YOLOv8m model.
- Detects fire, smoke and sparks from visual input.
- Supports computer-vision-based monitoring.

### 3. Sensor Fusion
- Integrates sensor information for fire-risk assessment.
- Combines multiple inputs through the fire-fusion pipeline.

### 4. Mobile Application
- Built using Flutter and Dart.
- Provides the application interface for the PyroSight system.
- Integrates with backend services.

### 5. Backend Integration
- Developed using Python and Flask.
- Connects application and AI-processing components.

### 6. Fire-Safety Alerts
- Supports alert and notification functionality for fire-related events.

---

## 🏗️ System Architecture

PyroSight is organized into three main layers:

1. **Input Layer:** Sensor readings and camera/video input.
2. **AI Processing Layer:** Fire-risk prediction, sensor fusion and YOLOv8m visual detection.
3. **Application Layer:** Flask backend and Flutter mobile application.

```mermaid
flowchart TD
    A[Home Sensors] --> B[Sensor Data Processing]
    B --> C[Sensor Fusion]
    C --> D[Fire Risk Prediction]

    E[Camera / Video Input] --> F[Custom-Trained YOLOv8m]
    F --> G[Fire, Smoke and Spark Detection]

    D --> H[Python Flask Backend]
    G --> H

    H --> I[Flutter Mobile Application]
    I --> J[Home Fire-Safety Monitoring and Alerts]
```

---

## 🧠 Machine Learning and AI Models

PyroSight includes multiple trained model artifacts used in its AI and prediction components.

| Model File | Component / Description |
|---|---|
| `baseline_xgb_final.pkl` | XGBoost model artifact |
| `final_best.pt` | Trained PyTorch model |
| `fire_fusion_pipeline.joblib` | Serialized fire-fusion pipeline |
| `fire_smoke_spark_detector.pt` | Fire, smoke and spark detection model |
| `optimized150.pt` | Optimized YOLO model artifact |

### Computer Vision

**Model family:** YOLOv8  
**Model variant:** YOLOv8m (Medium)  
**Detection classes:** Fire, Smoke and Sparks

The model was custom-trained as part of the PyroSight development work.

---

## 🛠️ Technologies Used

| Category | Technologies |
|---|---|
| Mobile Development | Flutter, Dart |
| Backend Development | Python, Flask |
| Computer Vision | YOLOv8m, OpenCV |
| Deep Learning | PyTorch |
| Machine Learning | Scikit-learn, XGBoost |
| Model Serialization | Joblib, Pickle |
| Cloud Integration | Firebase |
| Version Control | Git, GitHub |

---

## 📂 Project Structure

```text
PyroSight-Fire-Detection-App/
│
├── Fire-and-Smoke-Detection/
│   ├── LICENSE
│   ├── README.md
│   ├── requirements.txt
│   ├── server.py
│   ├── YOLOv8.py
│   ├── YOLOv8LiveCam.py
│   ├── fusion_logic_v3.py
│   ├── fusion_system.py
│   ├── fire_detection_system.py
│   ├── baseline_xgb_final.pkl
│   ├── final_best.pt
│   ├── fire_fusion_pipeline.joblib
│   ├── fire_smoke_spark_detector.pt
│   └── optimized150.pt
│
├── android/
├── assets/
├── ios/
├── lib/
├── linux/
├── macos/
├── web/
├── windows/
│
├── app.py
├── risk_api.py
├── firebase.json
├── pubspec.yaml
├── README.md
└── ...
```

---

## ⚙️ Installation and Setup

### Prerequisites

Install the following development tools:

- Python
- Flutter SDK
- Dart SDK
- Git
- Android Studio or another supported Flutter development environment

### 1. Clone the Repository

```bash
git clone https://github.com/Hafsah06/PyroSight-Fire-Detection-App.git

cd PyroSight-Fire-Detection-App
```

### 2. Set Up the Flutter Application

Install Flutter dependencies:

```bash
flutter pub get
```

Run the application:

```bash
flutter run
```

### 3. Set Up the Python Environment

Create a virtual environment:

```bash
python -m venv venv
```

Activate it on Windows:

```bash
venv\Scripts\activate
```

### 4. Install Backend Dependencies

Install the dependencies listed in the backend requirements file:

```bash
pip install -r Fire-and-Smoke-Detection/requirements.txt
```

### 5. Configure Firebase and Backend Services

Configure Firebase and the required backend settings for your development environment.

Keep private credentials, service-account files, passwords and private API keys outside the repository.

**Note:** The exact backend entry point and configuration depend on the component being run. Refer to the relevant Python scripts and their configuration before launching individual services.

---

## 📊 Datasets and Development Resources

The repository includes supporting datasets and development resources, including:

- `Indoor Fire Dataset with Distributed Multi-Sensor Nodes.csv`
- `detect_dataset.csv`
- Machine-learning model artifacts.
- Python source files and Jupyter notebooks.

Dataset usage and redistribution remain subject to the applicable dataset licenses and terms.

---

## 🎯 Project Objectives

- Develop an AI-based fire safety solution specifically for residential homes.
- Support early identification of potential fire risks.
- Detect fire, smoke and sparks using computer vision.
- Integrate sensor information through machine-learning and sensor-fusion techniques.
- Provide a mobile application for interacting with the system.
- Support timely fire-safety alerts and monitoring.

---

## 🚀 Future Enhancements

- Improve prediction and detection performance.
- Expand residential sensor integration.
- Enhance real-time monitoring capabilities.
- Improve alert delivery and notification workflows.
- Conduct further testing under different residential environmental conditions.

---

## 👩‍💻 Developer

**Hafsah Akhtar**  
AI & Machine Learning | Computer Vision | Data Science

PyroSight was developed as an original academic project, incorporating original application development, model training and system integration alongside appropriately acknowledged third-party components.

---

## 📜 License and Third-Party Acknowledgements

The proposed project-wide open-source licensing approach is **GNU Affero General Public License v3.0 (AGPL-3.0)**, subject to the applicable rights and licenses of third-party components.

The project includes an adapted Fire-and-Smoke-Detection component whose original MIT License and attribution are preserved in its directory.

PyroSight also uses Ultralytics YOLOv8m, which is distributed under AGPL-3.0 by default, or under a separate applicable Enterprise License.

Other dependencies and datasets remain subject to their respective licenses.

See:

- [`LICENSE`](LICENSE)
- [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)
- [`MODEL_LICENSES.md`](MODEL_LICENSES.md)
- [`Fire-and-Smoke-Detection/LICENSE`](Fire-and-Smoke-Detection/LICENSE)

---

**PyroSight – Bringing AI-Powered Fire Safety to Residential Homes.** 🔥
