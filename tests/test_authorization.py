
import time
import unittest

from unittest.mock import patch

from flask import session
from flask_wtf.csrf import generate_csrf

from app import app
from routes.auth import admin_required


# ==========================================
# MOCK ACCOUNT DATA
# ==========================================

ADMIN_ACCOUNT = {
    "MaTaiKhoan": "TKTEST01",
    "MaNhanVien": "NVTEST01",
    "TenDangNhap": "test_admin",
    "VaiTro": "ADMIN",
    "TrangThai": "HoatDong",
    "HoTen": "Admin kiểm thử"
}


STAFF_ACCOUNT = {
    "MaTaiKhoan": "TKTEST02",
    "MaNhanVien": "NVTEST02",
    "TenDangNhap": "test_staff",
    "VaiTro": "STAFF",
    "TrangThai": "HoatDong",
    "HoTen": "Nhân viên kiểm thử"
}


# ==========================================
# AUTHORIZATION TEST CASES
# ==========================================

class AuthorizationTestCase(unittest.TestCase):

    @classmethod
    def setUpClass(cls):

        # Chỉ đăng ký Route trong tiến trình
        # chạy kiểm thử.
        # Không thêm Route này vào app.py.

        @app.route(
            "/__test__/admin-only",
            methods=["GET", "POST"]
        )
        @admin_required
        def authorization_test_admin():

            return "ADMIN ACCESS GRANTED", 200


    def setUp(self):

        # Lưu cấu hình cũ
        self.old_testing = app.config["TESTING"]

        # Bật chế độ kiểm thử
        app.config["TESTING"] = True

        # Không tắt CSRFProtect
        self.client = app.test_client()


    def tearDown(self):

        # Khôi phục cấu hình cũ
        app.config["TESTING"] = self.old_testing


    # ======================================
    # HELPER: CREATE TEST SESSION
    # ======================================

    def set_login_session(self, account):

        with self.client.session_transaction() as sess:

            sess.clear()

            sess.permanent = True

            sess["account_id"] = account[
                "MaTaiKhoan"
            ]

            sess["login_at"] = int(
                time.time()
            )


    # ======================================
    # HELPER: SEND AUTHENTICATED GET
    # ======================================

    def authenticated_get(self, account, url):

        self.set_login_session(account)

        with patch(
            "routes.auth.get_account_by_id",
            return_value=account
        ):

            return self.client.get(url)


    # ======================================
    # TEST 01: GUEST ACCESS
    # ======================================

    def test_01_guest_redirected_to_login(self):

        response = self.client.get(
            "/module/nhan-vien"
        )

        self.assertEqual(
            response.status_code,
            302
        )

        self.assertIn(
            "/auth/login",
            response.headers["Location"]
        )


    # ======================================
    # TEST 02: ADMIN ACCESS
    # ======================================

    def test_02_admin_can_access_staff_module(self):

        response = self.authenticated_get(
            ADMIN_ACCOUNT,
            "/module/nhan-vien"
        )

        self.assertEqual(
            response.status_code,
            200
        )


    # ======================================
    # TEST 03: STAFF ACCESS DENIED
    # ======================================

    def test_03_staff_cannot_access_staff_module(self):

        response = self.authenticated_get(
            STAFF_ACCOUNT,
            "/module/nhan-vien"
        )

        self.assertEqual(
            response.status_code,
            403
        )

        self.assertIn(
            "Không có quyền truy cập",
            response.get_data(as_text=True)
        )


    # ======================================
    # TEST 04: STAFF BUSINESS PERMISSIONS
    # ======================================

    def test_04_staff_can_access_business_modules(self):

        urls = [
            "/module/muon-tra",
            "/module/qua-han",
            "/module/thong-ke"
        ]

        for url in urls:

            with self.subTest(url=url):

                response = self.authenticated_get(
                    STAFF_ACCOUNT,
                    url
                )

                self.assertEqual(
                    response.status_code,
                    200
                )


    # ======================================
    # TEST 05: ADMIN BUSINESS PERMISSIONS
    # ======================================

    def test_05_admin_can_access_business_modules(self):

        urls = [
            "/module/muon-tra",
            "/module/qua-han",
            "/module/thong-ke"
        ]

        for url in urls:

            with self.subTest(url=url):

                response = self.authenticated_get(
                    ADMIN_ACCOUNT,
                    url
                )

                self.assertEqual(
                    response.status_code,
                    200
                )


    # ======================================
    # TEST 06: ADMIN SIDEBAR
    # ======================================

    def test_06_admin_sidebar_shows_staff_menu(self):

        response = self.authenticated_get(
            ADMIN_ACCOUNT,
            "/module/muon-tra"
        )

        self.assertEqual(
            response.status_code,
            200
        )

        html = response.get_data(
            as_text=True
        )

        self.assertIn(
            'href="/module/nhan-vien"',
            html
        )


    # ======================================
    # TEST 07: STAFF SIDEBAR
    # ======================================

    def test_07_staff_sidebar_hides_staff_menu(self):

        response = self.authenticated_get(
            STAFF_ACCOUNT,
            "/module/muon-tra"
        )

        self.assertEqual(
            response.status_code,
            200
        )

        html = response.get_data(
            as_text=True
        )

        self.assertNotIn(
            'href="/module/nhan-vien"',
            html
        )


    # ======================================
    # TEST 08: LOCKED ACCOUNT
    # ======================================

    def test_08_locked_account_is_rejected(self):

        locked_account = {
            **STAFF_ACCOUNT,
            "TrangThai": "BiKhoa"
        }

        response = self.authenticated_get(
            locked_account,
            "/module/muon-tra"
        )

        self.assertEqual(
            response.status_code,
            302
        )

        self.assertIn(
            "/auth/login",
            response.headers["Location"]
        )

        with self.client.session_transaction() as sess:

            self.assertNotIn(
                "account_id",
                sess
            )


    # ======================================
    # TEST 09: FAKE ROLE IN QUERY STRING
    # ======================================

    def test_09_staff_cannot_fake_admin_role(self):

        response = self.authenticated_get(
            STAFF_ACCOUNT,
            "/module/nhan-vien?VaiTro=ADMIN"
        )

        self.assertEqual(
            response.status_code,
            403
        )


    # ======================================
    # TEST 10: FAKE ROLE IN SESSION
    # ======================================

    def test_10_session_role_is_not_trusted(self):

        self.set_login_session(
            STAFF_ACCOUNT
        )

        with self.client.session_transaction() as sess:

            sess["VaiTro"] = "ADMIN"

        with patch(
            "routes.auth.get_account_by_id",
            return_value=STAFF_ACCOUNT
        ):

            response = self.client.get(
                "/module/nhan-vien"
            )

        self.assertEqual(
            response.status_code,
            403
        )


    # ======================================
    # TEST 11: ADMIN_REQUIRED DECORATOR
    # ======================================

    def test_11_admin_required_allows_admin(self):

        response = self.authenticated_get(
            ADMIN_ACCOUNT,
            "/__test__/admin-only"
        )

        self.assertEqual(
            response.status_code,
            200
        )

        self.assertIn(
            "ADMIN ACCESS GRANTED",
            response.get_data(as_text=True)
        )


    # ======================================
    # TEST 12: DECORATOR REJECTS STAFF
    # ======================================

    def test_12_admin_required_rejects_staff(self):

        response = self.authenticated_get(
            STAFF_ACCOUNT,
            "/__test__/admin-only"
        )

        self.assertEqual(
            response.status_code,
            403
        )


    # ======================================
    # TEST 13: POST WITHOUT CSRF
    # ======================================

    def test_13_post_without_csrf_is_rejected(self):

        self.set_login_session(
            ADMIN_ACCOUNT
        )

        with patch(
            "routes.auth.get_account_by_id",
            return_value=ADMIN_ACCOUNT
        ):

            response = self.client.post(
                "/__test__/admin-only"
            )

        self.assertEqual(
            response.status_code,
            400
        )


    # ======================================
    # TEST 14: STAFF POST WITH VALID CSRF
    # ======================================

    def test_14_staff_post_with_csrf_is_denied(self):

        self.set_login_session(
            STAFF_ACCOUNT
        )

        # Tạo CSRF Token hợp lệ cho Test Client
        with self.client.session_transaction() as sess:

            with app.test_request_context():

                token = generate_csrf()

                csrf_session_token = session["csrf_token"]

            sess["csrf_token"] = csrf_session_token

        with patch(
            "routes.auth.get_account_by_id",
            return_value=STAFF_ACCOUNT
        ):

            response = self.client.post(
                "/__test__/admin-only",
                data={
                    "csrf_token": token,
                    "VaiTro": "ADMIN"
                }
            )

        self.assertEqual(
            response.status_code,
            403
        )


    # ======================================
    # TEST 15: ADMIN POST WITH VALID CSRF
    # ======================================

    def test_15_admin_post_with_csrf_is_allowed(self):

        self.set_login_session(
            ADMIN_ACCOUNT
        )

        with self.client.session_transaction() as sess:

            with app.test_request_context():

                token = generate_csrf()

                csrf_session_token = session["csrf_token"]

            sess["csrf_token"] = csrf_session_token

        with patch(
            "routes.auth.get_account_by_id",
            return_value=ADMIN_ACCOUNT
        ):

            response = self.client.post(
                "/__test__/admin-only",
                data={
                    "csrf_token": token
                }
            )

        self.assertEqual(
            response.status_code,
            200
        )


    # ======================================
    # TEST 16: ACCOUNT NO LONGER EXISTS
    # ======================================

    def test_16_deleted_account_is_rejected(self):

        self.set_login_session(
            STAFF_ACCOUNT
        )

        with patch(
            "routes.auth.get_account_by_id",
            return_value=None
        ):

            response = self.client.get(
                "/module/muon-tra"
            )

        self.assertEqual(
            response.status_code,
            302
        )

        with self.client.session_transaction() as sess:

            self.assertNotIn(
                "account_id",
                sess
            )


    # ======================================
    # TEST 17: UNKNOWN MODULE
    # ======================================

    def test_17_unknown_module_returns_404(self):

        response = self.authenticated_get(
            ADMIN_ACCOUNT,
            "/module/unknown-module"
        )

        self.assertEqual(
            response.status_code,
            404
        )


if __name__ == "__main__":

    unittest.main()
