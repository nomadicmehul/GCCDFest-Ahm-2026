"""Tiny demo API. The agent's job in the demo is to change this file."""
import os
from flask import Flask, jsonify

app = Flask(__name__)


@app.get("/")
def index():
    return jsonify(service="gccdahm-demo", message="Hello from Cloud Run")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", 8080)))
