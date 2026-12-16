from flask import Flask, jsonify
from flask_cors import CORS
import numpy as np

app = Flask(__name__)
CORS(app)

def risk_level(score):
    if score < 0.3:
        return "Low Risk"
    elif score < 0.6:
        return "Medium Risk"
    else:
        return "High Risk"

@app.route('/current-risk', methods=['GET'])
def get_current_risk():
    num_samples = 50
    electrical_risk = np.random.rand(num_samples)
    fire_risk = np.random.rand(num_samples)
    w_elec = 0.5
    w_fire = 0.5
    final_risk = w_elec * electrical_risk + w_fire * fire_risk
    current_score = final_risk[-1]
    current_label = risk_level(current_score)
    return jsonify({
        'risk_level': current_label,
        'risk_score': round(float(current_score), 2)
    })

if __name__ == '__main__':
    app.run(host='0.0.0.0', port=5000, debug=True)