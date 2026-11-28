from app.main import app


def test_index():
    resp = app.test_client().get("/")
    assert resp.status_code == 200
    assert resp.get_json()["service"] == "gccdahm-demo"


def test_welcome():
    resp = app.test_client().get("/welcome")
    assert resp.status_code == 200
    assert "text/html" in resp.headers["Content-Type"]
    assert "GCCDFest 2026" in resp.get_data(as_text=True)
