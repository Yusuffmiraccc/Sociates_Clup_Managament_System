import re
import unittest

from app import create_app


class _RejectingAuthRepository:
    def authenticate(self, email, password):
        return None


class WebHttpIntegrationTests(unittest.TestCase):
    def setUp(self):
        self.app = create_app({"TESTING": True, "SECRET_KEY": "http-test-secret"})
        self.app.config["AUTH_REPOSITORY"] = _RejectingAuthRepository()
        self.client = self.app.test_client()

    def test_root_redirects_to_login_interface(self):
        response = self.client.get("/")
        self.assertEqual(response.status_code, 302)
        self.assertEqual(response.headers["Location"], "/login")

    def test_login_returns_rendered_form_and_static_css(self):
        response = self.client.get("/login")
        self.assertEqual(response.status_code, 200)
        self.assertIn("text/html", response.content_type)
        self.assertIn(b'<form method="post" action="/login">', response.data)
        self.assertIn(b'name="email"', response.data)
        self.assertIn(b'name="password"', response.data)
        self.assertRegex(response.data, re.compile(rb'name="csrf_token" value="[^"]+"'))

        css = self.client.get("/static/css/app.css")
        self.assertEqual(css.status_code, 200)
        self.assertTrue(css.data)
        self.assertIn("text/css", css.content_type)
        css.close()

    def test_invalid_credentials_render_error_with_401(self):
        page = self.client.get("/login")
        token = re.search(rb'name="csrf_token" value="([^"]+)', page.data).group(1).decode()
        response = self.client.post("/login", data={
            "email": "user@example.invalid",
            "password": "invalid-test-password",
            "csrf_token": token,
        })
        self.assertEqual(response.status_code, 401)
        self.assertIn("E-posta veya parola hatalı.".encode(), response.data)

    def test_health_and_missing_route_status(self):
        health = self.client.get("/health")
        self.assertEqual(health.status_code, 200)
        self.assertEqual(health.get_json(), {"status": "ok"})
        missing = self.client.get("/route-that-does-not-exist")
        self.assertEqual(missing.status_code, 404)


if __name__ == "__main__":
    unittest.main()
