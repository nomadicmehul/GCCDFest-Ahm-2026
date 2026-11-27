from app.main import app


def test_index():
    resp = app.test_client().get("/")
    assert resp.status_code == 200
    assert resp.get_json()["service"] == "gccdahm-demo"
