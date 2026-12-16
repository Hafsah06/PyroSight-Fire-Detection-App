
# 🔥 PyroSight – AI-Powered Residential Home Fire Safety System

**PyroSight** is an AI-powered fire safety system designed specifically for residential homes. It combines computer vision, machine learning, and sensor-based analysis to support early fire-risk awareness and real-time detection of fire, smoke, and sparks.

The system brings together custom model training, sensor-fusion components, a Python backend, and a Flutter mobile application.

**Developer:** Hafsah Akhtar  
**Project Type:** Final Year Project (FYP)  
**Domain:** Artificial Intelligence | Machine Learning | Computer Vision | Residential Home Safety

---

## 🏠 Project Overview

Fire incidents in homes can threaten lives and cause significant property damage. PyroSight aims to support residential fire safety by combining two complementary capabilities:

- **Fire-Risk Prediction:** Analyses sensor readings using machine-learning components to help identify potentially hazardous conditions.
- **Visual Detection:** Uses a custom-trained YOLOv8m model for detecting fire, smoke, and sparks from visual input.

These components are integrated with a backend and mobile application to provide a unified home fire-safety platform.

## ✨ Key Features

### 1. AI-Based Fire-Risk Prediction
- Processes sensor readings for fire-risk assessment.
- Uses trained machine-learning components for predictive analysis.
- Includes a sensor-fusion pipeline.

### 2. Real-Time Visual Detection
- Uses a custom-trained YOLOv8m model.
- Targets fire, smoke, and spark detection from visual input.

### 3. Sensor Fusion
- Combines sensor information for fire-risk assessment.
- Connects sensor-processing and prediction components.

### 4. Flutter Mobile Application
- Built with Flutter and Dart.
- Provides the mobile application interface for PyroSight.

### 5. Backend Integration
- Uses Python and Flask components.
- Connects application and AI-processing components.

### 6. Fire-Safety Alerts
- Supports fire-safety alert functionality as implemented in the application.

---

## 🏗️ System Architecture

PyroSight can be viewed as three cooperating layers:

1. **Input Layer:** Sensor readings and camera/video input.
2. **AI Processing Layer:** Sensor processing, sensor fusion, fire-risk prediction, and YOLOv8m visual detection.
3. **Application Layer:** Python backend services and the Flutter mobile application.

```mermaid
flowchart TD
    A[Home Sensor Readings] --> B[Sensor Processing]
    B --> C[Sensor Fusion]
    C --> D[Fire-Risk Prediction]

    E[Camera or Video Input] --> F[Custom-Trained YOLOv8m]
    F --> G[Fire, Smoke, and Spark Detection]

    D --> H[Python Backend]
    G --> H
    H --> I[Flutter Mobile Application]
    I --> J[Home Monitoring and Fire-Safety Alerts]
```

*The diagram is a high-level conceptual view. Refer to the source code and configuration for the exact runtime data flow.*

---

## 🧠 AI and Model Artifacts

The repository contains the following model and pipeline files:

| Model File | Description |
|---|---|
| `baseline_xgb_final.pkl` | XGBoost model artifact |
| `final_best.pt` | PyTorch model artifact |
| `fire_fusion_pipeline.joblib` | Serialized fire-fusion pipeline |
| `fire_smoke_spark_detector.pt` | Fire, smoke, and spark detection model artifact |
| `optimized150.pt` | Optimized YOLO model artifact |

### Computer Vision
- **Model Family:** YOLOv8
- **Variant:** YOLOv8m (Medium)
- **Target Classes:** Fire, Smoke, and Sparks

The YOLOv8m model was custom-trained as part of the PyroSight development work. Model files and their underlying framework remain subject to applicable third-party license terms.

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

## 📂 Repository Structure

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
├── THIRD_PARTY_NOTICES.md
└── MODEL_LICENSES.md
```

---

## ⚙️ Installation and Setup

### Prerequisites

Install the tools required for the components you intend to run:

- Git
- Python
- Flutter SDK and Dart SDK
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

If you are setting up the Fire-and-Smoke-Detection component, install its listed dependencies:

```bash
pip install -r Fire-and-Smoke-Detection/requirements.txt
```

### 5. Configure Firebase and Backend Services

Configure Firebase and the required backend settings for your development environment. Check the relevant source files to identify the correct entry point and required configuration for the component you want to run.

**Security:** Do not commit private keys, service-account credentials, passwords, or private API tokens. Keep secrets in local environment configuration that is excluded from version control.

*The exact run commands and configuration can vary by component. Consult the relevant source files and requirements before starting individual services.*

---

## 📊 Datasets and Development Resources

The repository includes supporting data files and development resources, including:

- `Indoor Fire Dataset with Distributed Multi-Sensor Nodes.csv`
- `detect_dataset.csv`
- Jupyter notebooks
- Trained model and pipeline artifacts

Dataset sources, attribution, and redistribution permissions must be checked against the terms that apply to each dataset.

---

## 🎯 Project Objectives

- Develop an AI-assisted fire-safety system for residential homes.
- Support early awareness of potentially hazardous conditions.
- Detect fire, smoke, and sparks using computer vision.
- Integrate sensor information with machine-learning and sensor-fusion components.
- Provide a mobile application interface for the system.
- Support home monitoring and fire-safety alerts.

---

## 🚀 Future Enhancements

- Evaluate model performance across varied residential environments.
- Improve robustness under different lighting and sensor conditions.
- Expand sensor integration and monitoring capabilities.
- Improve alert delivery and notification workflows.
- Conduct further testing of the complete integrated system.

---

## 👩‍💻 Developer

**Hafsah Akhtar**  
PyroSight – AI-Powered Residential Home Fire Safety System

PyroSight was developed as an academic project, incorporating original application development, model training, backend integration, and system development alongside acknowledged third-party components.

---

## 📜 License and Third-Party Acknowledgements

The repository includes original project work and third-party components. Each component must be used in accordance with the license that applies to it.

- The root `LICENSE` file identifies the proposed project licensing terms.
- The adapted `Fire-and-Smoke-Detection` component retains its original MIT license in `Fire-and-Smoke-Detection/LICENSE`.
- Ultralytics YOLOv8 is subject to its applicable AGPL-3.0 or Enterprise licensing terms.
- Other software dependencies, model artifacts, and datasets may have separate license and redistribution conditions.

See:

- [`LICENSE`](LICENSE)
- [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md)
- [`MODEL_LICENSES.md`](MODEL_LICENSES.md)
- [`Fire-and-Smoke-Detection/LICENSE`](Fire-and-Smoke-Detection/LICENSE)

---

**PyroSight – Bringing AI-Assisted Fire Safety to Residential Homes.** 🔥
