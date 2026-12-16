# Model and Dataset Licensing Information

This document records the AI model artifacts and datasets included in the PyroSight repository.

## 1. YOLOv8m Computer Vision Model

**Model family:** Ultralytics YOLOv8  
**Variant:** YOLOv8m (Medium)  
**Application:** Residential fire, smoke and spark detection  
**Development:** Custom training performed as part of PyroSight development.

**Licensing:** Ultralytics YOLOv8 is distributed under AGPL-3.0 by default, subject to applicable Enterprise License agreements.

Official information:
https://www.ultralytics.com/license

## 2. Repository Model Artifacts

| File | Recorded Description |
|---|---|
| `baseline_xgb_final.pkl` | XGBoost model artifact |
| `final_best.pt` | Trained PyTorch model |
| `fire_fusion_pipeline.joblib` | Fire-fusion pipeline |
| `fire_smoke_spark_detector.pt` | Fire, smoke and spark detector |
| `optimized150.pt` | Optimized YOLO model artifact |

The exact model architecture, training configuration and individual licensing details should be documented alongside each artifact where applicable.

## 3. Dataset Information

Datasets included in the repository:

- `Indoor Fire Dataset with Distributed Multi-Sensor Nodes.csv`
- `detect_dataset.csv`

Dataset ownership, original source, redistribution permissions and attribution requirements should be checked individually.

Training a model using a dataset does not automatically transfer ownership or redistribution rights over that dataset.

## 4. Important Licensing Notes

- Model files must be used in accordance with the licenses applicable to their underlying software and training frameworks.
- Third-party pretrained weights, if used, retain their applicable licensing conditions.
- Dataset terms must be respected.
- This document is an inventory and acknowledgement, not a substitute for the applicable model or dataset licenses.
