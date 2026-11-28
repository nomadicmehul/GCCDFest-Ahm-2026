"""Tiny demo API. The agent's job in the demo is to change this file."""
import os
from flask import Flask, jsonify, render_template_string

app = Flask(__name__)

WELCOME_HTML = """
<!DOCTYPE html>
<html lang="en">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <title>GCCDFest 2026</title>
    <style>
        body {
            background-color: white;
            color: #202124;
            font-family: system-ui, sans-serif;
            text-align: center;
            margin: 0;
            padding: 40px 20px;
            display: flex;
            flex-direction: column;
            align-items: center;
            justify-content: center;
            min-height: 100vh;
            box-sizing: border-box;
        }
        .greetings {
            margin-bottom: 40px;
        }
        .greeting {
            font-size: 1.25rem;
            margin: 8px 0;
        }
        h1 {
            font-size: 2.5rem;
            margin: 20px 0;
            line-height: 1.2;
        }
        .c1 { color: #4285f4; }
        .c2 { color: #ea4335; }
        .c3 { color: #fbbc04; }
        .c4 { color: #34a853; }
        .info {
            font-weight: 500;
            margin: 20px 0 8px 0;
            font-size: 1.1rem;
        }
        .session {
            margin: 0;
            font-size: 1.1rem;
        }
        footer {
            margin-top: 60px;
            font-size: 0.85rem;
            color: #5f6368;
        }
        footer p {
            margin: 4px 0;
        }
    </style>
</head>
<body>
    <div class="greetings">
        <div class="greeting">🇮🇳 કેમ છો, Ahmedabad?</div>
        <div class="greeting">🇩🇪 Wie geht's, Ahmedabad?</div>
    </div>
    <h1>
        <span class="c1">Welcome</span>
        <span class="c2">to</span>
        <span class="c3">GCCDFest</span>
        <span class="c4">2026!</span>
    </h1>
    <p class="info">Google Cloud Community Day · Sat, 28 Nov 2026</p>
    <p class="session">From Local to Cloud Run: A Safe Path for AI-Written Code</p>
    <footer>
        <p>Written by Gemini CLI in a Docker Sandbox, deployed by Cloud Build</p>
        <p>Revision: {{ revision }}</p>
    </footer>
</body>
</html>
"""


@app.get("/")
def index():
    return jsonify(service="gccdahm-demo", message="Hello from Cloud Run")


@app.get("/welcome")
def welcome():
    revision = os.environ.get("K_REVISION", "local")
    return render_template_string(WELCOME_HTML, revision=revision)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", 8080)))
