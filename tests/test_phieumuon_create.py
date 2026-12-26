import json
import time
import unittest
from datetime import date
from unittest.mock import MagicMock, patch

from flask import g, render_template, session
from flask_wtf.csrf import generate_csrf
from werkzeug.datastructures import MultiDict

from app import app
from routes.phieumuon import (
    LoanCreationError,
    create_loan_transaction,
    validate_create_loan
)


class LoanCreationValidationTest(unittest.TestCase):

    def test_valid_form_normalizes_codes(self):
        data = MultiDict([
            ("ma_doc_gia", " dg001 "),
            ("ngay_muon", "2026-12-20"),
            ("han_tra", "2027-01-03"),
            ("ma_cuon_sach", " cs002 "),
            ("ma_cuon_sach", "CS004")
        ])

        result = validate_create_loan(
            data,
            date(2026, 12, 26)
        )

        self.assertEqual(result["ma_doc_gia"], "DG001")
        self.assertEqual(result["selected_books"], ["CS002", "CS004"])
        self.assertEqual(result["ngay_muon"], date(2026, 12, 20))
        self.assertEqual(result["han_tra"], date(2027, 1, 3))

    def test_duplicate_books_are_rejected(self):
        data = MultiDict([
            ("ma_doc_gia", "DG001"),
            ("ngay_muon", "2026-12-20"),
            ("han_tra", "2027-01-03"),
            ("ma_cuon_sach", "CS002"),
            ("ma_cuon_sach", " cs002 ")
        ])

        with self.assertRaisesRegex(
            LoanCreationError,
            "Không được chọn trùng"
        ):
            validate_create_loan(data, date(2026, 12, 26))

    def test_future_borrow_date_is_rejected(self):
        data = MultiDict([
            ("ma_doc_gia", "DG001"),
            ("ngay_muon", "2026-12-27"),
            ("han_tra", "2027-01-10"),
            ("ma_cuon_sach", "CS002")
        ])

        with self.assertRaisesRegex(
            LoanCreationError,
            "không được lớn hơn ngày hiện tại"
        ):
            validate_create_loan(data, date(2026, 12, 26))


class LoanCreationTransactionTest(unittest.TestCase):

    def test_calls_stored_procedure_with_sorted_json_details(self):
        connection = MagicMock()
        cursor = MagicMock()
        connection.cursor.return_value = cursor
        procedure_result = {
            "MaPhieu": "PM00000001",
            "SoCuonSach": 2,
            "KetQua": "ThanhCong"
        }

        with app.app_context():
            with patch(
                "routes.phieumuon.get_db_connection",
                return_value=connection
            ), patch(
                "routes.phieumuon.generate_loan_code",
                side_effect=[
                    "CT00000001",
                    "CT00000002",
                    "PM00000001"
                ]
            ), patch(
                "routes.phieumuon.call_stored_procedure",
                return_value=[[procedure_result]]
            ) as call_procedure:
                result = create_loan_transaction(
                    ma_doc_gia="DG001",
                    ma_nhan_vien="NV001",
                    ngay_muon=date(2026, 12, 26),
                    han_tra=date(2027, 1, 9),
                    selected_books=["CS004", "CS002"]
                )

        self.assertEqual(result, procedure_result)
        args = call_procedure.call_args.args
        self.assertEqual(args[1], "SP_TaoPhieuMuon")
        self.assertEqual(args[2][:5], (
            "PM00000001",
            "DG001",
            "NV001",
            date(2026, 12, 26),
            date(2027, 1, 9)
        ))
        self.assertEqual(
            json.loads(args[2][5]),
            [
                {
                    "MaChiTiet": "CT00000001",
                    "MaCuonSach": "CS002"
                },
                {
                    "MaChiTiet": "CT00000002",
                    "MaCuonSach": "CS004"
                }
            ]
        )
        connection.close.assert_called_once()


class LoanCreationTemplateTest(unittest.TestCase):

    def test_create_template_renders_and_has_csrf(self):
        values = {
            "ma_doc_gia": "",
            "ngay_muon": "2026-12-26",
            "han_tra": "2027-01-09",
            "selected_books": []
        }

        with app.test_request_context("/phieumuon/them"):
            g.current_user = {"VaiTro": "ADMIN"}
            html = render_template(
                "phieumuon/create.html",
                readers=[],
                available_books=[],
                today=date(2026, 12, 26),
                values=values,
                employee={
                    "MaNhanVien": "NV001",
                    "HoTen": "Nhan vien test"
                }
            )

        self.assertIn('name="csrf_token"', html)
        self.assertIn('action="/phieumuon/them"', html)
        self.assertIn("Lập phiếu mượn", html)

    def test_create_route_renders_form_for_authenticated_employee(self):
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

        account = {
            "MaTaiKhoan": "TK001",
            "MaNhanVien": "NV001",
            "TenDangNhap": "admin",
            "VaiTro": "ADMIN",
            "TrangThai": "HoatDong",
            "HoTen": "Nhan vien test"
        }
        form_data = {
            "today": date(2026, 12, 26),
            "readers": [],
            "available_books": []
        }

        with patch(
            "routes.auth.get_account_by_id",
            return_value=account
        ), patch(
            "routes.phieumuon.get_loan_form_data",
            return_value=form_data
        ):
            response = client.get("/phieumuon/them")

        self.assertEqual(response.status_code, 200)
        html = response.get_data(as_text=True)
        self.assertIn('action="/phieumuon/them"', html)
        self.assertIn('href="/phieumuon/"', html)

    def test_create_post_flashes_success_and_redirects(self):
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
                csrf_token = generate_csrf()
                csrf_session_token = session["csrf_token"]
            client_session["csrf_token"] = csrf_session_token

        account = {
            "MaTaiKhoan": "TK001",
            "MaNhanVien": "NV001",
            "TenDangNhap": "admin",
            "VaiTro": "ADMIN",
            "TrangThai": "HoatDong",
            "HoTen": "Nhan vien test"
        }
        form_data = {
            "today": date(2026, 12, 26),
            "readers": [{"MaDocGia": "DG001"}],
            "available_books": [{"MaCuonSach": "CS002"}]
        }
        result = {
            "MaPhieu": "PM00000001",
            "SoCuonSach": 1,
            "KetQua": "ThanhCong"
        }

        with patch(
            "routes.auth.get_account_by_id",
            return_value=account
        ), patch(
            "routes.phieumuon.get_loan_form_data",
            return_value=form_data
        ), patch(
            "routes.phieumuon.create_loan_transaction",
            return_value=result
        ) as create_transaction:
            response = client.post(
                "/phieumuon/them",
                data={
                    "csrf_token": csrf_token,
                    "ma_doc_gia": "DG001",
                    "ngay_muon": "2026-12-26",
                    "han_tra": "2027-01-09",
                    "ma_cuon_sach": ["CS002"]
                }
            )

        self.assertEqual(response.status_code, 302)
        self.assertIn(
            "/phieumuon/PM00000001",
            response.headers["Location"]
        )
        create_transaction.assert_called_once()
        with client.session_transaction() as client_session:
            self.assertIn("_flashes", client_session)


if __name__ == "__main__":
    unittest.main(verbosity=2)
