"""Tiny demo API. The agent's job in the demo is to change this file."""
import os
from flask import Flask, jsonify

app = Flask(__name__)


@app.get("/")
def index():
    return jsonify(service="gccdahm-demo", message="Hello from Cloud Run")


@app.get("/welcome")
def welcome():
    revision = os.environ.get("K_REVISION", "local")
    html = f"""<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>GCCDFest 2026</title>
    <style>
        body {{
            background-color: white;
            color: #202124;
            font-family: system-ui, sans-serif;
            text-align: center;
            padding: 2rem;
            margin: 0;
            display: flex;
            flex-direction: column;
            align-items: center;
            justify-content: center;
            min-height: 100vh;
        }}
        .greetings {{ margin-bottom: 2rem; }}
        .greetings p {{ margin: 0.2rem 0; font-size: 1.2rem; }}
        h1 {{ font-size: 2.5rem; margin: 1rem 0; font-weight: 700; }}
        .c1 {{ color: #4285f4; }}
        .c2 {{ color: #ea4335; }}
        .c3 {{ color: #fbbc04; }}
        .c4 {{ color: #34a853; }}
        .info {{ margin: 1.5rem 0; font-size: 1.1rem; }}
        .info p {{ margin: 0.5rem 0; }}
        footer {{ margin-top: 3rem; font-size: 0.8rem; color: #5f6368; }}
        footer p {{ margin: 0.2rem 0; }}
    </style>
</head>
<body>
    <div class="greetings">
        <p>🇮🇳 કેમ છો, Ahmedabad?</p>
        <p>🇩🇪 Wie geht's, Ahmedabad?</p>
    </div>
    <h1>
        <span class="c1">Welcome</span>
        <span class="c2">to</span>
        <span class="c3">GCCDFest</span>
        <span class="c4">2026!</span>
    </h1>
    <div class="info">
        <p>Google Cloud Community Day &middot; Sat, 28 Nov 2026</p>
        <p>From Local to Cloud Run: A Safe Path for AI-Written Code</p>
    </div>
    <footer>
        <p>Written by Gemini CLI in a Docker Sandbox, deployed by Cloud Build</p>
        <p>Revision: {revision}</p>
    </footer>
</body>
</html>"""
    return html


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", 8080)))
