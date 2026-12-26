import unittest
import time
from unittest.mock import MagicMock, patch

import mysql.connector

from app import app
from routes.nhanvien import (
    AccountStatusError,
    update_account_status_transaction
)
from flask import session
from flask_wtf.csrf import generate_csrf


class AccountStatusTransactionTest(unittest.TestCase):

    def setUp(self):
        self.connection = MagicMock()
        self.cursor = MagicMock()
        self.connection.cursor.return_value = self.cursor

        self.employee = {
            "MaNhanVien": "NV002",
            "HoTen": "Nhan vien kiem thu"
        }

        self.account = {
            "MaTaiKhoan": "TK002",
            "MaNhanVien": "NV002",
            "TenDangNhap": "nhanvien02",
            "VaiTro": "STAFF",
            "TrangThai": "HoatDong"
        }


    def test_lock_staff_account_commits_status_change(self):
        self.cursor.fetchone.side_effect = [
            self.employee,
            self.account
        ]
        self.cursor.rowcount = 1

        with patch(
            "routes.nhanvien.get_db_connection",
            return_value=self.connection
        ):
            result = update_account_status_transaction(
                "nv002",
                "BiKhoa",
                "TK001"
            )

        self.assertTrue(result["changed"])
        self.assertEqual(result["TrangThaiMoi"], "BiKhoa")
        self.connection.start_transaction.assert_called_once()
        self.connection.commit.assert_called_once()
        self.connection.rollback.assert_not_called()
        self.assertEqual(self.cursor.execute.call_count, 3)


    def test_repeated_status_change_does_not_update_again(self):
        self.account["TrangThai"] = "BiKhoa"
        self.cursor.fetchone.side_effect = [
            self.employee,
            self.account
        ]

        with patch(
            "routes.nhanvien.get_db_connection",
            return_value=self.connection
        ):
            result = update_account_status_transaction(
                "NV002",
                "BiKhoa",
                "TK001"
            )

        self.assertFalse(result["changed"])
        self.connection.commit.assert_called_once()
        self.connection.rollback.assert_not_called()
        self.assertEqual(self.cursor.execute.call_count, 2)


    def test_admin_account_cannot_be_changed_and_rolls_back(self):
        self.account["VaiTro"] = "ADMIN"
        self.cursor.fetchone.side_effect = [
            self.employee,
            self.account
        ]

        with patch(
            "routes.nhanvien.get_db_connection",
            return_value=self.connection
        ):
            with self.assertRaises(AccountStatusError):
                update_account_status_transaction(
                    "NV002",
                    "BiKhoa",
                    "TK001"
                )

        self.connection.rollback.assert_called_once()
        self.connection.commit.assert_not_called()


    def test_database_error_rolls_back_and_propagates(self):
        self.cursor.execute.side_effect = [
            None,
            None,
            mysql.connector.Error("update failed")
        ]
        self.cursor.fetchone.side_effect = [
            self.employee,
            self.account
        ]

        with patch(
            "routes.nhanvien.get_db_connection",
            return_value=self.connection
        ):
            with self.assertRaises(mysql.connector.Error):
                update_account_status_transaction(
                    "NV002",
                    "BiKhoa",
                    "TK001"
                )

        self.connection.rollback.assert_called_once()
        self.connection.commit.assert_not_called()


class AccountStatusRouteTest(unittest.TestCase):

    def test_lock_and_unlock_routes_are_post_only(self):
        rules = {
            rule.endpoint: rule
            for rule in app.url_map.iter_rules()
        }

        self.assertEqual(
            rules["nhanvien.lock_account"].methods,
            {"POST", "OPTIONS"}
        )
        self.assertEqual(
            rules["nhanvien.unlock_account"].methods,
            {"POST", "OPTIONS"}
        )

    def test_admin_can_submit_lock_request_with_csrf(self):
        old_testing = app.config["TESTING"]
        app.config["TESTING"] = True
        self.addCleanup(
            setattr,
            app.config,
            "TESTING",
            old_testing
        )

        client = app.test_client()
        with client.session_transaction() as client_session:
            client_session["account_id"] = "TK001"
            client_session["login_at"] = int(time.time())

            with app.test_request_context():
                token = generate_csrf()
                csrf_session_token = session["csrf_token"]

            client_session["csrf_token"] = csrf_session_token

        admin = {
            "MaTaiKhoan": "TK001",
            "MaNhanVien": "NV001",
            "TenDangNhap": "admin",
            "VaiTro": "ADMIN",
            "TrangThai": "HoatDong",
            "HoTen": "Admin"
        }

        result = {
            "changed": True,
            "TenDangNhap": "nhanvien02"
        }

        with patch(
            "routes.auth.get_account_by_id",
            return_value=admin
        ), patch(
            "routes.nhanvien.update_account_status_transaction",
            return_value=result
        ) as update_status:
            response = client.post(
                "/nhanvien/NV002/khoa-tai-khoan",
                data={"csrf_token": token}
            )

        self.assertEqual(response.status_code, 302)
        self.assertIn(
            "/nhanvien/detail/NV002",
            response.headers["Location"]
        )
        update_status.assert_called_once_with(
            ma_nhan_vien="NV002",
            trang_thai_moi="BiKhoa",
            current_account_id="TK001"
        )

    def test_employee_detail_template_compiles(self):
        app.jinja_env.get_template(
            "nhanvien/detail.html"
        )


if __name__ == "__main__":
    unittest.main(verbosity=2)
